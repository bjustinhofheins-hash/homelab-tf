variable "proxmox_endpoint" {
  description = "Proxmox VE API endpoint"
  type        = string
  default     = "https://10.61.1.50:8006/"
}

variable "proxmox_api_token" {
  description = "API token as '<token id>=<secret>', e.g. terraform@pve!homelab-tf=xxxxxxxx-..."
  type        = string
  sensitive   = true
}

variable "proxmox_insecure" {
  description = "Skip TLS verification (Proxmox uses a self-signed certificate)"
  type        = bool
  default     = true
}

variable "node_name" {
  description = "Proxmox node the VMs run on"
  type        = string
  default     = "pve"
}
