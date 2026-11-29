# homelab-tf

Terraform configuration for my homelab:

- **Self-hosted services** on the Ubuntu laptop, managed with the [kreuzwerker/docker](https://registry.terraform.io/providers/kreuzwerker/docker/latest) provider (root stack).
- **Proxmox VMs** on the desktop, managed with the [bpg/proxmox](https://registry.terraform.io/providers/bpg/proxmox/latest) provider ([`proxmox/`](proxmox/) stack). See [Proxmox VMs](#proxmox-vms-proxmox-stack).

Terraform state for both is stored remotely in a self-hosted S3-compatible bucket ([Garage](https://garagehq.deuxfleurs.fr)) with state locking.

## Services

| Service | Laptop URL | Tailnet URL (phone, anywhere) | Purpose |
|---------|-----------|-------------------------------|---------|
| [Homepage](https://gethomepage.dev) | http://home.localhost | https://jlab.tail04c949.ts.net:10000 | Launcher dashboard with service status |
| [Grafana](https://grafana.com/oss/grafana/) | http://grafana.localhost | https://jlab.tail04c949.ts.net:8443 | Dashboards, log search, and alerting |
| [Uptime Kuma](https://github.com/louislam/uptime-kuma) (v2) | http://kuma.localhost | https://jlab.tail04c949.ts.net:8444 | Service uptime monitoring |
| [IT-Tools](https://github.com/CorentinTh/it-tools) | http://tools.localhost | https://jlab.tail04c949.ts.net:8445 | Browser-based sysadmin utilities |
| [ntfy](https://ntfy.sh) | http://ntfy.localhost | https://jlab.tail04c949.ts.net | Authenticated push notifications for alerts |
| [Prometheus](https://prometheus.io) | http://prometheus.localhost | — | Metrics collection and storage (15-day retention) |
| [Grafana Alloy](https://grafana.com/oss/alloy/) | http://alloy.localhost | — | Collects container logs and ships them to Loki |
| [Loki](https://grafana.com/oss/loki/) | — (internal) | — | Log storage (7-day retention) |
| [node-exporter](https://github.com/prometheus/node_exporter) | — (internal) | — | Host metrics: CPU, memory, disk, load |
| [cAdvisor](https://github.com/google/cadvisor) | — (internal) | — | Per-container CPU, memory, and network metrics |
| [Caddy](https://caddyserver.com) | — | — | Reverse proxy routing `*.localhost` to each app |
| [Garage](https://garagehq.deuxfleurs.fr) | — | — | S3-compatible storage for Terraform state (separate `bootstrap/` stack) |
| [LinkStack](https://linkstack.org) | http://127.0.0.1:8190 | — (public: https://links.jetsammusic.com) | Link-in-bio page, the only internet-facing service |
| [cloudflared](https://github.com/cloudflare/cloudflared) | — (internal) | — | Cloudflare Tunnel connector for LinkStack |

Tailnet URLs work from any device on my Tailscale network, including the laptop itself, so Homepage tiles use them.

## Architecture

```
Laptop browser ──> 127.0.0.1:80 ──> caddy ──> *.localhost routes ──> containers

Tailnet devices ──> https://jlab.tail04c949.ts.net[:port] ──> tailscale serve ──┬──> 127.0.0.1:8090 ──> ntfy
                                                                                 ├──> 127.0.0.1:8091 ──> grafana
                                                                                 ├──> 127.0.0.1:8092 ──> homepage
                                                                                 ├──> 127.0.0.1:8093 ──> uptime-kuma
                                                                                 └──> 127.0.0.1:8094 ──> it-tools

Metrics:  node-exporter:9100 ─┐
          cadvisor:8080 ──────┴──> prometheus ──> grafana

Logs:     all containers ──> alloy ──> loki:3100 ──> grafana

Alerts:   grafana rules ──(token)──> ntfy:80 ──> Apple push ──> iPhone ──(login, over Tailscale)──> ntfy

State:    terraform (homelab-tf) ──> 127.0.0.1:3900 ──> garage ──> bucket terraform-state

Public:   visitor ──HTTPS──> Cloudflare ──tunnel──> cloudflared ──> linkstack:80   (public network)
```

- Every published port binds to `127.0.0.1`. No container listens on the LAN.

  | Port | Container | Used by |
  |------|-----------|---------|
  | 80 | caddy | Laptop browser (`*.localhost`) |
  | 8090–8094 | ntfy, grafana, homepage, uptime-kuma, it-tools | `tailscale serve` |
  | 3900 | garage | Terraform S3 backend |
  | 8190 | linkstack | Local admin access |

- All `homelab-tf` containers share the `homelab` Docker network and reach each other by name, except LinkStack and cloudflared, which are isolated on the `public` network; see [Public access](#public-access-cloudflare-tunnel). Garage uses its own `bootstrap` network on purpose; see [Remote state](#remote-state).
- Containers restart automatically after a reboot (`unless-stopped`).

## Layout

```
.
├── main.tf                    # Provider, network, volumes, service modules
├── backend.tf                 # S3 backend (Garage) — no secrets
├── variables.tf               # Variables, incl. sensitive ntfy token
├── outputs.tf                 # Service URLs
├── caddy/Caddyfile            # Reverse proxy routes
├── homepage-config/           # Homepage YAML config (tiles use tailnet URLs)
├── prometheus/prometheus.yml  # Scrape targets
├── grafana/provisioning/
│   ├── datasources/           # Prometheus (fixed UID) and Loki
│   ├── alerting/              # ntfy contact point, notification policy, alert rules
│   └── dashboards/            # Dashboard provider + JSON (Node Exporter Full)
├── loki/loki-config.yaml      # Single-node Loki, filesystem storage, retention
├── alloy/config.alloy         # Log pipeline: discover containers -> label -> ship to Loki
├── ntfy/server.yml            # ntfy config: base URL, iOS upstream, cache, auth
├── bootstrap/                 # Separate stack: Garage (holds this stack's state)
│   ├── main.tf
│   └── garage.toml
├── proxmox/                   # Separate stack: Proxmox VMs (bpg/proxmox), own state key
│   ├── versions.tf / backend.tf / providers.tf / variables.tf
│   ├── vms.tf                 # AD lab: AD-DC01 (110), WIN11-CL01 (120)
│   ├── imports.tf             # import blocks used to adopt the hand-built VMs
│   └── terraform.tfvars.example
└── modules/
    └── docker-service/        # Reusable module, used by both stacks
```

**Not in git (gitignored, local only):**

| File | Contains |
|------|----------|
| `terraform.tfvars` | `ntfy_grafana_token` |
| `backend.hcl` | Garage access key for the S3 backend |
| `bootstrap/terraform.tfvars` | Garage RPC secret |
| `bootstrap/terraform.tfstate` | Bootstrap stack state (local by design) |
| `proxmox/terraform.tfvars` | Proxmox API token (`terraform@pve!homelab-tf=<secret>`) |

## Requirements

- Terraform >= 1.10 (S3 backend `use_lockfile`)
- Docker 25 or newer, with the current user in the `docker` group
- Ports 80, 3900, and 8090–8094 free on the host
- Tailscale (see [Host setup](#host-setup-not-managed-by-terraform))

## Usage

Day to day:

```bash
terraform plan
terraform apply
```

Run `terraform init` again whenever a new `module` block is added. Because the backend needs credentials, any `init` uses:

```bash
terraform init -backend-config=backend.hcl
```

To tear everything down (this also deletes the Uptime Kuma, Prometheus, Grafana, Loki, and ntfy data volumes):

```bash
terraform destroy
```

## Remote state

`homelab-tf` stores its state in Garage, an S3-compatible object store, instead of a local `terraform.tfstate`.

| Setting | Value |
|---------|-------|
| Bucket | `terraform-state` |
| Key | `homelab-tf/terraform.tfstate` (root stack), `proxmox/terraform.tfstate` (`proxmox/` stack) |
| Endpoint | `http://127.0.0.1:3900` |
| Locking | `use_lockfile = true` (lock object in the bucket) |
| Credentials | Garage key `homelab-tf`, in `backend.hcl` |

**Why a separate `bootstrap/` stack?** The thing that stores state can't store its own state. If Garage were managed by `homelab-tf`, breaking or destroying that stack would take away the storage holding its state. So Garage lives in `bootstrap/` with plain local state, its own Docker network, and no dependencies on `homelab-tf`.

**Bootstrap stack:**
```bash
cd bootstrap
terraform init
terraform apply
docker exec garage /garage status
```

**Recreating the bucket and key** (e.g. on a new machine):
```bash
docker exec garage /garage bucket create terraform-state
docker exec garage /garage key create homelab-tf
docker exec garage /garage bucket allow --read --write --owner terraform-state --key homelab-tf
```
Then put the Key ID and secret in `backend.hcl`:
```hcl
access_key = "GK..."
secret_key = "..."
```

**Show the key again:** `docker exec garage /garage key info homelab-tf --show-secret`

**Backups:** Garage has no bucket versioning, so there is no state history. Take a dated copy before big changes:
```bash
mkdir -p ~/tfstate-backups
terraform state pull > ~/tfstate-backups/homelab-tf-$(date +%F).tfstate
cp bootstrap/terraform.tfstate ~/tfstate-backups/bootstrap-$(date +%F).tfstate
chmod 600 ~/tfstate-backups/*
```

**Lock demo:** run `terraform apply` in one terminal and leave it at the prompt; `terraform plan` in a second terminal fails with "Error acquiring the state lock".

**Limitation:** Garage runs on the same disk as everything else, so this protects against config mistakes and concurrent runs but not disk failure. Moving Garage to a separate machine is on the roadmap.

## Proxmox VMs (`proxmox/` stack)

The AD lab VMs on the Proxmox desktop (`pve`, `10.61.1.50`, Proxmox VE 9.2) are managed from [`proxmox/`](proxmox/).
What runs *inside* them (domain promotion, OUs, users, GPOs) is managed by
[ad-powershell-toolkit](https://github.com/bjustinhofheins-hash/ad-powershell-toolkit): Terraform owns the hardware,
the toolkit owns the configuration.

| VM | ID | Disk | Details |
|----|----|------|---------|
| `AD-DC01` | 110 | 40 GB, `local-lvm` (SSD) | Windows Server 2022, 2 vCPU / 4 GB, no ballooning, `prevent_destroy` |
| `WIN11-CL01` | 120 | 64 GB, `vmdata` (1 TB HDD, LVM-thin) | Windows 11 Enterprise, 2 vCPU / 4 GB, vTPM 2.0 |

Both are UEFI (OVMF, Secure Boot keys), q35, VirtIO SCSI and NIC, on the isolated `vmbr1` bridge (no physical port).

**Separate stack, separate state.** `proxmox/` is its own root module with its own state key in the same Garage bucket,
so a mistake in one stack can't touch the other's state. It reuses the root stack's Garage credentials:

```bash
cd proxmox
terraform init -backend-config=../backend.hcl
terraform plan
```

**Imported, not rebuilt.** The VMs were first built by hand with `qm create`, then adopted with `import` blocks
([`imports.tf`](proxmox/imports.tf)). The config was generated with `terraform plan -generate-config-out`, cleaned up by hand,
and adjusted until `terraform plan` reported **no changes**, proving the code describes the real VMs exactly.

**Least-privilege API token.** Terraform authenticates as `terraform@pve` (a Proxmox-only user with no login) through the API token
`terraform@pve!homelab-tf`, not as root. Its role, `TerraformProv`, holds only VM, datastore, and network-use privileges: no user,
realm, permission, or system-modify rights. The token is in `proxmox/terraform.tfvars` (gitignored, `chmod 600`).

```bash
# Recreate on a fresh Proxmox host (privilege list checked against Proxmox VE 9: VM.Monitor no longer exists)
pveum role add TerraformProv -privs "Datastore.Allocate,Datastore.AllocateSpace,Datastore.AllocateTemplate,Datastore.Audit,Pool.Audit,SDN.Use,Sys.Audit,VM.Allocate,VM.Audit,VM.Backup,VM.Clone,VM.Config.CDROM,VM.Config.CPU,VM.Config.Cloudinit,VM.Config.Disk,VM.Config.HWType,VM.Config.Memory,VM.Config.Network,VM.Config.Options,VM.Console,VM.GuestAgent.Audit,VM.Migrate,VM.PowerMgmt,VM.Snapshot,VM.Snapshot.Rollback"
pveum user add terraform@pve --comment "Terraform (homelab-tf proxmox stack)"
pveum aclmod / -user terraform@pve -role TerraformProv
pveum user token add terraform@pve homelab-tf --privsep 0 --comment "homelab-tf"
```

Revoke if it leaks: `pveum user token remove terraform@pve homelab-tf`

**Safety settings in [`vms.tf`](proxmox/vms.tf):**

- `reboot_after_update = false`: hardware changes apply at the next reboot I choose, never in the middle of an apply.
- `ignore_changes = [started]`: power state isn't Terraform's job; it won't start or stop VMs.
- `prevent_destroy` on the DC: Terraform refuses any plan that would delete it.
- CD-ROM drives are not managed. The import doesn't capture them, and adding a `cdrom` block would change the drives on running VMs
  (the provider also supports only one). The ISOs stay attached as built; detach with `qm set <vmid> --ide2 none --ide0 none`.

**Provider install workaround.** On this laptop, `terraform init` repeatedly timed out downloading the provider from GitHub's release
storage, although `curl -4` fetched the same file in 0.2 s. The provider was downloaded and checksum-verified by hand into Terraform's
implied local mirror, which `init` checks before the network:

```bash
V=0.111.1; Z=terraform-provider-proxmox_${V}_linux_amd64.zip
B=https://github.com/bpg/terraform-provider-proxmox/releases/download/v$V
D=~/.terraform.d/plugins/registry.terraform.io/bpg/proxmox
mkdir -p "$D" && cd "$D" && curl -4 -fsSLO "$B/$Z" \
  && curl -4 -fsSL "$B/terraform-provider-proxmox_${V}_SHA256SUMS" | grep " $Z\$" | sha256sum -c -
```

Repeat this for each provider upgrade (bump `V` and the `version` constraint in `versions.tf`).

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
sudo tailscale serve --bg http://127.0.0.1:8090                # ntfy
sudo tailscale serve --bg --https=8443 http://127.0.0.1:8091   # Grafana
sudo tailscale serve --bg --https=10000 http://127.0.0.1:8092  # Homepage
sudo tailscale serve --bg --https=8444 http://127.0.0.1:8093   # Uptime Kuma
sudo tailscale serve --bg --https=8445 http://127.0.0.1:8094   # IT-Tools
tailscale serve status
```

In the Tailscale admin console: MagicDNS on, HTTPS certificates enabled, key expiry disabled for `jlab`.

To stop serving something: `sudo tailscale serve --https=<port> off`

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
terraform init -backend-config=backend.hcl
terraform apply
docker exec caddy caddy reload --config /etc/caddy/Caddyfile
```

**4. (Optional) Put it on the tailnet:** add `external_port = <free 809x port>` to the module, apply, then `sudo tailscale serve --bg --https=<tailnet port> http://127.0.0.1:<809x port>`.

**5. (Optional) Add a tile to `homepage-config/services.yaml`.** Use the tailnet URL for `href` and the container name for `siteMonitor` (e.g. `http://example:80`).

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
| `ntfy_grafana_token` | — (sensitive, set in `terraform.tfvars`) | ntfy token Grafana uses to publish alerts |
| `linkstack_tag` | `latest` | LinkStack image tag |
| `cloudflared_tag` | `latest` | cloudflared image tag |
| `cloudflared_tunnel_token` | — (sensitive, set in `terraform.tfvars`) | Token for the `jlab` Cloudflare Tunnel |

## Monitoring and logs

**Grafana dashboards** are provisioned from `grafana/provisioning/dashboards/json/` into the **Homelab** folder and are read-only in the UI.
- *Node Exporter Full*: host CPU, memory, disk, load

To change a dashboard: edit it in a scratch copy in the UI, export as JSON (with "export for sharing externally" **off**), replace the file, and `docker restart grafana`.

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
| CPU pegged | CPU usage above 90% on any host (`avg by (instance)`) | 10m |

Rules evaluate per host: Prometheus scrapes JLab (`node-exporter:9100`) and pve (`10.61.1.50:9100`, label `host: pve`, Debian's `prometheus-node-exporter` package), so every rule covers both.

**Delivery:** Grafana sends a webhook to `http://ntfy:80/homelab-alerts?template=grafana`, authenticated with a bearer token. ntfy's built-in `grafana` template formats it, and the ntfy iPhone app (subscribed to `homelab-alerts` on `https://jlab.tail04c949.ts.net`, logged in as `justin`) receives it as a push notification. For iOS, ntfy relays only a wake-up signal through ntfy.sh to Apple; the alert content is fetched from this server over Tailscale.

**Notification policy:** alerts are grouped by folder and rule name, sent after 30s, and repeated every 4h while still firing. A resolved notification is sent when the condition clears.

**ntfy access control** (`auth-default-access: deny-all`):

| User | Role | Used by |
|------|------|---------|
| `justin` | admin | iPhone app |
| `grafana` | write-only on `homelab-alerts`, via token | Grafana contact point |

The token reaches Grafana as `terraform.tfvars` → Terraform variable → `NTFY_TOKEN` container env → `$NTFY_TOKEN` in the provisioning file. It is never in git, but it is in Terraform state.

Manage users and tokens:
```bash
docker exec -it ntfy ntfy user add <name>
docker exec ntfy ntfy access <user> <topic> <read-write|read-only|write-only>
docker exec ntfy ntfy token add <user>
docker exec ntfy ntfy token list <user>
```

**Changing a rule:** edit `grafana/provisioning/alerting/rules.yml`, then `docker restart grafana`.

**Testing:** `docker stop node-exporter`, wait about 3 minutes for the push, then `docker start node-exporter` for the resolved notification.

**Manual test push:**
```bash
TOKEN=$(sed -E 's/.*"(.*)"/\1/' terraform.tfvars)
curl -H "Authorization: Bearer $TOKEN" -d "test" http://127.0.0.1:8090/homelab-alerts
unset TOKEN
```

**iOS gotcha:** after adding a user in the ntfy app, delete and re-add the subscription so it uses the login.

## Public access (Cloudflare Tunnel)

`links.jetsammusic.com` is served from this machine without opening any inbound ports:

    visitor --HTTPS--> Cloudflare --tunnel--> cloudflared --HTTP--> linkstack:80
                                              (public network, same host)

- **Tunnel:** `jlab`, managed in the Cloudflare Zero Trust dashboard. The connector runs as the `cloudflared` container using `cloudflared_tunnel_token` from `terraform.tfvars`.
- **Route:** the tunnel's published application route maps `links.jetsammusic.com` to `http://linkstack:80`. Cloudflare created the DNS record for it.
- **LinkStack** also publishes `127.0.0.1:8190` for local admin access. Its data (SQLite database, uploads, `.env`) lives in the `linkstack-data` volume.
- **cloudflared metrics** are on port 2000 inside the `public` network (not published).
- **DNS and email** for jetsammusic.com are managed in Cloudflare, outside this repo.

## Config notes

- **Prometheus** re-reads `prometheus.yml` on a reload signal: `docker kill -s HUP prometheus`
- **Grafana** reads provisioning files only at startup. After editing anything in `grafana/provisioning/`, run `docker restart grafana`. A bad provisioning file stops Grafana from starting; check `docker logs grafana`.
- **Grafana** Prometheus data source has a fixed UID (`prometheus`) so alert rules survive a rebuild.
- **Grafana** `GF_SERVER_ROOT_URL` is the tailnet URL, so links in alerts open on the phone.
- **Grafana** takes up to a minute to start; Caddy returns 502 until it's ready.
- **Grafana** admin password can be reset with `docker exec -it grafana grafana cli admin reset-admin-password '<new>'`.
- **Homepage** runs as root, so files it creates in `homepage-config/` are root-owned. Take them back with `sudo chown -R $USER:$USER homepage-config`.
- **Homepage** only accepts hosts listed in `HOMEPAGE_ALLOWED_HOSTS` (`home.localhost` and the tailnet host with port).
- **Caddy** mounts the whole `caddy/` folder rather than the single file, so edits are always picked up after a reload.
- **Debugging tip:** when a container lacks the tools you need, run a throwaway one on the same network, e.g. `docker run --rm --network homelab curlimages/curl -s http://loki:3100/ready`.

- **LinkStack** has two settings in `/htdocs/.env` (inside the `linkstack-data` volume) that aren't managed by Terraform. Re-apply them after a fresh install:
  - `FORCE_HTTPS=true`: required behind the tunnel; without it, LinkStack builds `http://` URLs that the browser blocks, and parts of the dashboard never load.
  - `HOME_URL="jetsam"`: makes the root URL show the link page instead of a login screen.
  - Edit with `docker exec linkstack sed -i ...`, then `docker restart linkstack`.

## Security

- All published ports bind to `127.0.0.1`. UFW denies incoming traffic except from the Tailscale interface and port 53317 (LocalSend, LAN file transfers; set up outside Terraform). The router has no port forwards.
- No SSH server is installed.
- Grafana, Homepage, Uptime Kuma, IT-Tools, and ntfy are exposed to the tailnet only, over HTTPS via `tailscale serve`.
- **LinkStack is the only internet-facing service**, at `https://links.jetsammusic.com` through a Cloudflare Tunnel. The tunnel is outbound-only, so no inbound ports are opened.
- LinkStack and cloudflared run on a separate `public` Docker network with no route to the `homelab` network, so a compromised LinkStack can't reach Prometheus, Loki, Garage or the other internal services.
- LinkStack registration and email verification are off; the admin account is the only user. HTTP is redirected to HTTPS by a Cloudflare redirect rule.
- ntfy denies access by default; the phone uses an admin login and Grafana a write-only token.
- Secrets (ntfy token, Cloudflare tunnel token, Garage key, Garage RPC secret) are kept in gitignored files with `chmod 600` and passed in as sensitive variables or env vars.
- Terraform state (which contains the ntfy and tunnel tokens) lives in Garage, not in the project folder.
- **cAdvisor and Alloy mount the Docker socket.** Mounting it read-only does not limit what the API allows, so both effectively have full control of Docker. This is the standard trade-off for container metrics and log collection; no other container has socket access.
- node-exporter has a read-only view of the host filesystem and shares the host process namespace.
- Prometheus, Loki, Alloy, and Garage have no authentication beyond localhost/Docker-network isolation (Garage S3 requires its access key).
- Uptime Kuma has 2FA enabled.
- Automatic security updates are enabled on the host.

**Uptime Kuma** adds two checks outside Prometheus: a DNS monitor (`wikipedia.org` via the Pi-hole at `10.61.1.53`) and a ping monitor for pve (`10.61.1.50`). It sends to the same `homelab-alerts` topic as its own write-only ntfy user, `uptimekuma`, with an access token. These monitors are configured in the Uptime Kuma UI, not in code.

### Commit safety (secrets)

Secrets never go in this repo. Two layers enforce that:

- **`.gitignore`** blocks secret files: Terraform state (`*.tfstate*`), `*.tfvars`, `backend.hcl`, `.terraform/`, plus `.env*` (except `.env.example`), `*.pem`, `*.key`, `secrets/` and `kubeconfig`.
- **A [gitleaks](https://github.com/gitleaks/gitleaks) pre-commit hook** (`.githooks/pre-commit`) scans the staged changes on every commit and blocks the commit if anything looks like a secret: an API token, a private key, a password in a script. Its output is redacted, so the value is never printed.

Secret values live in the gitignored `terraform.tfvars` files or environment variables (`TF_VAR_...`), and every secret variable is marked `sensitive = true` with no default. Commit only `*.tfvars.example` files with placeholder values.

#### Setup on a new clone

Git doesn't run hooks from a fresh clone automatically. Turn it on once per clone:

```bash
git config core.hooksPath .githooks
```

The hook needs `gitleaks` on your `PATH` (or in `~/.local/bin`). If gitleaks is missing, the hook refuses to commit instead of letting the commit through unchecked.

#### When the hook blocks a commit

- **A real secret:** take it out of the file, move it where it belongs (see above), re-stage and commit again. If it was ever committed or pushed before, rotate it: assume it's exposed.
- **A false positive:** add a `gitleaks:allow` comment on that line, or skip the check once with `git commit --no-verify`.

To scan the full history at any time:

```bash
gitleaks git . --redact
```

## Pi-hole (CT 101 on pve)

Network-wide ad blocking and encrypted DNS. It runs in an LXC on pve instead of this Docker stack, because DNS has to stay up when JLab sleeps.

```
LAN clients ──> router 10.61.1.1 ──> Pi-hole 10.61.1.53 ──> Unbound 127.0.0.1:5335 ──> Quad9 :853 (DNS-over-TLS)
```

- The Netgear R6220's stock firmware always hands out its own IP as DNS, so the router's *Internet* DNS setting points at the Pi-hole. The Pi-hole sees every query as coming from `10.61.1.1`, which is why its per-client rate limit is off.
- Admin UI: http://10.61.1.53/admin
- If pve is down, DNS is down for the whole house. Fallback: set the router's DNS back to the ISP's `69.27.0.131`.

**Rebuild** (on pve, then inside the container):

```bash
pct create 101 local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst --hostname pihole \
  --cores 1 --memory 512 --swap 512 --rootfs local-lvm:4 \
  --net0 name=eth0,bridge=vmbr0,ip=10.61.1.53/24,gw=10.61.1.1 --nameserver 1.1.1.1 \
  --unprivileged 1 --features nesting=1 --onboot 1 --startup order=1
pct start 101 && pct enter 101
# Inside CT 101, put the two files from pihole/ in place first:
#   pihole/unbound-pihole-dot.conf -> /etc/unbound/unbound.conf.d/pihole-dot.conf
#   pihole/pihole.toml             -> /etc/pihole/pihole.toml
apt update && apt full-upgrade -y && apt install -y curl unbound
curl -sSL https://install.pi-hole.net | bash /dev/stdin --unattended
/usr/local/bin/pihole setpassword
```

The installer runs unattended because its menus don't respond to keys through the Proxmox web shell and `pct enter`.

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
- [x] Grafana dashboards provisioned as code
- [x] Grafana, Homepage, Uptime Kuma, IT-Tools over Tailscale; Homepage as launcher
- [x] ntfy user authentication (deny-all, write-only Grafana token)
- [x] Remote state: Garage S3 backend with locking, via bootstrap stack
- [x] Public link page: LinkStack at links.jetsammusic.com via Cloudflare Tunnel, isolated network
- [ ] Cloudflare Access (email one-time code) in front of LinkStack's admin and login pages
- [ ] Pin `linkstack_tag` and `cloudflared_tag` to specific versions
- [ ] Main site for jetsammusic.com on Cloudflare Pages, managed with the Cloudflare Terraform provider
- [ ] Move Garage (state) to a separate always-on machine
- [x] Proxmox on the desktop ENVY (Proxmox VE 9.2; the 1 TB HDD added as LVM-thin VM storage)
- [x] Proxmox VMs with the `bpg/proxmox` provider: AD lab VMs imported, least-privilege API token, `plan` shows no changes
- [x] Pi-hole + Unbound (DNS-over-TLS) in CT 101 on pve; rebuild files in `pihole/`
- [x] pve host metrics and alerts: node-exporter, per-host CPU rule, Uptime Kuma DNS and ping checks
- [ ] Create new Proxmox VMs from Terraform (Windows template + clone) instead of importing
- [ ] k3s cluster
