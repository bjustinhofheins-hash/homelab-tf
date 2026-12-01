# Handoff: jetsammusic.com and the LinkStack retirement (2026-11-29)

Context for future homelab work. No secrets in this note.

## TL;DR

- **jetsammusic.com** is a static Astro site hosted on **Cloudflare Workers (static assets)**, free tier. Repo: `~/jetsammusic-site` (GitHub `bjustinhofheins-hash/jetsammusic-site`, private).
- **LinkStack, `cloudflared` and the `jlab` Cloudflare Tunnel are gone.** `links.jetsammusic.com` now redirects to `https://jetsammusic.com/links/`, a static page in the site repo.
- **Nothing on JLab is internet-facing any more.** The only listeners are localhost and Tailscale (`tailscale0`).
- **The site doesn't depend on JLab.** The laptop can be off and the site, redirects and booking email keep working.

## What changed in homelab-tf

Commit `c014f77`, "Retire LinkStack and the Cloudflare Tunnel" (pushed):

- `main.tf` no longer has the `linkstack` and `cloudflared` modules, the `linkstack_data` volume or the `public` Docker network.
- `variables.tf` no longer has the three variables that belonged to LinkStack and the tunnel. The tunnel token line was also removed from `terraform.tfvars`, by hand.
- `terraform apply` destroyed 6 resources.
- The `jlab` tunnel was deleted in Cloudflare Zero Trust → Networks → Tunnels.
- README updated.

**Backup:** `~/linkstack-backup-2026-11-29.tgz` (chmod 600) holds the old LinkStack volume, **including LinkStack's `.env`**. Never open it or commit it. Delete it around mid-December 2026 once nothing seems missing.

## Where everything runs now

| Piece | Runs on |
|---|---|
| Site (`/` and `/links`) | Cloudflare Workers static assets (`wrangler.jsonc` in the repo) |
| Deploys | Cloudflare Workers Builds. Every push to `main` builds (`npm run build`) and deploys (`npx wrangler deploy`). Other branches get preview URLs. |
| `www.jetsammusic.com` | Proxied CNAME plus a redirect rule to the apex (301) |
| `links.jetsammusic.com` | Proxied `AAAA 100::` placeholder plus a redirect rule to `https://jetsammusic.com/links/` (301, every path) |
| `booking@jetsammusic.com` | Cloudflare Email Routing. Don't touch the MX/TXT records. |
| Code | GitHub, with a working copy on JLab |

The full DNS table is in the site repo README under "How the domain is set up". GoDaddy's leftover DNS records (apex parking `A` records, `www`, and `pay` → GoDaddy pay links) were deleted. GoDaddy is still the registrar.

## Security state (verified 2026-11-29)

- 7 of 7 security headers on `/` and `/links` (strict CSP, HSTS **without** includeSubDomains, X-Frame-Options DENY, nosniff, Referrer-Policy, Permissions-Policy, COOP). They're set in `public/_headers`.
- Always Use HTTPS is on. The Cloudflare certificate renews automatically.
- gitleaks found no leaks in either repo's full history. Both repos use the `.githooks/pre-commit` gitleaks hook (`core.hooksPath .githooks`).
- The site has no server code, database, forms or logins. It needs no secrets.
- **Remaining risk is the accounts:** use 2FA on GoDaddy (plus Domain/Transfer Lock), Cloudflare and GitHub.

## Homelab implications

- Don't assume a tunnel or any public service exists on JLab. If something ever needs exposing again, it needs a new tunnel and a new token, plus a deliberate decision.
- Caddy, Grafana, Prometheus, Loki, Alloy, ntfy, Uptime Kuma, Homepage, IT-Tools, Garage and the rest are still reachable on localhost and Tailscale only.
- If Uptime Kuma monitors `jetsammusic.com`, those checks only run while the laptop is on. The site doesn't go down when the laptop does, only the monitoring.

## Editing the site

- Content lives in lists at the top of `src/pages/index.astro` (bio, releases, shows) and `src/pages/links.astro` (link buttons). Styles are in `src/styles/global.css`.
- Preview locally with `npm run dev` (127.0.0.1:4321). Node 26 via nvm.
- Commit and push to `main`, and Cloudflare deploys within a minute or two.
- The strict CSP means no inline scripts or styles. Embeds (Bandcamp, YouTube) need their domain added to `frame-src`.
- Strip photo metadata before adding photos (`exiftool -all=`).

## Optional to-dos

- Turn off the `workers.dev` test address (Worker → Settings → Domains & Routes).
- Turn off Cloudflare's bot "JavaScript detections". Its inline script is blocked by the CSP, so it's harmless but noisy.
- Add a 404 page.
- Regenerate `public/og-image.png` with the `#0b0b0d` background.
- Delete the LinkStack backup (mid-December 2026).
