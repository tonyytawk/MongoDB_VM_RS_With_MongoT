terraform {
  required_version = ">= 1.3.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

# Random key used as replica set keyFile so auth+replication works on MongoDB 8.2
resource "random_password" "mongo_keyfile" {
  length  = 40
  special = false
}

# --- Networking ---

resource "aws_vpc" "this" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "mongot-vpc"
  }
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = "mongot-igw"
  }
}

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.this.id
  cidr_block              = "10.0.1.0/24"
  map_public_ip_on_launch = true
  availability_zone       = var.aws_az

  tags = {
    Name = "mongot-public-subnet"
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }

  tags = {
    Name = "mongot-public-rt"
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# --- Security Group ---

resource "aws_security_group" "mongo_sg" {
  name        = "mongo-mongot-sg"
  description = "Allow SSH, MongoD, and mongot ports"
  vpc_id      = aws_vpc.this.id

  # SSH
  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = var.ssh_allowed_cidrs
  }

  # MongoD
  ingress {
    description = "MongoD"
    from_port   = 27017
    to_port     = 27017
    protocol    = "tcp"
    # Allow MongoD access from the same CIDRs as SSH (your IP / office network)
    cidr_blocks = var.ssh_allowed_cidrs
  }

  # mongot
  ingress {
    description = "mongot-27027"
    from_port   = 27027
    to_port     = 27027
    protocol    = "tcp"
    cidr_blocks = [aws_vpc.this.cidr_block]
  }

  ingress {
    description = "mongot-27028"
    from_port   = 27028
    to_port     = 27028
    protocol    = "tcp"
    cidr_blocks = [aws_vpc.this.cidr_block]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "mongo-mongot-sg"
  }
}

# --- Key pair (optional external key) ---

resource "aws_key_pair" "this" {
  key_name   = var.ssh_key_name
  public_key = file(var.ssh_public_key_path)
}

# --- EC2 Instances ---

# 3 MongoD nodes (Replica Set)
resource "aws_instance" "mongod_nodes" {
  count         = 3
  ami           = var.ec2_ami_id
  instance_type = var.ec2_instance_type

  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.mongo_sg.id]
  key_name               = aws_key_pair.this.key_name

  associate_public_ip_address = true

  user_data = templatefile("${path.module}/user_data_mongod.sh.tftpl", {
    node_index            = count.index
    hostname              = "mongod-${count.index + 1}"
    rs_name               = var.mongo_replset_name
    mongo_admin_user      = var.mongo_admin_user
    mongo_admin_password  = var.mongo_admin_password
    mongo_search_user     = var.mongo_search_user
    mongo_search_password = var.mongo_search_password
    mongo_keyfile         = random_password.mongo_keyfile.result
  })

  tags = {
    Name         = "POC Data Node ${count.index + 1}"
    Role         = "mongod"
    owner        = "tony.tawk@mongodb.com"
    OwnerContact = "tony.tawk@mongodb.com"
    purpose      = "VS POC"
    expire-on    = "2025-12-30"
  }
}

# 1 mongot node
resource "aws_instance" "mongot_node" {
  ami           = var.ec2_ami_id
  instance_type = var.ec2_instance_type

  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.mongo_sg.id]
  key_name               = aws_key_pair.this.key_name

  associate_public_ip_address = true

  user_data = templatefile("${path.module}/user_data_mongot.sh.tftpl", {
    rs_name             = var.mongo_replset_name
    search_user         = var.mongo_search_user
    search_password     = var.mongo_search_password
    admin_user          = var.mongo_admin_user
    admin_password      = var.mongo_admin_password
    mongod_private_ips  = join(",", aws_instance.mongod_nodes[*].private_ip)
  })

  tags = {
    Name         = "POC Search Node 1"
    Role         = "mongot"
    owner        = "tony.tawk@mongodb.com"
    OwnerContact = "tony.tawk@mongodb.com"
    purpose      = "VS POC"
    expire-on    = "2025-12-30"
  }
}

