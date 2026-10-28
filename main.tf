terraform {
  required_version = ">= 1.5.0"

  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 3.0"
    }
  }
}

provider "docker" {
  host = "unix:///var/run/docker.sock"
}

resource "docker_network" "homelab" {
  name = var.network_name
}

resource "docker_volume" "uptime_kuma_data" {
  name = "uptime-kuma-data"
}

# ---------- Reverse proxy (the only published port) ----------

module "caddy" {
  source = "./modules/docker-service"

  name          = "caddy"
  image         = "caddy:2"
  internal_port = 80
  external_port = 80
  network_name  = docker_network.homelab.name

  volumes = [{
    host_path      = abspath("${path.module}/caddy")
    container_path = "/etc/caddy"
  }]
}

# ---------- Apps (reachable only through Caddy) ----------

module "uptime_kuma" {
  source = "./modules/docker-service"

  name          = "uptime-kuma"
  external_port = 8093 # for tailscale serve
  image         = "louislam/uptime-kuma:${var.uptime_kuma_tag}"
  internal_port = 3001
  network_name  = docker_network.homelab.name

  volumes = [{
    volume_name    = docker_volume.uptime_kuma_data.name
    container_path = "/app/data"
  }]
}

module "homepage" {
  source = "./modules/docker-service"

  name          = "homepage"
  external_port = 8092 # for tailscale serve
  image         = "ghcr.io/gethomepage/homepage:latest"
  internal_port = 3000
  network_name  = docker_network.homelab.name

  env = ["HOMEPAGE_ALLOWED_HOSTS=home.localhost,jlab.tail04c949.ts.net:10000"]

  volumes = [{
    host_path      = abspath("${path.module}/homepage-config")
    container_path = "/app/config"
  }]
}

module "it_tools" {
  source = "./modules/docker-service"

  name          = "it-tools"
  external_port = 8094 # for tailscale serve
  image         = "corentinth/it-tools:latest"
  internal_port = 80
  network_name  = docker_network.homelab.name
}

# Tell Terraform these resources moved into modules (don't recreate them)
moved {
  from = docker_image.uptime_kuma
  to   = module.uptime_kuma.docker_image.this
}

moved {
  from = docker_container.uptime_kuma
  to   = module.uptime_kuma.docker_container.this
}

moved {
  from = docker_image.homepage
  to   = module.homepage.docker_image.this
}

moved {
  from = docker_container.homepage
  to   = module.homepage.docker_container.this
}

# ---------- Monitoring ----------

resource "docker_volume" "prometheus_data" {
  name = "prometheus-data"
}

resource "docker_volume" "grafana_data" {
  name = "grafana-data"
}

module "prometheus" {
  source = "./modules/docker-service"

  name          = "prometheus"
  image         = "prom/prometheus:latest"
  internal_port = 9090
  network_name  = docker_network.homelab.name

  command = [
    "--config.file=/etc/prometheus/prometheus.yml",
    "--storage.tsdb.path=/prometheus",
    "--storage.tsdb.retention.time=15d",
  ]

  volumes = [
    {
      host_path      = abspath("${path.module}/prometheus")
      container_path = "/etc/prometheus"
      read_only      = true
    },
    {
      volume_name    = docker_volume.prometheus_data.name
      container_path = "/prometheus"
    },
  ]
}

module "node_exporter" {
  source = "./modules/docker-service"

  name          = "node-exporter"
  image         = "prom/node-exporter:latest"
  internal_port = 9100
  network_name  = docker_network.homelab.name
  pid_mode      = "host"
  command       = ["--path.rootfs=/host"]

  # Read-only view of the whole host filesystem, so it can report disk usage
  volumes = [{
    host_path      = "/"
    container_path = "/host"
    read_only      = true
  }]
}

module "grafana" {
  source = "./modules/docker-service"

  name          = "grafana"
  external_port = 8091 # for tailscale serve
  image         = "grafana/grafana:latest"
  internal_port = 3000
  network_name  = docker_network.homelab.name

  env = ["GF_SERVER_ROOT_URL=https://jlab.tail04c949.ts.net:8443", "NTFY_TOKEN=${var.ntfy_grafana_token}"]

  volumes = [
    {
      volume_name    = docker_volume.grafana_data.name
      container_path = "/var/lib/grafana"
    },
    {
      host_path      = abspath("${path.module}/grafana/provisioning")
      container_path = "/etc/grafana/provisioning"
      read_only      = true
    },
  ]
}

module "cadvisor" {
  source = "./modules/docker-service"

