resource "aws_key_pair" "this" {
  key_name   = var.key_name
  public_key = var.public_key
  tags       = { Name = var.key_name }
}

resource "aws_instance" "public" {
  ami                         = var.ami_id
  instance_type               = var.instance_type
  subnet_id                   = var.public_subnet_id
  vpc_security_group_ids      = [var.public_sg_id]
  key_name                    = aws_key_pair.this.key_name
  associate_public_ip_address = true

  tags = { Name = "${var.project_name}-public-ec2" }
}

resource "aws_instance" "private" {
  ami                    = var.ami_id
  instance_type          = var.instance_type
  subnet_id              = var.private_subnet_id
  vpc_security_group_ids = [var.private_sg_id]
  key_name               = aws_key_pair.this.key_name

  tags = { Name = "${var.project_name}-private-ec2" }
}
