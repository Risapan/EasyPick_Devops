# One EC2 server running the EasyPick containers.
# No SSH: Jenkins deploys through AWS Systems Manager (SSM), and you can open a
# shell from the EC2 console with Connect -> Session Manager.

data "aws_vpc" "default" {
  default = true
}

# Latest Ubuntu 24.04 LTS (Canonical's account). Comes with the SSM agent.
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

resource "aws_security_group" "app" {
  name        = "easypick-app"
  description = "EasyPick: HTTP in, everything out"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "Web app (frontend + /api via nginx)"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "Docker Hub, GitHub, apt, SSM"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# Lets the server register with SSM so Jenkins can send it deploy commands
data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "app" {
  name               = "easypick-ec2"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.app.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "app" {
  name = "easypick-ec2"
  role = aws_iam_role.app.name
}

resource "aws_instance" "app" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  vpc_security_group_ids = [aws_security_group.app.id]
  iam_instance_profile   = aws_iam_instance_profile.app.name
  user_data              = file("${path.module}/user_data.sh")

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
    encrypted   = true
  }

  metadata_options {
    http_tokens = "required" # IMDSv2 only
  }

  tags = {
    Name = "easypick-app"
  }

  # A newer Ubuntu image or an edited user_data must not replace the server:
  # that would delete the MySQL data on its disk.
  lifecycle {
    ignore_changes = [ami, user_data]
  }
}

# Fixed public IP that survives stop/start
resource "aws_eip" "app" {
  domain   = "vpc"
  instance = aws_instance.app.id

  tags = {
    Name = "easypick-app"
  }
}
