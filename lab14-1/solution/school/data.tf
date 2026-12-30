resource "docker_container" "db" {
  name    = "${var.name}-db"
  image   = "postgres:17-alpine"
  restart = "unless-stopped"
  wait    = true
  env = [
    "POSTGRES_DB=fees", "POSTGRES_USER=fees",
    "POSTGRES_PASSWORD=${var.db_password}",
  ]
  volumes {
    volume_name    = docker_volume.data.name
    container_path = "/var/lib/postgresql/data"
  }
  networks_advanced {
    name    = docker_network.back.name
    aliases = ["db"]
  }
  healthcheck {
    test     = ["CMD-SHELL", "pg_isready -h 127.0.0.1 -U fees -d fees"]
    interval = "5s"
  }
}

resource "docker_container" "queue" {
  name    = "${var.name}-queue"
  image   = "redis:8-alpine"
  restart = "unless-stopped"
  networks_advanced {
    name    = docker_network.back.name
    aliases = ["queue"]
  }
}
