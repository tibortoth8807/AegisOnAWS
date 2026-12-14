output "vpc_id" {
  value = aws_vpc.this.id
}

output "vpc_cidr" {
  value = aws_vpc.this.cidr_block
}

output "public_subnet_ids" {
  value = aws_subnet.public[*].id
}

output "app_subnet_ids" {
  description = "Private subnets with outbound internet through NAT (when nat_mode is not none)."
  value       = aws_subnet.app[*].id
}

output "data_subnet_ids" {
  description = "Private subnets without any route out."
  value       = aws_subnet.data[*].id
}

output "availability_zones" {
  value = local.azs
}
