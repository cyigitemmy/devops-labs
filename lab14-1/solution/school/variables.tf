variable "name" {
  type        = string
  description = "Short name of the school. It begins every name in Docker."
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,20}$", var.name))
    error_message = "Use 2 to 21 small letters, numbers and dashes."
  }
}

variable "port" {
  type        = number
  description = "The page answers at this port of your own machine."
}

variable "code" {
  type        = string
  description = "School code, shown on the page."
}

variable "db_password" {
  type      = string
  sensitive = true
}

variable "release" {
  type    = string
  default = "1.3.2"
}
