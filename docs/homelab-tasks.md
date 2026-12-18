# Homelab tasks

A living task list for the homelab: the k3s cluster on Proxmox, Flux, DNS, the
Cloudflare Tunnel and the blog. Add new work under **Open**. When something is
finished, move it to **Done** with the date and the commit or PR. Never record
secret values here.

Started from the November 2026 Copilot handoff (formerly
`docs/blog-and-cloudflare-work-log.md`; see git history for the original).

## Open

- **Alerts go nowhere.** Alertmanager only has the `null` receiver, so
  `FluxResourceNotReady` and every other alert are visible only in
  Prometheus/Alertmanager. Add a receiver (email, Discord, ntfy, …).
- **Terraform drift on the k3s agent VMs.** `terraform plan` in `tf/` wants
  in-place changes to `proxmox_vm_qemu.agent[0..1]` (`vm_state`,
  `startup_shutdown`, computed IP/SSH fields). Investigate before any full
  apply; until then apply with `-target`.
- **`~/.prox` uses the wrong Proxmox hostname.** `PM_API_URL` points at
  `technodrome.xhousebreakx.local`, but the certificate is for
  `technodrome.xhousebreakx.org`, so plans fail. Change it to the `.org` name.
- **Terraform plans need `TF_VAR_github_token`** (or `bootstrap_flux=false`);
  otherwise the `flux_bootstrap` precondition fails.
- **Istio is on 1.30.5**, the last release published to the retired Google
  registries. Plan an upgrade to 1.31.x (charts from `blob.istio.io`, images
  from `docker.io/istio`).
- **No Grafana dashboard for the blog.** nginx metrics (`nginx_up`, request
  counters) are scraped but there is no dashboard.
- **Stale annotation:** the `istio-ingressgateway` Service still carries
  `external-dns.alpha.kubernetes.io/hostname: grafana.xhousebreakx.org`. It is
  ignored (no opt-in annotation); remove it from `flux/clusters/k3s/istio`.
- **Local token files are world-readable.** `chmod 600` the Cloudflare and
  GitHub token files in `$HOME`, and delete the dead `~/.dotoken`.
- **Stale local branches** in the infra clone: `new-k3s`, `old-main-backup`.

## Projects

Larger pieces of work. Each is a stub until it's planned.

### Enabling PVCs in k8s

- **Goal:** persistent volumes that survive a pod moving to another node.
- **Today:** only k3s's built-in `local-path` StorageClass exists (the
  default, with reclaim policy Delete and no volume expansion). Volumes are
  tied to one node's disk. Prometheus, Alertmanager and Grafana use it.
- **To decide:** the backend (for example Longhorn, NFS from Proxmox, or
  Proxmox CSI), whether node disks need to grow from 20 GiB, backups, and
  whether to make it the default and migrate the monitoring volumes.
- Forgejo and OpenBao both need this, so it comes first.

### OpenBao hosting

- **Goal:** run OpenBao in the cluster for secrets.
- **To decide:** storage (integrated Raft on PVCs), how unseal keys are
  handled, how it's exposed (internal only via Istio, or through the tunnel),
  TLS through cert-manager, and whether it replaces or sits alongside
  SOPS/age (for example via External Secrets Operator).
- Depends on: enabling PVCs.

### Forgejo hosting

- **Goal:** self-host Git with Forgejo.
- **To decide:** the database (SQLite or PostgreSQL), storage for
  repositories and LFS, the hostname and exposure (tunnel or internal), SSH
  access, CI with Forgejo Actions runners, backups, and whether to mirror or
  move repos from GitHub. Moving `infra` would also mean re-pointing Flux.
- Depends on: enabling PVCs. It could use OpenBao for its secrets.

## Upcoming dates

- **2027-02-09:** `grafana-tls` renews (cert-manager, DNS-01 via Cloudflare).
  Check it goes Ready.
- **2027-11-06:** the GitHub PAT used by Flux (`flux-system` Secret), Flux
  image automation and local pushes expires. Rotating it means updating the
  `flux-system` Secret as well, or Flux stops syncing.
- **2027-11-07:** the Terraform Cloudflare token expires.

## Decisions and accepted risks

- **The blog depends on the homelab.** A home network, cluster or tunnel outage
  takes the blog down. Accepted; there is no rollback host.
- **Private IPs in public DNS.** `xhousebreakx.org` publishes 192.168.1.x
  addresses (DNS-only, not proxied). Accepted.
