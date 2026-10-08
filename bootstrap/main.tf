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

variable "garage_rpc_secret" {
  description = "Shared secret for Garage's internal RPC"
  type        = string
  sensitive   = true
}

# Separate network: the bootstrap stack must not depend on anything in homelab-tf
resource "docker_network" "bootstrap" {
  name = "bootstrap"
}

resource "docker_volume" "garage_meta" {
  name = "garage-meta"
}

resource "docker_volume" "garage_data" {
  name = "garage-data"
}

module "garage" {
  source = "../modules/docker-service"

  name          = "garage"
  image         = "dxflrs/garage:v2.4.1"
  internal_port = 3900
  external_port = 3900 # S3 API on 127.0.0.1:3900, for Terraform on this machine
  network_name  = docker_network.bootstrap.name

  command = ["/garage", "server", "--single-node"]
  env     = ["GARAGE_RPC_SECRET=${var.garage_rpc_secret}"]

  volumes = [
    {
      host_path      = abspath("${path.module}/garage.toml")
      container_path = "/etc/garage.toml"
      read_only      = true
    },
    {
      volume_name    = docker_volume.garage_meta.name
      container_path = "/var/lib/garage/meta"
    },
    {
      volume_name    = docker_volume.garage_data.name
      container_path = "/var/lib/garage/data"
    },
  ]
}
