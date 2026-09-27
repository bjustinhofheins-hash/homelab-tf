# homelab-tf

Terraform configuration for self-hosted services on my homelab, managed with the [kreuzwerker/docker](https://registry.terraform.io/providers/kreuzwerker/docker/latest) provider.

## Services

| Service | URL | Purpose |
|---------|-----|---------|
| [Homepage](https://gethomepage.dev) | http://localhost:3000 | Dashboard with system stats, weather, and service status |
| [Uptime Kuma](https://github.com/louislam/uptime-kuma) (v2) | http://localhost:3001 | Service monitoring |

All services:
- Share a Docker network (`homelab`) so they can reach each other by container name
- Are bound to `127.0.0.1` only, so they aren't reachable from other devices on the network
- Restart automatically after a reboot (`unless-stopped`)

## Layout

```
.
├── main.tf                  # Provider, network, volumes, service modules
├── variables.tf             # Ports, tags, network name
├── outputs.tf               # Service URLs
├── homepage-config/         # Homepage YAML config (bind-mounted)
└── modules/
    └── docker-service/      # Reusable module: image + container + port + network + mounts
```

## Requirements

- Terraform >= 1.5
- Docker, with the current user in the `docker` group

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

Add a module block to `main.tf`:

```hcl
module "example" {
  source = "./modules/docker-service"

  name          = "example"
  image         = "nginx:latest"
  internal_port = 80
  external_port = 8080
  network_name  = docker_network.homelab.name

  env     = ["KEY=value"]                                        # optional
  volumes = [{ volume_name = "example-data", container_path = "/data" }]  # optional
}
```

Then run `terraform init` (to register the new module instance), `terraform plan`, and `terraform apply`.

### Module inputs

| Input | Required | Description |
|-------|----------|-------------|
| `name` | yes | Container name |
| `image` | yes | Full image reference, including tag |
| `internal_port` | yes | Port the app listens on inside the container |
| `external_port` | yes | Host port (bound to 127.0.0.1) |
| `network_name` | yes | Docker network to attach to |
| `env` | no | List of `KEY=value` strings |
| `volumes` | no | List of mounts: `volume_name` or `host_path`, plus `container_path` |

## Variables

| Name | Default | Description |
|------|---------|-------------|
| `uptime_kuma_tag` | `2` | Uptime Kuma image tag |
| `uptime_kuma_port` | `3001` | Uptime Kuma host port |
| `homepage_port` | `3000` | Homepage host port |
| `network_name` | `homelab` | Shared Docker network name |

## Homepage config

Homepage runs as root, so files it creates in `homepage-config/` are root-owned. To edit them:

```bash
sudo chown -R $USER:$USER homepage-config
```

Homepage reloads config changes automatically, so there's no need to re-apply after editing the YAML.

## Notes

- State is stored locally and excluded from git.
- The Docker socket is intentionally not mounted into Homepage.
- Uptime Kuma has 2FA enabled.

## Roadmap

- [x] Uptime Kuma
- [x] Homepage dashboard
- [x] Reusable `docker-service` module
- [ ] Additional services
- [ ] Remote state backend
- [ ] Proxmox VMs with the `bpg/proxmox` provider
