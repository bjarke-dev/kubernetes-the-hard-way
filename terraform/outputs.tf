
output "key_name" {
  description = "EC2 key pair name to use in instances"
  value       = aws_key_pair.kthw.key_name
}

output "my_ip_cidr" {
  description = "Your current public IP in CIDR form"
  value       = local.my_ip_cidr
}

output "private_key_path" {
  description = "Path to your private key for SSH"
  value       = local_file.kthw_pem.filename
  sensitive   = true
}

output "public_ips" {
  value = {
    jumpbox = aws_instance.jumpbox.public_ip
    server  = aws_instance.server.public_ip
    node_0  = aws_instance.node_0.public_ip
    node_1  = aws_instance.node_1.public_ip
  }
}
