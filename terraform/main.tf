
#############################
# NETWORK
#############################

resource "aws_vpc" "this" {
  cidr_block           = "10.240.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = "${var.project}-vpc" }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.project}-igw" }
}

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.this.id
  cidr_block              = "10.240.0.0/24"
  map_public_ip_on_launch = true
  availability_zone       = data.aws_availability_zones.available.names[0]
  tags                    = { Name = "${var.project}-public-a" }
}

data "aws_availability_zones" "available" {}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }
  tags = { Name = "${var.project}-rt-public" }
}

resource "aws_route_table_association" "a" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# Allow: SSH from your IP, and all intra-cluster traffic
resource "aws_security_group" "nodes" {
  name        = "${var.project}-nodes"
  description = "KTHW nodes"
  vpc_id      = aws_vpc.this.id

  ingress {
    description = "SSH from my IP"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [local.my_ip_cidr]
  }

  # Intra-node: allow everything (simplifies the lab)
  ingress {
    description = "All intra-cluster traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [aws_vpc.this.cidr_block]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.project}-sg" }
}

#############################
# AMI
#############################

# Debian publishes official AMIs per region/arch.
# We'll filter by name and owner.
locals {
  arch_map = {
    amd64 = "amd64"
    arm64 = "arm64"
  }
}

# Debian owner IDs differ by region; in many regions it's 136693071363.
# To be robust, we filter on name and description too.

data "aws_ami" "debian12_amd64_official" {
  most_recent = true
  owners      = ["136693071363"] # Debian official

  filter {
    name = "name"
    values = [
      "debian-12-amd64-*",
      "debian-12-*-amd64-*",
    ]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}


#############################
# EC2 INSTANCES
#############################
locals {
  common_tags = { Project = var.project }
}

resource "aws_instance" "jumpbox" {
  ami                         = data.aws_ami.debian12_amd64_official.id
  instance_type               = var.types.jumpbox
  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.nodes.id]
  associate_public_ip_address = true
  key_name                    = aws_key_pair.kthw.key_name

  root_block_device { volume_size = 10 }

  tags = merge(local.common_tags, { Name = "jumpbox" })
}

resource "aws_instance" "server" {
  ami                         = data.aws_ami.debian12_amd64_official.id
  instance_type               = var.types.server
  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.nodes.id]
  associate_public_ip_address = true
  key_name                    = aws_key_pair.kthw.key_name

  root_block_device { volume_size = 20 }

  tags = merge(local.common_tags, { Name = "server" })
}

resource "aws_instance" "node_0" {
  ami                         = data.aws_ami.debian12_amd64_official.id
  instance_type               = var.types.worker
  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.nodes.id]
  associate_public_ip_address = true
  key_name                    = aws_key_pair.kthw.key_name

  root_block_device { volume_size = 20 }

  tags = merge(local.common_tags, { Name = "node-0" })
}

resource "aws_instance" "node_1" {
  ami                         = data.aws_ami.debian12_amd64_official.id
  instance_type               = var.types.worker
  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.nodes.id]
  associate_public_ip_address = true
  key_name                    = aws_key_pair.kthw.key_name

  root_block_device { volume_size = 20 }

  tags = merge(local.common_tags, { Name = "node-1" })
}


#############################
# SSH SETUP
#############################

# Create a new RSA private key and derive the public key
resource "tls_private_key" "kthw" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

# Register the public key in AWS as an EC2 Key Pair
resource "aws_key_pair" "kthw" {
  key_name   = "kthw-key"
  public_key = tls_private_key.kthw.public_key_openssh
}

# Save the private key to ~/.ssh/kthw-key.pem
resource "local_file" "kthw_pem" {
  filename        = "${pathexpand("~/.ssh")}/kthw-key.pem"
  content         = tls_private_key.kthw.private_key_pem
  file_permission = "0600" # local_file supports permission on Unix-like systems
}

# As a fallback across platforms, enforce permissions via chmod if needed
resource "null_resource" "chmod_key" {
  triggers = {
    pem_path = local_file.kthw_pem.filename
  }
  provisioner "local-exec" {
    command = "chmod 600 ${local_file.kthw_pem.filename} || true"
  }
}


# Query a simple IP echo service
data "http" "myip" {
  url = "https://api.ipify.org" # returns just: 203.0.113.45
  request_headers = {
    Accept = "text/plain"
  }
}

locals {
  my_ip_cidr = "${trimspace(data.http.myip.response_body)}/32"
}


