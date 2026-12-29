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