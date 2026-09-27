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
