variable "owner" { type = string }

variable "net" {
  type        = string
  description = "The first two numbers of your network, for example 10.87"
}

variable "admin_ip" {
  type        = string
  description = "The only address that may use SSH"
}

variable "public_key" { type = string }

variable "subnets" {
  type = map(object({ number = number, zone = number, public = bool }))
  default = {
    public-a  = { number = 1, zone = 0, public = true }
    public-b  = { number = 2, zone = 1, public = true }
    private-a = { number = 11, zone = 0, public = false }
    private-b = { number = 12, zone = 1, public = false }
  }
}
