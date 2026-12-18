resource "aws_key_pair" "this" {
  key_name   = var.key_name
  public_key = var.public_key
  tags       = { Name = var.key_name }
}

resource "aws_instance" "public" {
  #checkov:skip=CKV_AWS_88:This public instance is intentionally internet-facing as the lab bastion host.
  #checkov:skip=CKV2_AWS_41:AWS Academy VocLabs does not allow iam:CreateRole for EC2 instance profiles.
  ami                         = var.ami_id
  instance_type               = var.instance_type
  subnet_id                   = var.public_subnet_id
  vpc_security_group_ids      = [var.public_sg_id]
  key_name                    = aws_key_pair.this.key_name
  associate_public_ip_address = true
  ebs_optimized               = true
  monitoring                  = true

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  root_block_device {
    encrypted   = true
    volume_type = "gp3"
  }

  tags = { Name = "${var.project_name}-public-ec2" }
}

resource "aws_instance" "private" {
  #checkov:skip=CKV2_AWS_41:AWS Academy VocLabs does not allow iam:CreateRole for EC2 instance profiles.
  ami                    = var.ami_id
  instance_type          = var.instance_type
  subnet_id              = var.private_subnet_id
  vpc_security_group_ids = [var.private_sg_id]
  key_name               = aws_key_pair.this.key_name
  ebs_optimized          = true
  monitoring             = true

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  root_block_device {
    encrypted   = true
    volume_type = "gp3"
  }

  tags = { Name = "${var.project_name}-private-ec2" }
}