- **`tastefuldinosaurerotica.com` stays in DigitalOcean** for now. Nothing
  automates it, and there is no active DigitalOcean token.
- **Flux pushes to infra `main`.** `fluxcdbot` commits blog image tags, so pull
  before pushing. Pause with `flux suspend image update blag`.

## Done

- **2026-12-18:** Credentials. The DigitalOcean tokens were revoked; nothing
  uses one. The SOPS age private key is backed up off-machine.
- **2026-12-18:** Blog image deploys automated. CI adds a
  `main-<short sha>-<unix timestamp>` tag (roylarsen.xyz PR #40); Flux image
  controllers pick the newest and commit it (`f695ef2`, first deploy
  `d53bee7`).
- **2026-12-18:** `xhousebreakx.org` moved to Cloudflare. cert-manager DNS-01,
  external-dns and Terraform records all use Cloudflare; the DigitalOcean
  external-dns instance, Secrets, provider and zones were removed
  (`1aa5ef2`, `20bf519`).
- **2026-12-18:** external-dns for Cloudflare (`cc6763c`): upsert-only and
  opt-in via the `external-dns.roylarsen.xyz/enabled: "true"` annotation, so
  Terraform-managed records are untouched.
- **2026-12-18:** DigitalOcean App Platform decommissioned. The app was deleted
  and roylarsen.xyz PR #39 removed its Terraform, deploy workflow and the
  committed `blag/output/`.
- **2026-12-17:** Flux monitoring: kube-state-metrics Flux object metrics,
  controller scraping, "Flux Cluster Stats" and "Flux Control Plane" Grafana
  dashboards, and the `FluxResourceNotReady` alert (`7f75c1f`).
- **2026-12-17:** Istio moved off the retired Google-hosted chart repo and
  image registry, which had blocked every Flux Kustomization behind `istio`
  (`40e98c4`). The ingress gateway was restarted onto `docker.io/istio`.
- **2026-12-17:** nginx 1.31.7 → 1.31.11 by moving the base image to
  `nginx/nginx-unprivileged` (roylarsen.xyz PR #38).
- **2026-11:** Copilot handoff work: k3s cluster buildout, the tunnel and Plex
  routing, blog containerization and cutover to k3s (roylarsen.xyz PRs #36,
  #37), nginx metrics, About page updates.

## Reference

### Layout

- **Proxmox:** host `technodrome` (192.168.1.61). Template `ubuntu-latest`
  (VM 9000) from `scripts/create-ubuntu-template.sh`.
- **k3s:** Terraform in `tf/` clones three VMs: `k3s-node-1` (VM 200, server),
  `k3s-node-2`/`-3` (VMs 201–202, agents), 2 vCPU / 4 GiB / 20 GiB each,
  192.168.1.201–203. ServiceLB and Traefik are disabled.
- **Flux** syncs `flux/clusters/k3s` from infra `main`: MetalLB, Istio,
  cert-manager, kube-prometheus-stack, external-dns (Cloudflare),
  cloudflared, Flux monitoring, the blog, and image automation. Secrets are
  SOPS/age-encrypted (`*.sops.yaml`).
- **DNS:** `roylarsen.xyz` and `xhousebreakx.org` are Cloudflare zones.
  Terraform (`tf/cloudflare.tf`, `tf/dns.tf`) owns the tunnel, blog, node,
  `technodrome` and `plex` records; external-dns owns `grafana`.
- **Blog:** source and Dockerfile are in `roylarsen/roylarsen.xyz` (`blag/`).
  Pelican builds the site; `nginx/nginx-unprivileged` serves it on 8080 with
  `/healthz` and `stub_status` on 8081 (in-cluster only). Two replicas behind
  the `home` Cloudflare Tunnel serve `www`, `blog`, `blag` and the apex.

### Gotchas

- Terraform state in `tf/` is local, gitignored and contains the k3s join
  token. Keep it private and backed up.
- The Proxmox certificate only matches `technodrome.xhousebreakx.org`. With
  the `.local` name, Terraform CLI calls fail.
- Cloud-init can exit with status 2 on recoverable warnings; Terraform accepts
  that.
- After rotating the GitHub PAT, update the `flux-system` Secret too.
- The Plex tunnel origin must be `plex.xhousebreakx.local:32400`; the `.org`
  name is not reachable from the connector.
- Tokens need the workflow scope to push changes to GitHub Actions workflows.
- The roylarsen.xyz remote is SSH but there is no working key here; push over
  HTTPS with a token.
- There is no local Docker daemon or sudo, so images are built in GitHub
  Actions.
