terraform {
  required_providers {
    docker = { source = "kreuzwerker/docker" }
  }
}

locals {
  registry = "localhost:5000"
  backend = [
    "DB_HOST=db", "DB_NAME=fees", "DB_USER=fees",
    "DB_PASSWORD=${var.db_password}", "QUEUE_HOST=queue",
  ]
}

resource "docker_network" "front" {
  name = "${var.name}-front"
}

resource "docker_network" "back" {
  name     = "${var.name}-back"
  internal = true
}

resource "docker_volume" "data" {
  name = "${var.name}-data"
  lifecycle {
    prevent_destroy = true
  }
}

resource "docker_image" "fees" {
  for_each     = toset(["web", "api", "worker"])
  name         = "${local.registry}/fees-${each.key}:${var.release}"
  keep_locally = true
}
