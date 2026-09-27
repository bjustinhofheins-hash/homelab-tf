variable "name" {
  description = "Container name"
  type        = string
}

variable "image" {
  description = "Full image reference, including tag"
  type        = string
}

variable "internal_port" {
  description = "Port the app listens on inside the container"
  type        = number
}

variable "external_port" {
  description = "Host port, bound to 127.0.0.1. Leave null to publish no port (reach it through the proxy)."
  type        = number
  default     = null
}

variable "network_name" {
  description = "Docker network to attach to"
  type        = string
}

variable "env" {
  description = "Environment variables as KEY=value strings"
  type        = list(string)
  default     = []
}

variable "volumes" {
  description = "Mounts: set volume_name OR host_path, plus container_path"
  type = list(object({
    container_path = string
    volume_name    = optional(string)
    host_path      = optional(string)
  }))
  default = []
}
