resource "aws_vpc" "mini_cloud" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name = "mini-cloud-vpc"
  }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.mini_cloud.id

  tags = {
    Name = "mini-cloud-igw"
  }
}

resource "aws_subnet" "publica" {
  vpc_id                  = aws_vpc.mini_cloud.id
  cidr_block              = "10.0.1.0/24"
  availability_zone       = "eu-north-1a"
  map_public_ip_on_launch = true

  tags = {
    Name = "mini-cloud-subnet-publica"
  }
}

resource "aws_route_table" "publica" {
  vpc_id = aws_vpc.mini_cloud.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = {
    Name = "mini-cloud-rt-publica"
  }
}

resource "aws_route_table_association" "publica" {
  subnet_id      = aws_subnet.publica.id
  route_table_id = aws_route_table.publica.id
}