terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

# 1. Đẩy SSH Key
resource "aws_key_pair" "deployer" {
  key_name   = "deployer-key-v2"
  public_key = file("~/.ssh/aws_key.pub")
}

# 2. TẠO SECURITY GROUP (PHIÊN BẢN BẢO MẬT CAO)
resource "aws_security_group" "k8s_sg" {
  name        = "k8s_security_group_v2"
  description = "Secured K8s Firewall"

  # --- SSH Port 22 (Cho Ansible chạy lần đầu) ---
  ingress {
    description = "SSH standard from Admin IP only"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    # CHỈ CHO PHÉP IP CỦA BẠN
    cidr_blocks = ["113.190.252.173/32"]
  }

  # --- SSH Port 2222 (Sau khi Hardening) ---
  ingress {
    description = "SSH custom from Admin IP only"
    from_port   = 2222
    to_port     = 2222
    protocol    = "tcp"
    # CHỈ CHO PHÉP IP CỦA BẠN
    cidr_blocks = ["113.190.252.173/32"]
  }

  # --- K8s API Server (6443) ---
  # Tạm thời mở cho IP bạn để kubectl từ máy bạn kết nối được
  ingress {
    description = "K8s API from Admin IP"
    from_port   = 6443
    to_port     = 6443
    protocol    = "tcp"
    cidr_blocks = ["113.190.252.173/32"]
  }

  # --- GIAO TIẾP NỘI BỘ (Internal Cluster) ---
  # Thay vì mở 0.0.0.0/0, chỉ cho phép các máy thuộc SG này nói chuyện với nhau
  ingress {
    description = "Internal Self Reference"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    self        = true
  }

  # --- NODEPORT (Ứng dụng) ---
  # Mở cho thế giới vào xem Web (Hoặc giới hạn lại nếu muốn)
  ingress {
    description = "NodePort Services"
    from_port   = 30000
    to_port     = 32767
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # --- OUTBOUND (Ra Internet để tải gói tin) ---
  egress {
    description = "Allow All Outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# 3. Tìm AMI Ubuntu mới nhất
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]
  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

# 4. TẠO MASTER (BẢO MẬT)
resource "aws_instance" "master" {
  ami           = data.aws_ami.ubuntu.id
  instance_type = "t3.micro"
  key_name      = aws_key_pair.deployer.key_name
  vpc_security_group_ids = [aws_security_group.k8s_sg.id]

  # Bật mã hóa ổ cứng (Fix lỗi Trivy AVD-AWS-0131)
  root_block_device {
    volume_size = 10
    encrypted   = true
  }

  # Bắt buộc dùng Token v2 (Fix lỗi Trivy AVD-AWS-0028)
  metadata_options {
    http_tokens   = "required"
    http_endpoint = "enabled"
  }

  tags = { Name = "K8s-Master" }
}

# 5. TẠO WORKER (BẢO MẬT)
resource "aws_instance" "worker" {
  ami           = data.aws_ami.ubuntu.id
  instance_type = "t3.micro"
  key_name      = aws_key_pair.deployer.key_name
  vpc_security_group_ids = [aws_security_group.k8s_sg.id]

  # Bật mã hóa
  root_block_device {
    volume_size = 10
    encrypted   = true
  }

  # Bật IMDSv2
  metadata_options {
    http_tokens   = "required"
    http_endpoint = "enabled"
  }

  tags = { Name = "K8s-Worker" }
}

# 6. Xuất thông tin
output "master_ip" {
  value = aws_instance.master.public_ip
}

output "worker_ip" {
  value = aws_instance.worker.public_ip
}
