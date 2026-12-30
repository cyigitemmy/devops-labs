# Practice Set, exercise 3. Three faults, one after another. It makes nothing real.
variable "school" {
  type    = string
  default = "grammar"
}

resource "terraform_data" "office" {
  input = var.scool
}

resource "terraform_data" "gate" {
  input = terraform_data.guard.output
}

resource "terraform_data" "guard" {
  input = terraform_data.gate.output
}

output "office" {
  value = terraform_data.office
}

output "guard" {
  value = terraform_data.guard.name
}
