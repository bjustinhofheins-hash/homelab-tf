terraform {
  required_version = ">= 1.10" # S3 backend use_lockfile, import blocks

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.111.1" # 0.x: pin the minor, upgrades are deliberate
    }
  }
}
