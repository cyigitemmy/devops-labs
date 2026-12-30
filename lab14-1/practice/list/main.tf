# Practice Set, exercise 1. It needs no provider and makes nothing real.
variable "schools" {
  type    = list(string)
  default = ["grammar", "girls", "technical"]
}

resource "terraform_data" "by_number" {
  count            = length(var.schools)
  input            = var.schools[count.index]
  triggers_replace = var.schools[count.index]
}

resource "terraform_data" "by_name" {
  for_each         = toset(var.schools)
  input            = each.key
  triggers_replace = each.key
}
