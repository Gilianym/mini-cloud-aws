resource "aws_key_pair" "mini_cloud" {
  key_name   = "mini-cloud-aws"
  public_key = file(var.clave_publica_ssh)
}

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

locals {
  nodos = {
    cp = "control-plane"
    w1 = "worker"
    w2 = "worker"
  }
}

resource "aws_instance" "nodo" {
  for_each = local.nodos

  ami                    = data.aws_ami.ubuntu.id
  instance_type          = "t3.small"
  subnet_id              = aws_subnet.publica.id
  vpc_security_group_ids = [aws_security_group.nodos.id]
  key_name               = aws_key_pair.mini_cloud.key_name

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
    encrypted   = true
  }

  metadata_options {
    http_tokens = "required"
  }

  tags = {
    Name = "mini-cloud-${each.key}"
    Rol  = each.value
  }
}