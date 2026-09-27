output "uptime_kuma_url" {
  value = "http://localhost:${var.uptime_kuma_port}"
}

output "homepage_url" {
  value = "http://localhost:${var.homepage_port}"
}

output "container_id" {
  value = module.uptime_kuma.container_id
}

output "network_name" {
  value = docker_network.homelab.name
}

output "it_tools_url" {
  value = "http://localhost:${var.it_tools_port}"
}
