data "aws_availability_zones" "open" {
  state = "available"
  filter {
    name   = "zone-type"
    values = ["availability-zone"]
  }
}

resource "aws_vpc" "fees" {
  cidr_block = "${var.net}.0.0/16"
  tags       = { Name = "fees" }
}

resource "aws_subnet" "all" {
  for_each          = var.subnets
  vpc_id            = aws_vpc.fees.id
  cidr_block        = cidrsubnet(aws_vpc.fees.cidr_block, 8, each.value.number)
  availability_zone = data.aws_availability_zones.open.names[each.value.zone]
  # Only a server in a public subnet gets a public address.
  map_public_ip_on_launch = each.value.public
  tags                    = { Name = each.key }
}

resource "aws_internet_gateway" "fees" {
  vpc_id = aws_vpc.fees.id
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.fees.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.fees.id
  }
}

resource "aws_route_table_association" "public" {
  for_each       = { for name, s in var.subnets : name => s if s.public }
  subnet_id      = aws_subnet.all[each.key].id
  route_table_id = aws_route_table.public.id
}
