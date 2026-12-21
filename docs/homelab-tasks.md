# Homelab tasks

A living task list for the homelab: the k3s cluster on Proxmox, Flux, DNS, the
Cloudflare Tunnel and the blog. Add new work under **Open**. When something is
finished, move it to **Done** with the date and the commit or PR. Never record
secret values here.

Started from the November 2026 Copilot handoff (formerly
`docs/blog-and-cloudflare-work-log.md`; see git history for the original).

## Open

- **Terraform plans need `TF_VAR_github_token`** (or `bootstrap_flux=false`);
  otherwise the `flux_bootstrap` precondition fails.
- **Istio is on 1.30.5**, the last release published to the retired Google
  registries. Plan an upgrade to 1.31.x (charts from `blob.istio.io`, images
  from `docker.io/istio`).
- **No Grafana dashboard for the blog.** nginx metrics (`nginx_up`, request
  counters) are scraped but there is no dashboard.
- **synology-csi skips TLS verification.** krang's DSM uses its default
  self-signed certificate (CN `synology`, CA not served), so
  `flux/clusters/k3s/synology-csi/client-info.sops.yaml` sets
  `insecureSkipVerify: true`. Export the Synology CA from DSM and use
  `tlsCACert` + `tlsServerName: synology`, or give DSM a real certificate.

## Projects

Larger pieces of work. Each is a stub until it's planned.

### Enabling PVCs in k8s

- **Goal:** persistent volumes that survive a pod moving to another node.
- **Today:** only k3s's built-in `local-path` StorageClass exists (the
  default, with reclaim policy Delete and no volume expansion). Volumes are
  tied to one node's disk. Prometheus, Alertmanager and Grafana use it.
- **Available hardware:** a Synology DiskStation and the single-node Proxmox
  host.
- **To decide:** the backend (Synology over NFS with csi-driver-nfs, Synology
  over iSCSI with synology-csi, or Proxmox CSI), whether node disks need to grow from 20 GiB, backups, and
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

### Remote Terraform state

- **Goal:** move `tf/` state off this machine into storage with backups.
- **Today:** state is only local (`tf/terraform.tfstate`), with no backup.
  It holds secrets, so it needs encryption and access control wherever it goes.
- **To decide:** the backend (for example an S3-compatible store like MinIO or
  Garage, or PostgreSQL), and where it runs. This Terraform creates the
  cluster, so state stored only in the cluster won't be there to rebuild it.
- Depends on: the storage chosen for enabling PVCs (not the PVCs themselves).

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
- **Alerts go nowhere.** Alertmanager only has the `null` receiver, so alerts
  (including `FluxResourceNotReady`) are visible only in Prometheus,
  Alertmanager and Grafana. Accepted for now.

## Done

- **2026-12-20:** csi-driver-nfs deployed (`flux/clusters/k3s/csi-driver-nfs`,
  chart 4.13.6). StorageClass `synology-nfs` creates a subdirectory per volume
  under krang `/volume1/k8s` (NFS v4.0; krang refuses 4.1). Deleted volumes are
  archived on krang as `archived-<pv>`, not removed. Tested ReadWriteMany
  across two nodes.
- **2026-12-20:** synology-csi deployed (`flux/clusters/k3s/synology-csi`,
  chart 0.11.3, driver v1.3.1). StorageClasses `synology-csi-iscsi-retain` and
  `synology-csi-iscsi-delete` create iSCSI LUNs on krang `/volume1`. Tested
  with a 1 GiB PVC: bound, mounted, written, deleted cleanly. `local-path` is
  still the default class.
- **2026-12-20:** Node memory raised to 5 GiB (5120 MiB). New `tf/storage.tf`
  installs `open-iscsi` and `nfs-common` and enables `iscsid` on every node,
  ready for synology-csi or csi-driver-nfs. `vm_state` and `startup_shutdown`
  are pinned in `tf/main.tf`, which clears the VM drift.
- **2026-12-18:** Removed the stale `external-dns.alpha.kubernetes.io/hostname`
  annotation from the `istio-ingressgateway` Service values.
- **2026-12-18:** Stale branches deleted: `new-k3s` (local and GitHub) and
  local `old-main-backup`. Only `main` remains.
- **2026-12-18:** Token files in `$HOME` (`.github_pat`, `.cfroylarsen.xyz`,
  `.prox`, `.dep-token`) set to mode 600. `~/.dotoken` was already gone.
- **2026-12-18:** `~/.prox` now points `PM_API_URL` at
  `technodrome.xhousebreakx.org`, matching the Proxmox certificate.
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
