variable "schools" {
  type        = map(object({ port = number, code = string }))
  description = "One entry for each school."
}

variable "db_passwords" {
  type      = map(string)
  sensitive = true
}

module "school" {
  source      = "./school"
  for_each    = var.schools
  name        = each.key
  port        = each.value.port
  code        = each.value.code
  db_password = var.db_passwords[each.key]
}

output "addresses" {
  value = { for name, school in module.school : name => school.address }
}
