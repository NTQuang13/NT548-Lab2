locals {
  public_key = file(pathexpand(var.public_key_path))
}

data "aws_ami" "ubuntu_24_04" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

module "network" {
  source            = "./modules/network"
  project_name      = var.project_name
  availability_zone = var.availability_zone
}

module "security_groups" {
  source       = "./modules/security-groups"
  project_name = var.project_name
  vpc_id       = module.network.vpc_id
  admin_cidr   = var.admin_cidr
}

module "compute" {
  source            = "./modules/compute"
  project_name      = var.project_name
  ami_id            = data.aws_ami.ubuntu_24_04.id
  instance_type     = var.instance_type
  public_subnet_id  = module.network.public_subnet_id
  private_subnet_id = module.network.private_subnet_id
  public_sg_id      = module.security_groups.public_sg_id
  private_sg_id     = module.security_groups.private_sg_id
  key_name          = "${var.project_name}-rsa"
  public_key        = local.public_key
}
