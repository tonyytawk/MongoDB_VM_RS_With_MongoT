variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "me-south-1" # Bahrain
}

variable "aws_az" {
  description = "AWS availability zone"
  type        = string
  default     = "me-south-1a"
}

variable "ec2_instance_type" {
  description = "EC2 instance type (4 vCPU, ~16GB RAM)"
  type        = string
  # Example: t3.xlarge = 4 vCPU, 16 GiB
  default = "t3.xlarge"
}

variable "ec2_ami_id" {
  description = "AMI ID for RHEL/CentOS/Rocky-compatible distro in Bahrain region"
  type        = string
}

variable "ssh_key_name" {
  description = "Name for the AWS key pair"
  type        = string
}

variable "ssh_public_key_path" {
  description = "Path to your local SSH public key file (e.g., ~/.ssh/id_rsa.pub)"
  type        = string
}

variable "ssh_allowed_cidrs" {
  description = "CIDR blocks allowed to SSH into instances"
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "mongo_replset_name" {
  description = "Replica set name"
  type        = string
  default     = "rs0"
}

variable "mongo_admin_user" {
  description = "MongoDB admin username"
  type        = string
  default     = "admin"
}

variable "mongo_admin_password" {
  description = "MongoDB admin password"
  type        = string
  default     = "Admin123!" # change before real use
}

variable "mongo_search_user" {
  description = "MongoDB search sync source username"
  type        = string
  default     = "search-sync-source"
}

variable "mongo_search_password" {
  description = "MongoDB search sync source password"
  type        = string
  default     = "SearchPass123!" # change before real use
}
