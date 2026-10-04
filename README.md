# homelab-tf

Terraform configuration for self-hosted services on my homelab, managed with the [kreuzwerker/docker](https://registry.terraform.io/providers/kreuzwerker/docker/latest) provider.

## Services

| Service | URL | Purpose |
|---------|-----|---------|
| [Homepage](https://gethomepage.dev) | http://home.localhost | Dashboard with system stats, weather, and service status |
| [Uptime Kuma](https://github.com/louislam/uptime-kuma) (v2) | http://kuma.localhost | Service uptime monitoring |
| [IT-Tools](https://github.com/CorentinTh/it-tools) | http://tools.localhost | Browser-based sysadmin utilities |
| [Grafana](https://grafana.com/oss/grafana/) | http://grafana.localhost | Dashboards for metrics and logs |
| [Prometheus](https://prometheus.io) | http://prometheus.localhost | Metrics collection and storage (15-day retention) |
| [Grafana Alloy](https://grafana.com/oss/alloy/) | http://alloy.localhost | Collects container logs and ships them to Loki |
| [Loki](https://grafana.com/oss/loki/) | — (internal) | Log storage (7-day retention) |
| [node-exporter](https://github.com/prometheus/node_exporter) | — (internal) | Host metrics: CPU, memory, disk, load |
| [cAdvisor](https://github.com/google/cadvisor) | — (internal) | Per-container CPU, memory, and network metrics |
| [Caddy](https://caddyserver.com) | — | Reverse proxy routing `*.localhost` to each app |

## Architecture

```
browser ──> 127.0.0.1:80 ──> caddy ──┬──> homepage:3000
                                     ├──> uptime-kuma:3001
                                     ├──> it-tools:80
                                     ├──> grafana:3000
                                     ├──> prometheus:9090
                                     └──> alloy:12345

Metrics:  node-exporter:9100 ─┐
          cadvisor:8080 ──────┴──> prometheus ──> grafana

Logs:     all containers ──> alloy ──> loki:3100 ──> grafana

                        (homelab Docker network)
```

- **Caddy is the only container with a published port**, bound to `127.0.0.1:80`. Everything else is reachable only through the proxy or inside the Docker network.
- All containers share the `homelab` Docker network and reach each other by container name.
- Browsers resolve `*.localhost` to the local machine, so no DNS setup is needed.
- Containers restart automatically after a reboot (`unless-stopped`).

## Layout

```
.
├── main.tf                    # Provider, network, volumes, service modules
├── variables.tf               # Image tag, network name
├── outputs.tf                 # Service URLs
├── caddy/Caddyfile            # Reverse proxy routes
├── homepage-config/           # Homepage YAML config
├── prometheus/prometheus.yml  # Scrape targets
├── grafana/provisioning/      # Data sources (Prometheus, Loki) defined as code
├── loki/loki-config.yaml      # Single-node Loki, filesystem storage, retention
├── alloy/config.alloy         # Log pipeline: discover containers -> label -> ship to Loki
└── modules/
    └── docker-service/        # Reusable module: image + container + network + mounts + optional port
```

## Requirements

- Terraform >= 1.5
- Docker 25 or newer, with the current user in the `docker` group
- Port 80 free on the host

## Usage

```bash
terraform init
terraform apply
```

Run `terraform init` again whenever a new `module` block is added.

To tear everything down (this also deletes the Uptime Kuma, Prometheus, Grafana, and Loki data volumes):

```bash
terraform destroy
```

## Adding a service

**1. Add a module block to `main.tf`.** Leave out `external_port`, so Caddy is the only way in:

```hcl
module "example" {
  source = "./modules/docker-service"

  name          = "example"
  image         = "nginx:latest"
  internal_port = 80
  network_name  = docker_network.homelab.name
}
```

**2. Add a route to `caddy/Caddyfile`:**

```
http://example.localhost {
	reverse_proxy example:80
}
```

**3. Init, apply, and reload Caddy:**

```bash
terraform init
terraform apply
docker exec caddy caddy reload --config /etc/caddy/Caddyfile
```

**4. (Optional) Add a tile to `homepage-config/services.yaml`.** Use `http://example.localhost` for `href`, and `http://example:80` for `siteMonitor`.

New containers show up in Loki automatically; Alloy discovers them within about a minute.

### Module inputs

| Input | Required | Description |
|-------|----------|-------------|
| `name` | yes | Container name (also its hostname on the network) |
| `image` | yes | Full image reference, including tag |
| `internal_port` | yes | Port the app listens on inside the container |
| `network_name` | yes | Docker network to attach to |
| `external_port` | no | Host port bound to `127.0.0.1`. Omit to publish no port. |
| `env` | no | List of `KEY=value` strings |
| `command` | no | Override the image's default command/arguments |
| `pid_mode` | no | Set to `"host"` to share the host's process namespace |
| `volumes` | no | List of mounts: `volume_name` or `host_path`, plus `container_path`, optional `read_only` |

## Variables

| Name | Default | Description |
|------|---------|-------------|
| `uptime_kuma_tag` | `2` | Uptime Kuma image tag |
| `network_name` | `homelab` | Shared Docker network name |

## Monitoring and logs

**Grafana dashboards**
- *Node Exporter Full* (ID 1860): host CPU, memory, disk, load
- Imported dashboards live in Grafana's database, not in this repo

**Useful queries** (Grafana → Explore)

| Data source | Query | Shows |
|-------------|-------|-------|
| Prometheus | `up` | Health of every scrape target (1 = up) |
| Prometheus | `sum by (name) (rate(container_cpu_usage_seconds_total{name!=""}[1m]))` | CPU cores used per container |
| Prometheus | `container_memory_usage_bytes{name!=""}` | Memory per container |
| Loki | `{container="caddy"}` | One container's logs |
| Loki | `{container=~".+"} \|= "error"` | Search all logs for "error" |

## Config notes

- **Prometheus** re-reads `prometheus.yml` on a reload signal: `docker kill -s HUP prometheus`
- **Grafana** reads data source files only at startup. After editing `grafana/provisioning/`, run `docker restart grafana`.
- **Grafana** takes a minute or two to start on first boot while it builds its database.
- **Grafana** admin password can be reset with `docker exec -it grafana grafana cli admin reset-admin-password '<new>'`.
- **Homepage** runs as root, so files it creates in `homepage-config/` are root-owned. Take them back with `sudo chown -R $USER:$USER homepage-config`.
- **Homepage** only accepts requests for hosts listed in `HOMEPAGE_ALLOWED_HOSTS` (set to `home.localhost`).
- **Caddy** mounts the whole `caddy/` folder rather than the single file, so edits are always picked up after a reload.
- **Debugging tip:** when a container lacks the tools you need, run a throwaway one on the same network, e.g. `docker run --rm --network homelab curlimages/curl -s http://loki:3100/ready`.

## Security

- Every service is bound to localhost; nothing is reachable from other devices on the network.
- **cAdvisor and Alloy mount the Docker socket.** Mounting it read-only does not limit what the API allows, so both effectively have full control of Docker. This is the standard trade-off for container metrics and log collection; no other container has socket access.
- node-exporter has a read-only view of the host filesystem and shares the host process namespace.
- Prometheus, Loki, and Alloy have no authentication; they are reachable only through localhost or the Docker network.
- Uptime Kuma has 2FA enabled.
- State is stored locally and excluded from git.

## Roadmap

- [x] Uptime Kuma
- [x] Homepage dashboard
- [x] Reusable `docker-service` module
- [x] IT-Tools
- [x] Caddy reverse proxy (only published port)
- [x] Metrics: Prometheus, node-exporter, cAdvisor, Grafana
- [x] Logs: Loki and Grafana Alloy
- [ ] Grafana dashboards provisioned as code
- [ ] Alerting (e.g. disk almost full, container down)
- [ ] Remote state backend (MinIO, via a separate bootstrap stack)
- [ ] Proxmox VMs with the `bpg/proxmox` provider
