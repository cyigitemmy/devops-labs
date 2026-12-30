output "web_address" {
  value = "http://${aws_instance.fees["web"].public_ip}/"
}
