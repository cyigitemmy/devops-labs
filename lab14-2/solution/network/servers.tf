data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical, the makers of Ubuntu
  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

resource "aws_key_pair" "fees" {
  key_name   = "fees"
  public_key = var.public_key
}

locals {
  servers = {
    web = { subnet = "public-a", group = aws_security_group.web.id }
    db  = { subnet = "private-a", group = aws_security_group.db.id }
  }
}

resource "aws_instance" "fees" {
  for_each               = local.servers
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = "t3.micro"
  key_name               = aws_key_pair.fees.key_name
  subnet_id              = aws_subnet.all[each.value.subnet].id
  vpc_security_group_ids = [each.value.group]
  user_data              = file("${path.module}/${each.key}.sh")
  tags                   = { Name = each.key }

  metadata_options { http_tokens = "required" }
  root_block_device {
    volume_size = 8
    volume_type = "gp3"
    encrypted   = true
  }
  lifecycle { ignore_changes = [ami] } # a new image must not replace the server
}
