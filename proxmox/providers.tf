# Authenticates with an API token for the least-privilege terraform@pve user
# (role TerraformProv), not root. No ssh block: managing existing VMs only needs
# the API. Add one later if a resource needs SSH (disk import, snippets).
provider "proxmox" {
  endpoint  = var.proxmox_endpoint
  api_token = var.proxmox_api_token
  insecure  = var.proxmox_insecure
}
