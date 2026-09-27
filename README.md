# homelab-tf

Terraform configuration for self-hosted services on my homelab, managed with the [kreuzwerker/docker](https://registry.terraform.io/providers/kreuzwerker/docker/latest) provider.

## What it deploys

- **Uptime Kuma** (v2): a self-hosted monitoring dashboard
- A dedicated Docker network (`homelab`) for future services
- A named volume (`uptime-kuma-data`) so data persists across container rebuilds

The web UI is bound to `127.0.0.1` only, so it isn't reachable from other devices on the network.

## Requirements

- Terraform >= 1.5
- Docker, with the current user in the `docker` group

## Usage

```bash
terraform init
terraform plan
terraform apply
```

Open http://localhost:3001 once the apply finishes.

To use a different port:

```bash
terraform apply -var="uptime_kuma_port=3002"
```

To tear everything down (this also deletes the data volume):

```bash
terraform destroy
```

## Variables

| Name | Default | Description |
|------|---------|-------------|
| `uptime_kuma_tag` | `2` | Uptime Kuma image tag |
| `uptime_kuma_port` | `3001` | Host port for the web UI |
| `network_name` | `homelab` | Shared Docker network name |

## Notes

- State is stored locally and excluded from git.
- Roadmap: add Homepage, refactor into modules, and move to Proxmox VMs with the `bpg/proxmox` provider.
