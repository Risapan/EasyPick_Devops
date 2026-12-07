variable "region" {
  description = "AWS region for the app server"
  type        = string
  default     = "ap-south-1" # Mumbai, closest to Sri Lanka
}

variable "instance_type" {
  description = "EC2 size (t3.micro is free-tier eligible)"
  type        = string
  default     = "t3.micro"
}
