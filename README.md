# homelab-tf

Terraform configuration for self-hosted services on my homelab, managed with the [kreuzwerker/docker](https://registry.terraform.io/providers/kreuzwerker/docker/latest) provider.

## Services

| Service | URL | Purpose |
|---------|-----|---------|
| [Homepage](https://gethomepage.dev) | http://home.localhost | Dashboard with system stats, weather, and service status |
| [Uptime Kuma](https://github.com/louislam/uptime-kuma) (v2) | http://kuma.localhost | Service uptime monitoring |
| [IT-Tools](https://github.com/CorentinTh/it-tools) | http://tools.localhost | Browser-based sysadmin utilities |
| [Grafana](https://grafana.com/oss/grafana/) | http://grafana.localhost | Dashboards, log search, and alerting |
| [Prometheus](https://prometheus.io) | http://prometheus.localhost | Metrics collection and storage (15-day retention) |
| [Grafana Alloy](https://grafana.com/oss/alloy/) | http://alloy.localhost | Collects container logs and ships them to Loki |
| [ntfy](https://ntfy.sh) | http://ntfy.localhost · https://jlab.tail04c949.ts.net | Push notifications for alerts (phone via Tailscale) |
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
                                     ├──> alloy:12345
                                     └──> ntfy:80

Metrics:  node-exporter:9100 ─┐
          cadvisor:8080 ──────┴──> prometheus ──> grafana

Logs:     all containers ──> alloy ──> loki:3100 ──> grafana

Alerts:   grafana rules ──> ntfy:80 ──> Apple push ──> iPhone
          iPhone (Tailscale) ──> https://jlab.tail04c949.ts.net ──> tailscale serve ──> 127.0.0.1:8090 ──> ntfy

                        (homelab Docker network)
```

- Only two ports are published on the host, both bound to `127.0.0.1`:
  - `80`: Caddy, for all `*.localhost` sites
  - `8090`: ntfy, for `tailscale serve`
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
├── grafana/provisioning/
│   ├── datasources/           # Prometheus (fixed UID) and Loki
│   └── alerting/              # ntfy contact point, notification policy, alert rules
├── loki/loki-config.yaml      # Single-node Loki, filesystem storage, retention
├── alloy/config.alloy         # Log pipeline: discover containers -> label -> ship to Loki
├── ntfy/server.yml            # ntfy server config (base URL, iOS upstream, cache)
└── modules/
    └── docker-service/        # Reusable module: image + container + network + mounts + optional port
```

## Requirements

- Terraform >= 1.5
- Docker 25 or newer, with the current user in the `docker` group
- Port 80 and 8090 free on the host
- Tailscale (see [Host setup](#host-setup-not-managed-by-terraform))

## Usage

```bash
terraform init
terraform apply
```

Run `terraform init` again whenever a new `module` block is added.

To tear everything down (this also deletes the Uptime Kuma, Prometheus, Grafana, Loki, and ntfy data volumes):

```bash
terraform destroy
```

## Host setup (not managed by Terraform)

These live on the host itself, outside Terraform state. Redo them on a fresh machine.

**Firewall**
```bash
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow in on tailscale0   # tailnet devices only
sudo ufw enable
```

**Automatic security updates**
```bash
sudo apt install unattended-upgrades
sudo dpkg-reconfigure -plow unattended-upgrades
```

**Tailscale**
```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up
sudo tailscale serve --bg http://127.0.0.1:8090   # publishes ntfy to the tailnet over HTTPS
sudo tailscale serve --bg --https=8443 http://127.0.0.1:8091   # Grafana
sudo tailscale serve --bg --https=10000 http://127.0.0.1:8092  # Homepage
tailscale serve status
```

In the Tailscale admin console: MagicDNS on, HTTPS certificates enabled, key expiry disabled for `jlab`.

To stop serving ntfy: `sudo tailscale serve --https=443 off`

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

## Alerting

Alerts are defined entirely in code under `grafana/provisioning/alerting/` and are read-only in the Grafana UI.

| Rule | Condition | Pending |
|------|-----------|---------|
| Target down | `up` below 1 | 1m |
| Disk almost full | root filesystem above 85% | 5m |
| Memory pressure | memory usage above 90% | 5m |
| CPU pegged | CPU usage above 90% | 10m |

**Delivery:** Grafana sends a webhook to `http://ntfy:80/homelab-alerts?template=grafana`. ntfy's built-in `grafana` template formats it, and the ntfy iPhone app (subscribed to `homelab-alerts` on `https://jlab.tail04c949.ts.net`) receives it as a push notification. For iOS, ntfy relays only a wake-up signal through ntfy.sh to Apple; the alert content is fetched from this server over Tailscale.

**Notification policy:** alerts are grouped by folder and rule name, sent after 30s, and repeated every 4h while still firing. A resolved notification is sent when the condition clears.

**Changing a rule:** edit `grafana/provisioning/alerting/rules.yml`, then `docker restart grafana`.

**Testing:** `docker stop node-exporter`, wait about 3 minutes for the push, then `docker start node-exporter` for the resolved notification.

**Manual test push:**
```bash
TOKEN=$(sed -E 's/.*"(.*)"/\1/' terraform.tfvars)
curl -H "Authorization: Bearer $TOKEN" -d "test" http://127.0.0.1:8090/homelab-alerts
unset TOKEN
```

## Config notes

- **Prometheus** re-reads `prometheus.yml` on a reload signal: `docker kill -s HUP prometheus`
- **Grafana** reads provisioning files only at startup. After editing anything in `grafana/provisioning/`, run `docker restart grafana`. A bad provisioning file stops Grafana from starting; check `docker logs grafana`.
- **Grafana** Prometheus data source has a fixed UID (`prometheus`) so alert rules survive a rebuild.
- **Grafana** takes a minute or two to start on first boot while it builds its database.
- **Grafana** admin password can be reset with `docker exec -it grafana grafana cli admin reset-admin-password '<new>'`.
- **Homepage** runs as root, so files it creates in `homepage-config/` are root-owned. Take them back with `sudo chown -R $USER:$USER homepage-config`.
- **Homepage** only accepts requests for hosts listed in `HOMEPAGE_ALLOWED_HOSTS` (set to `home.localhost`).
- **Caddy** mounts the whole `caddy/` folder rather than the single file, so edits are always picked up after a reload.
- **Debugging tip:** when a container lacks the tools you need, run a throwaway one on the same network, e.g. `docker run --rm --network homelab curlimages/curl -s http://loki:3100/ready`.

## Security

- Nothing is reachable from the LAN. All published ports bind to `127.0.0.1`, and UFW denies all incoming traffic except from the Tailscale interface.
- No SSH server is installed.
- ntfy is the only service exposed to the tailnet (via `tailscale serve`, HTTPS, tailnet-only). It has no login of its own; Tailscale is the access control.
- **cAdvisor and Alloy mount the Docker socket.** Mounting it read-only does not limit what the API allows, so both effectively have full control of Docker. This is the standard trade-off for container metrics and log collection; no other container has socket access.
- node-exporter has a read-only view of the host filesystem and shares the host process namespace.
- Prometheus, Loki, and Alloy have no authentication; they are reachable only through localhost or the Docker network.
- Uptime Kuma has 2FA enabled.
- Automatic security updates are enabled on the host.
- State is stored locally and excluded from git.

## Roadmap

- [x] Uptime Kuma
- [x] Homepage dashboard
- [x] Reusable `docker-service` module
- [x] IT-Tools
- [x] Caddy reverse proxy
- [x] Metrics: Prometheus, node-exporter, cAdvisor, Grafana
- [x] Logs: Loki and Grafana Alloy
- [x] Host hardening: UFW, unattended-upgrades
- [x] Remote access: Tailscale
- [x] Alerting: Grafana rules to ntfy push notifications, provisioned as code
- [ ] Grafana dashboards provisioned as code
- [x] Grafana and Homepage over Tailscale
- [x] ntfy user authentication (deny-all, write-only Grafana token)
- [ ] Remote state backend (MinIO, via a separate bootstrap stack)
- [ ] Proxmox VMs with the `bpg/proxmox` provider
