output "urls" {
  value = {
    homepage    = "http://home.localhost"
    uptime_kuma = "http://kuma.localhost"
    it_tools    = "http://tools.localhost"
  }
}

output "network_name" {
  value = docker_network.homelab.name
}
