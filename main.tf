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

module "uptime_kuma" {
  source = "./modules/docker-service"

  name          = "uptime-kuma"
  image         = "louislam/uptime-kuma:${var.uptime_kuma_tag}"
  internal_port = 3001
  external_port = var.uptime_kuma_port
  network_name  = docker_network.homelab.name

  volumes = [{
    volume_name    = docker_volume.uptime_kuma_data.name
    container_path = "/app/data"
  }]
}

module "homepage" {
  source = "./modules/docker-service"

  name          = "homepage"
  image         = "ghcr.io/gethomepage/homepage:latest"
  internal_port = 3000
  external_port = var.homepage_port
  network_name  = docker_network.homelab.name

  env = ["HOMEPAGE_ALLOWED_HOSTS=localhost:${var.homepage_port},home.localhost"]

  volumes = [{
    host_path      = abspath("${path.module}/homepage-config")
    container_path = "/app/config"
  }]
}
module "it_tools" {
  source = "./modules/docker-service"

  name          = "it-tools"
  image         = "corentinth/it-tools:latest"
  internal_port = 80
  external_port = var.it_tools_port
  network_name  = docker_network.homelab.name
}
module "caddy" {
  source = "./modules/docker-service"

  name          = "caddy"
  image         = "caddy:2"
  internal_port = 80
  external_port = 80
  network_name  = docker_network.homelab.name

  volumes = [{
    host_path      = abspath("${path.module}/caddy")
    container_path = "/etc/caddy"
  }]
}
# Tell Terraform these resources moved into modules (don't recreate them)
moved {
  from = docker_image.uptime_kuma
  to   = module.uptime_kuma.docker_image.this
}

moved {
  from = docker_container.uptime_kuma
  to   = module.uptime_kuma.docker_container.this
}

moved {
  from = docker_image.homepage
  to   = module.homepage.docker_image.this
}

moved {
  from = docker_container.homepage
  to   = module.homepage.docker_container.this
}
