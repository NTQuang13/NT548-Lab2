variable "aws_region" {
  description = "AWS region used for all resources."
  type        = string
  default     = "ap-southeast-2"
}

variable "project_name" {
  description = "Prefix used in resource names."
  type        = string
  default     = "nt548-lab1"
}

variable "availability_zone" {
  description = "Availability Zone for the public and private subnets."
  type        = string
  default     = "ap-southeast-2a"
}

variable "admin_cidr" {
  description = "Your public IPv4 address in CIDR notation, for example 203.0.113.10/32."
  type        = string
  default     = "192.0.2.1/32"

  validation {
    condition     = can(cidrhost(var.admin_cidr, 0))
    error_message = "admin_cidr must be a valid IPv4 CIDR block."
  }
}

variable "public_key_path" {
  description = "Path to an existing RSA public key used by both EC2 instances."
  type        = string
  default     = "~/.ssh/id_rsa.pub"
}

variable "instance_type" {
  description = "EC2 instance type."
  type        = string
  default     = "t3.micro"
}
