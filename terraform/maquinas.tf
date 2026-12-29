resource "aws_key_pair" "mini_cloud" {
  key_name   = "mini-cloud-aws"
  public_key = file(var.clave_publica_ssh)
}