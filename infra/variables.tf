variable "region" {
  description = "AWS region for the app server"
  type        = string
  default     = "ap-southeast-2" # Sydney
}

variable "instance_type" {
  description = "EC2 size (t3.micro is free-tier eligible)"
  type        = string
  default     = "t3.micro"
}
