# homelab-tf

Terraform configuration for self-hosted services on my homelab, managed with the [kreuzwerker/docker](https://registry.terraform.io/providers/kreuzwerker/docker/latest) provider.

## Services

| Service | URL | Purpose |
|---------|-----|---------|
| [Homepage](https://gethomepage.dev) | http://home.localhost | Dashboard with system stats, weather, and service status |
| [Uptime Kuma](https://github.com/louislam/uptime-kuma) (v2) | http://kuma.localhost | Service monitoring |
| [IT-Tools](https://github.com/CorentinTh/it-tools) | http://tools.localhost | Browser-based sysadmin utilities |
| [Caddy](https://caddyserver.com) | — | Reverse proxy routing `*.localhost` to each app |

## Architecture

```
browser ──> 127.0.0.1:80 ──> caddy ──┬──> homepage:3000
                                     ├──> uptime-kuma:3001
                                     └──> it-tools:80
                        (homelab Docker network)
```

- **Caddy is the only container with a published port**, bound to `127.0.0.1:80`. The apps publish no ports and are reachable only through the proxy.
- All containers share the `homelab` Docker network and reach each other by container name.
- Browsers resolve `*.localhost` to the local machine, so no DNS setup is needed.
- Containers restart automatically after a reboot (`unless-stopped`).

## Layout

```
.
├── main.tf                  # Provider, network, volumes, service modules
├── variables.tf             # Image tag, network name
├── outputs.tf               # Service URLs
├── caddy/Caddyfile          # Reverse proxy routes (bind-mounted)
├── homepage-config/         # Homepage YAML config (bind-mounted)
└── modules/
    └── docker-service/      # Reusable module: image + container + network + mounts + optional port
```

## Requirements

- Terraform >= 1.5
- Docker, with the current user in the `docker` group
- Port 80 free on the host

## Usage

```bash
terraform init
terraform plan
terraform apply
```

To tear everything down (this also deletes the Uptime Kuma data volume):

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

**3. Apply and reload Caddy:**

```bash
terraform init
terraform apply
docker exec caddy caddy reload --config /etc/caddy/Caddyfile
```

**4. (Optional) Add a tile to `homepage-config/services.yaml`.** Use `http://example.localhost` for `href`, and `http://example:80` for `siteMonitor`.

### Module inputs

| Input | Required | Description |
|-------|----------|-------------|
| `name` | yes | Container name (also its hostname on the network) |
| `image` | yes | Full image reference, including tag |
| `internal_port` | yes | Port the app listens on inside the container |
| `network_name` | yes | Docker network to attach to |
| `external_port` | no | Host port bound to `127.0.0.1`. Omit to publish no port. |
| `env` | no | List of `KEY=value` strings |
| `volumes` | no | List of mounts: `volume_name` or `host_path`, plus `container_path` |

## Variables

| Name | Default | Description |
|------|---------|-------------|
| `uptime_kuma_tag` | `2` | Uptime Kuma image tag |
| `network_name` | `homelab` | Shared Docker network name |

## Config notes

- **Homepage** runs as root, so files it creates in `homepage-config/` are root-owned. Take them back with `sudo chown -R $USER:$USER homepage-config`. Homepage reloads config changes automatically.
- **Homepage** only accepts requests for hosts listed in `HOMEPAGE_ALLOWED_HOSTS` (set to `home.localhost`).
- **Caddy** mounts the whole `caddy/` folder rather than the single file, so edits are always picked up after a reload.

## Security

- Every service is bound to localhost; nothing is reachable from other devices on the network.
- The Docker socket is intentionally not mounted into any container.
- Uptime Kuma has 2FA enabled.
- State is stored locally and excluded from git.

## Roadmap

- [x] Uptime Kuma
- [x] Homepage dashboard
- [x] Reusable `docker-service` module
- [x] IT-Tools
- [x] Caddy reverse proxy (only published port)
- [ ] Remote state backend (MinIO, via a separate bootstrap stack)
- [ ] Proxmox VMs with the `bpg/proxmox` provider
