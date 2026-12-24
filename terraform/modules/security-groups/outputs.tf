output "default_security_group_id" { value = aws_default_security_group.this.id }
output "public_sg_id" { value = aws_security_group.public.id }
output "private_sg_id" { value = aws_security_group.private.id }
