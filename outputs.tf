output "uptime_kuma_url" {
  value = "http://localhost:${var.uptime_kuma_port}"
}

output "container_id" {
  value = docker_container.uptime_kuma.id
}

output "network_name" {
  value = docker_network.homelab.name
}
