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
  name     = var.name
  image    = docker_image.this.image_id
  restart  = "unless-stopped"
  env      = var.env
  command  = var.command
  pid_mode = var.pid_mode

  # Publish a host port only if one was given
  dynamic "ports" {
    for_each = var.external_port == null ? [] : [var.external_port]
    content {
      internal = var.internal_port
      external = ports.value
      ip       = "127.0.0.1"
    }
  }

  dynamic "volumes" {
    for_each = var.volumes
    content {
      container_path = volumes.value.container_path
      volume_name    = volumes.value.volume_name
      host_path      = volumes.value.host_path
      read_only      = volumes.value.read_only
    }
  }
  dynamic "upload" {
    for_each = var.uploads
    content {
      file    = upload.value.file
      content = upload.value.content
    }
  }
  networks_advanced {
    name = var.network_name
  }
}
