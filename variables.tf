variable "uptime_kuma_tag" {
  description = "Uptime Kuma image tag"
  type        = string
  default     = "2"
}

variable "network_name" {
  description = "Docker network shared by homelab containers"
  type        = string
  default     = "homelab"
}

variable "ntfy_grafana_token" {
  description = "ntfy access token Grafana uses to publish alerts"
  type        = string
  sensitive   = true
}

variable "linkstack_tag" {
  description = "LinkStack image tag"
  type        = string
  default     = "latest"
}

variable "cloudflared_tag" {
  description = "cloudflared image tag"
  type        = string
  default     = "2026.10.3"
}

variable "cloudflared_tunnel_token" {
  description = "Token for the jlab Cloudflare Tunnel"
  type        = string
  sensitive   = true
}
