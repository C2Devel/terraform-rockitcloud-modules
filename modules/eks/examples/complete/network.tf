data "aws_availability_zones" "available" {}

resource "aws_vpc" "this" {
  cidr_block = "10.42.0.0/16"

  tags = {
    Name = "complete-rockitcloud-eks"
  }
}

resource "aws_subnet" "this" {
  # HA control plane can span up to three AZs when the region provides them.
  count = min(3, length(data.aws_availability_zones.available.names))

  availability_zone = data.aws_availability_zones.available.names[count.index]
  cidr_block        = cidrsubnet(aws_vpc.this.cidr_block, 8, count.index)
  vpc_id            = aws_vpc.this.id

  tags = {
    Name = "complete-rockitcloud-eks-${count.index + 1}"
  }
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = "complete-rockitcloud-eks"
  }
}

resource "aws_nat_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = "complete-rockitcloud-eks"
  }

  depends_on = [aws_internet_gateway.this]
}

resource "aws_route_table" "this" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.this.id
  }

  tags = {
    Name = "complete-rockitcloud-eks"
  }
}

resource "aws_route_table_association" "this" {
  count = length(aws_subnet.this)

  subnet_id      = aws_subnet.this[count.index].id
  route_table_id = aws_route_table.this.id
}