  name          = "cadvisor"
  image         = "ghcr.io/google/cadvisor:v0.60.5"
  internal_port = 8080
  network_name  = docker_network.homelab.name

  command = [
    "--docker_only=true",          # only report Docker containers, not every system process
    "--housekeeping_interval=15s", # match Prometheus' scrape interval (cAdvisor is CPU-hungry by default)
  ]

  volumes = [
    { host_path = "/", container_path = "/rootfs", read_only = true },
    { host_path = "/var/run", container_path = "/var/run", read_only = true },
    { host_path = "/sys", container_path = "/sys", read_only = true },
    { host_path = "/var/lib/docker", container_path = "/var/lib/docker", read_only = true },
    { host_path = "/dev/disk", container_path = "/dev/disk", read_only = true },
  ]
}

# ---------- Logs ----------

resource "docker_volume" "loki_data" {
  name = "loki-data"
}

module "loki" {
  source = "./modules/docker-service"

  name          = "loki"
  image         = "grafana/loki:3.7.8"
  internal_port = 3100
  network_name  = docker_network.homelab.name

  command = ["-config.file=/etc/loki/loki-config.yaml"]

  volumes = [
    {
      host_path      = abspath("${path.module}/loki")
      container_path = "/etc/loki"
      read_only      = true
    },
    {
      volume_name    = docker_volume.loki_data.name
      container_path = "/loki"
    },
  ]
}

module "alloy" {
  source = "./modules/docker-service"

  name          = "alloy"
  image         = "grafana/alloy:v1.20.1"
  internal_port = 12345
  network_name  = docker_network.homelab.name

  command = [
    "run",
    "--server.http.listen-addr=0.0.0.0:12345",
    "--storage.path=/var/lib/alloy/data",
    "/etc/alloy/config.alloy",
  ]

  volumes = [
    {
      host_path      = abspath("${path.module}/alloy")
      container_path = "/etc/alloy"
      read_only      = true
    },
    {
      host_path      = "/var/run/docker.sock"
      container_path = "/var/run/docker.sock"
      read_only      = true
    },
  ]
}

# ---------- Notifications ----------

resource "docker_volume" "ntfy_cache" {
  name = "ntfy-cache"
}

module "ntfy" {
  source = "./modules/docker-service"

  name          = "ntfy"
  image         = "binwiederhier/ntfy:latest"
  internal_port = 80
  external_port = 8090 # bound to 127.0.0.1, for tailscale serve
  network_name  = docker_network.homelab.name

  command = ["serve"]

  volumes = [
    {
      host_path      = abspath("${path.module}/ntfy")
      container_path = "/etc/ntfy"
      read_only      = true
    },
    {
      volume_name    = docker_volume.ntfy_cache.name
      container_path = "/var/cache/ntfy"
    },
  ]
}

# --- LinkStack (links.jetsammusic.com) ---

resource "docker_volume" "linkstack_data" {
  name = "linkstack-data"
}

module "linkstack" {
  source = "./modules/docker-service"

  name          = "linkstack"
  image         = "linkstackorg/linkstack:${var.linkstack_tag}"
  internal_port = 80
  external_port = 8190 # local only, for the setup wizard and admin
  network_name  = docker_network.public.name

  env = [
    "TZ=America/Denver",
    "SERVER_ADMIN=booking@jetsammusic.com",
    "HTTP_SERVER_NAME=links.jetsammusic.com",
    "HTTPS_SERVER_NAME=links.jetsammusic.com",
    "PHP_MEMORY_LIMIT=256M",
    "UPLOAD_MAX_FILESIZE=8M",
  ]

  # Must be a named volume: an empty host folder would hide the app's files
  volumes = [{
    volume_name    = docker_volume.linkstack_data.name
    container_path = "/htdocs"
  }]
  # Mitigation for CVE-2026-115560 until PHP ships a fix
  uploads = [{
    file    = "/etc/php83/conf.d/99-upload-progress.ini"
    content = "session.upload_progress.enabled = 0\n"
  }]

}

# --- Cloudflare Tunnel (jlab) ---

module "cloudflared" {
  source = "./modules/docker-service"

  name          = "cloudflared"
  image         = "cloudflare/cloudflared:${var.cloudflared_tag}"
  internal_port = 2000 # metrics endpoint, not published
  network_name  = docker_network.public.name

  command = ["tunnel", "--no-autoupdate", "--metrics", "0.0.0.0:2000", "run"]
  env     = ["TUNNEL_TOKEN=${var.cloudflared_tunnel_token}"]
}

# Isolated network for internet-facing services (LinkStack + tunnel only)
resource "docker_network" "public" {
  name = "public"
}
