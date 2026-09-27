terraform {
  required_providers {
    docker = {
      source = "kreuzwerker/docker"
    }
  }
}

resource "docker_image" "this" {
  name         = var.image
  keep_locally = true
}

resource "docker_container" "this" {
  name    = var.name
  image   = docker_image.this.image_id
  restart = "unless-stopped"
  env     = var.env

  ports {
    internal = var.internal_port
    external = var.external_port
    ip       = "127.0.0.1"
  }

  dynamic "volumes" {
    for_each = var.volumes
    content {
      container_path = volumes.value.container_path
      volume_name    = volumes.value.volume_name
      host_path      = volumes.value.host_path
    }
  }

  networks_advanced {
    name = var.network_name
  }
}
