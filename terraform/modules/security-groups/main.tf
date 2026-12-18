resource "aws_default_security_group" "this" {
  vpc_id = var.vpc_id
}

resource "aws_security_group" "public" {
  #checkov:skip=CKV_AWS_24:SSH is restricted to the administrator CIDR supplied through the validated admin_cidr variable.
  #checkov:skip=CKV2_AWS_5:This security group is attached to the public EC2 instance in the compute module.
  name        = "${var.project_name}-public-sg"
  description = "SSH to public EC2 only from the administrator IP"
  vpc_id      = var.vpc_id

  ingress {
    description = "SSH from administrator"
    protocol    = "tcp"
    from_port   = 22
    to_port     = 22
    cidr_blocks = [var.admin_cidr]
  }

  egress {
    description = "HTTP for package downloads"
    protocol    = "tcp"
    from_port   = 80
    to_port     = 80
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "HTTPS for package downloads"
    protocol    = "tcp"
    from_port   = 443
    to_port     = 443
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = { Name = "${var.project_name}-public-sg" }
}

resource "aws_security_group" "private" {
  #checkov:skip=CKV2_AWS_5:This security group is attached to the private EC2 instance in the compute module.
  name        = "${var.project_name}-private-sg"
  description = "SSH to private EC2 only from the public EC2 security group"
  vpc_id      = var.vpc_id

  ingress {
    description     = "SSH from public EC2"
    protocol        = "tcp"
    from_port       = 22
    to_port         = 22
    security_groups = [aws_security_group.public.id]
  }

  egress {
    description = "HTTP for package downloads"
    protocol    = "tcp"
    from_port   = 80
    to_port     = 80
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "HTTPS for package downloads"
    protocol    = "tcp"
    from_port   = 443
    to_port     = 443
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = { Name = "${var.project_name}-private-sg" }
}
