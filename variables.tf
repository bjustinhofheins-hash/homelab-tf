variable "uptime_kuma_tag" {
  description = "Uptime Kuma image tag"
  type        = string
  default     = "2"
}

variable "uptime_kuma_port" {
  description = "Host port for the Uptime Kuma web UI"
  type        = number
  default     = 3001

  validation {
    condition     = var.uptime_kuma_port > 1024 && var.uptime_kuma_port < 65536
    error_message = "Use an unprivileged port between 1025 and 65535."
  }
}

variable "homepage_port" {
  description = "Host port for the Homepage dashboard"
  type        = number
  default     = 3000
}

variable "network_name" {
  description = "Docker network shared by homelab containers"
  type        = string
  default     = "homelab"
}

variable "it_tools_port" {
  description = "Host port for IT-Tools"
  type        = number
  default     = 8080
}
