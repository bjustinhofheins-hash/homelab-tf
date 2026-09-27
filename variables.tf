variable "uptime_kuma_tag" {
  type    = string
  default = "2"
}

variable "uptime_kuma_port" {
  type    = number
  default = 3001

  validation {
    condition     = var.uptime_kuma_port > 1024 && var.uptime_kuma_port < 65536
    error_message = "Use an unprivileged port between 1025 and 65535."
  }
}

variable "network_name" {
  type    = string
  default = "homelab"
}
