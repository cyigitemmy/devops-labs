resource "docker_container" "api" {
  name    = "${var.name}-api"
  image   = docker_image.fees["api"].image_id
  restart = "unless-stopped"
  env     = local.backend
  networks_advanced {
    name    = docker_network.back.name
    aliases = ["api"]
  }
  networks_advanced {
    name    = docker_network.front.name
    aliases = ["api"]
  }
  depends_on = [docker_container.db, docker_container.queue]
}

resource "docker_container" "worker" {
  name    = "${var.name}-worker"
  image   = docker_image.fees["worker"].image_id
  restart = "unless-stopped"
  env     = local.backend
  networks_advanced {
    name = docker_network.back.name
  }
  depends_on = [docker_container.api]
}

resource "docker_container" "web" {
  name    = "${var.name}-web"
  image   = docker_image.fees["web"].image_id
  restart = "unless-stopped"
  env = [
    "API_HOST=api", "SCHOOL_CODE=${var.code}", "VERSION=${var.release}",
  ]
  networks_advanced {
    name = docker_network.front.name
  }
  ports {
    internal = 8080
    external = var.port
    ip       = "127.0.0.1"
  }
  depends_on = [docker_container.api]
}
