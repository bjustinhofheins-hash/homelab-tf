terraform {
  required_version = ">= 1.5.0"

  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 3.0"
    }
  }
}

provider "docker" {
  host = "unix:///var/run/docker.sock"
}

resource "docker_network" "homelab" {
  name = var.network_name
}

resource "docker_volume" "uptime_kuma_data" {
  name = "uptime-kuma-data"
}

resource "docker_image" "uptime_kuma" {
  name         = "louislam/uptime-kuma:${var.uptime_kuma_tag}"
  keep_locally = true
}

resource "docker_container" "uptime_kuma" {
  name    = "uptime-kuma"
  image   = docker_image.uptime_kuma.image_id
  restart = "unless-stopped"

  ports {
    internal = 3001
    external = var.uptime_kuma_port
    ip       = "127.0.0.1"
  }

  volumes {
    volume_name    = docker_volume.uptime_kuma_data.name
    container_path = "/app/data"
  }

  networks_advanced {
    name = docker_network.homelab.name
  }
}
