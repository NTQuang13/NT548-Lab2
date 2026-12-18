output "aws_region" {
  value = var.aws_region
}

output "vpc_id" {
  value = module.network.vpc_id
}

output "internet_gateway_id" {
  value = module.network.internet_gateway_id
}

output "nat_gateway_id" {
  value = module.network.nat_gateway_id
}

output "public_subnet_id" {
  value = module.network.public_subnet_id
}

output "private_subnet_id" {
  value = module.network.private_subnet_id
}

output "public_route_table_id" {
  value = module.network.public_route_table_id
}

output "private_route_table_id" {
  value = module.network.private_route_table_id
}

output "default_security_group_id" {
  value = module.security_groups.default_security_group_id
}

output "public_security_group_id" {
  value = module.security_groups.public_sg_id
}

output "private_security_group_id" {
  value = module.security_groups.private_sg_id
}

output "key_pair_name" {
  value = module.compute.key_pair_name
}

output "public_instance_id" {
  value = module.compute.public_instance_id
}

output "public_instance_public_ip" {
  value = module.compute.public_instance_public_ip
}

output "private_instance_id" {
  value = module.compute.private_instance_id
}

output "private_instance_private_ip" {
  value = module.compute.private_instance_private_ip
}

output "ubuntu_ami_id" {
  value = data.aws_ami.ubuntu_24_04.id
}
