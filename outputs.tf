output "mongod_public_ips" {
  description = "Public IPs of MongoD replica set nodes"
  value       = aws_instance.mongod_nodes[*].public_ip
}

output "mongod_private_ips" {
  description = "Private IPs of MongoD replica set nodes"
  value       = aws_instance.mongod_nodes[*].private_ip
}

output "mongot_public_ip" {
  description = "Public IP of mongot node"
  value       = aws_instance.mongot_node.public_ip
}
