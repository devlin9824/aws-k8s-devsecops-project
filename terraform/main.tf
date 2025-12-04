terraform {
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 5.0" }
  }
}

provider "aws" { region = "us-east-1" }

# 1. Đẩy SSH Key của bạn lên AWS
resource "aws_key_pair" "deployer" {
  key_name   = "deployer-key"
  public_key = file("~/.ssh/aws_key.pub") # Đọc file key trên máy bạn
}

# 2. Tạo Security Group (Firewall)
# Mở toang cho dễ học (Làm thật phải chặn IP)
resource "aws_security_group" "k8s_sg" {
  name        = "k8s_security_group"
  description = "Allow K8s ports"

  # SSH
  ingress {
    from_port = 22
    to_port   = 22
    protocol  = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  ingress {
    from_port   = 2222
    to_port     = 2222
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  # K8s API & NodePort & Internal Traffic
  ingress {
    from_port = 0
    to_port   = 0
    protocol  = "-1" # Chấp nhận tất cả giao thức nội bộ
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Ra internet thoải mái
  egress {
    from_port = 0
    to_port   = 0
    protocol  = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# 3. Tìm AMI Ubuntu 24.04 mới nhất
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]
  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

# 4. Tạo Máy chủ MASTER
resource "aws_instance" "master" {
  ami           = data.aws_ami.ubuntu.id
  instance_type = "t3.micro" # Free Tier
  key_name      = aws_key_pair.deployer.key_name
  vpc_security_group_ids = [aws_security_group.k8s_sg.id]

  tags = { Name = "K8s-Master" }
}

# 5. Tạo Máy chủ WORKER
resource "aws_instance" "worker" {
  ami           = data.aws_ami.ubuntu.id
  instance_type = "t3.micro"
  key_name      = aws_key_pair.deployer.key_name
  vpc_security_group_ids = [aws_security_group.k8s_sg.id]

  tags = { Name = "K8s-Worker" }
}

# 6. Xuất IP ra để tí nữa dùng Ansible
output "master_ip" { value = aws_instance.master.public_ip }
output "worker_ip" { value = aws_instance.worker.public_ip }
