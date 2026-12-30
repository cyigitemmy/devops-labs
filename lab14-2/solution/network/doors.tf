resource "aws_security_group" "web" {
  name        = "fees-web"
  description = "Web server"
  vpc_id      = aws_vpc.fees.id
}

resource "aws_security_group" "db" {
  name        = "fees-db"
  description = "Database"
  vpc_id      = aws_vpc.fees.id
}

resource "aws_vpc_security_group_ingress_rule" "page" {
  security_group_id = aws_security_group.web.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
}

resource "aws_vpc_security_group_ingress_rule" "ssh" {
  security_group_id = aws_security_group.web.id
  cidr_ipv4         = "${var.admin_ip}/32"
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
}

resource "aws_vpc_security_group_ingress_rule" "database" {
  security_group_id            = aws_security_group.db.id
  referenced_security_group_id = aws_security_group.web.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

resource "aws_vpc_security_group_egress_rule" "out" {
  for_each = {
    web = aws_security_group.web.id
    db  = aws_security_group.db.id
  }
  security_group_id = each.value
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

# A rule that somebody adds by hand must be noticed, and removed.
resource "aws_vpc_security_group_rules_exclusive" "web" {
  security_group_id = aws_security_group.web.id
  ingress_rule_ids = [
    aws_vpc_security_group_ingress_rule.page.id,
    aws_vpc_security_group_ingress_rule.ssh.id,
  ]
  egress_rule_ids = [aws_vpc_security_group_egress_rule.out["web"].id]
}

resource "aws_vpc_security_group_rules_exclusive" "db" {
  security_group_id = aws_security_group.db.id
  ingress_rule_ids  = [aws_vpc_security_group_ingress_rule.database.id]
  egress_rule_ids   = [aws_vpc_security_group_egress_rule.out["db"].id]
}
