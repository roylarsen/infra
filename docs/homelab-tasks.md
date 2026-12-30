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

## Projects

Larger pieces of work. Each is a stub until it's planned.

### Enabling PVCs in k8s

- **Goal:** persistent volumes that survive a pod moving to another node.
- **Done:** both backends run on krang (the DiskStation):
  `synology-csi-iscsi-retain` / `-delete` (iSCSI, ReadWriteOnce, for databases)
  and `synology-nfs` (NFS, ReadWriteMany, for bulk/shared data).
- **Default class:** `synology-csi-iscsi-delete`. k3s no longer manages
  `local-path` (a `.skip` file from `tf/storage.tf`); Flux owns it, not default.
- **Left:** set up snapshots/Hyper Backup on krang.

### OpenBao hosting

- **Running** since 2026-12-21: see Done. UI/API at https://vault.xhousebreakx.org
  (LAN only).
- **Logins:** use your own userpass user `rlarsen` (admin policy through
  identity). The bootstrap `admin` user is disabled, not deleted: its logins are
  bound to `192.0.2.1/32`. To re-enable, run
  `bao write auth/userpass/users/admin token_bound_cidrs=""`.
- **Left:** move `~/.openbao-init.json` (5 recovery keys, threshold 3; root
  token already revoked) and `~/.openbao-admin` into a password manager, then
  delete both files. Back up the age key and know that the unseal key is in
  `flux/clusters/k3s/openbao/unseal-key.sops.yaml`.
- **Follow-up:** move app secrets from SOPS to OpenBao + ESO (for example the
  Cloudflare tokens and cloudflared). SOPS stays for bootstrap (Flux, the age
  key, the OpenBao unseal key).

### Forgejo hosting

- **Running** since 2026-12-21: see Done. Web at https://git.xhousebreakx.org,
  SSH at `git@git-ssh.xhousebreakx.org` (LAN only). Admin login in
  `~/.forgejo-admin`: move it to a password manager, then delete the file.
- **Actions runner** `k3s-runner` (instance-wide) in `forgejo-runner`; see Done.
  Registry pushes from workflows need a token with `write:package` stored as an
  Actions secret: the automatic job token can't write packages.
- **Follow-up:** pull mirrors of the GitHub repos (Flux stays on GitHub).

### Remote Terraform state

- **Goal:** move `tf/` state off this machine into storage with backups.
- **Today:** state is only local (`tf/terraform.tfstate`), with no backup.
  It holds secrets, so it needs encryption and access control wherever it goes.
- **To decide:** the backend (for example an S3-compatible store like MinIO or
  Garage, or PostgreSQL), and where it runs. This Terraform creates the
  cluster, so state stored only in the cluster won't be there to rebuild it.
- Depends on: the storage chosen for enabling PVCs (not the PVCs themselves).

### Terraform from Forgejo Actions

- **Goal:** run `tf/` plans and applies from a Forgejo Actions workflow
  instead of this machine, with credentials from OpenBao rather than local
  env vars or files.
- **You:** put the tokens in OpenBao, e.g. under `secret/infra/terraform`:
  `cloudflare_api_token` (with the scopes listed in `tf/README.md`), the Proxmox
  `pm_api_url`/`pm_user`/`pm_pass`, and the GitHub PAT for `bootstrap_flux`.
- **Workflow reads OpenBao** with an AppRole that can only read that path: its
  `role_id`/`secret_id` become Forgejo Actions secrets. The workflow logs in
  with `bao`/`curl` and exports `CLOUDFLARE_API_TOKEN`, `PM_*` and
  `TF_VAR_github_token` for the job only, masked in logs.
- **Flow:** `terraform plan` on every push to `tf/`, with the plan in the job
  log. `apply` only by manual `workflow_dispatch` of a saved plan.
- **To decide:**
  - **Where the code lives:** the infra repo is on GitHub. Forgejo pull mirrors
    (the Forgejo follow-up above) don't run Actions, so either push a copy to
    Forgejo, or run the job from a Forgejo repo that checks out GitHub.
  - **Scope:** split Cloudflare (tunnel, DNS, rate limits) into its own root
    module with its own state, so CI can't touch the VMs or k3s.
    Proxmox/k3s/Flux can stay manual.
- **Depends on:** Remote Terraform state. CI can't use the local
  `tf/terraform.tfstate`.
- **Not in scope:** the transit project. It has its own tunnel, DNS record and
  rate-limit rule, with Terraform in its own repo (roylarsen/transit
  `deploy/terraform/`, #12), so it can move off the homelab.

## Upcoming dates

- **~2027-06:** Istio 1.32 support ends. Upgrade one minor at a time (charts
  from `blob.istio.io`, images from `docker.io/istio`); read the upgrade notes.
- **2027-02-09:** `grafana-tls` renews (cert-manager, DNS-01 via Cloudflare).
  Check it goes Ready.
- **2027-11-06:** the GitHub PAT used by Flux (`flux-system` Secret), Flux
  image automation and local pushes expires. Rotating it means updating the
  `flux-system` Secret as well, or Flux stops syncing.
- **2027-11-07:** the Terraform Cloudflare token expires.

## Decisions and accepted risks

- **The Forgejo runner uses privileged Docker-in-Docker**, so a workflow can
  take over the node it runs on. Accepted: only you can push to Forgejo, and
  it's needed for container builds. Pin third-party actions to versions.
- **The blog depends on the homelab.** A home network, cluster or tunnel outage
  takes the blog down. Accepted; there is no rollback host.
- **Private IPs in public DNS.** `xhousebreakx.org` publishes 192.168.1.x
  addresses (DNS-only, not proxied). Accepted.
- **`tastefuldinosaurerotica.com` stays in DigitalOcean** for now. Nothing
  automates it, and there is no active DigitalOcean token.
- **Flux pushes to infra `main`.** `fluxcdbot` commits blog image tags, so pull
  before pushing. Pause with `flux suspend image update blag`.
- **synology-csi skips TLS verification.** krang's DSM uses its default
  self-signed certificate, so the driver sets `insecureSkipVerify: true`.
  Accepted for the homelab.

## Done

- **2026-12-30:** Blog path made drain-safe. cloudflared: replicas spread across
  nodes (DoNotSchedule), a readiness probe, and a PDB with minAvailable 1.
  CoreDNS (owned by k3s) scaled to 2 by hand with
  `kubectl -n kube-system scale deploy coredns --replicas=2`. Its PDB and the
  `CoreDNSSingleReplica` alert are in `flux/clusters/k3s/node-maintenance`.
  The blog already had 2 spread replicas and a PDB.
- **2026-12-23:** Alertmanager notifies Discord (`flux/clusters/k3s/alerting`).
  The AlertmanagerConfig `discord` is the global config
  (`alertmanagerSpec.alertmanagerConfiguration`). Every namespace's alerts go to
  Discord, Watchdog and InfoInhibitor go to `null`, and the chart's default
  inhibit rules still apply. The webhook comes from OpenBao `secret/discord` via
  ESO. Tested with a test alert.
- **2026-12-23:** Project x monitoring (`flux/clusters/k3s/transit/monitoring.yaml`):
  PodMonitors for transitd (metrics on its own port 9090, no Service routes to it)
  and the project's cloudflared, a PrometheusRule (transitd down, schedule refresh
  failing, calendar ending/ended, realtime stale, 5xx rate, tunnel down), and the
  Grafana dashboard "Transit" (uid `transit`, `dashboards/transit.json`). Alerts go
  to Discord like everything else.
- **2026-12-22:** Project x API public at https://transit-api.xhousebreakx.org through
  its own Cloudflare tunnel (Terraform in the project's repo, not `tf/`). The
  cloudflared Deployment runs in the `transit` namespace (`629581a`) with its token
  from OpenBao `secret/transit/cloudflared-tunnel`. Only the API paths are routed;
  there's a zone rate-limit rule of 100 requests per 10 s per IP on that host.

- **2026-12-22:** transitd polls CTA GTFS-Realtime trip updates every 30 s (key in
  OpenBao `secret/transit/cta-gtfsrt`, ExternalSecret `cta-gtfsrt`, `a312278`).
  `/healthz` shows realtime age, trips and trips matched to the schedule.
- **2026-12-22:** Transit app backend `transitd` deployed (`flux/clusters/k3s/transit`,
  source in Forgejo `roylarsen/transit`): one replica, LAN-only at
  https://transit.xhousebreakx.org. Images come from the Forgejo registry, which
  refuses anonymous pulls: ESO renders `forgejo-registry` (dockerconfigjson) from
  OpenBao `secret/transit/registry-pull` (read-only package token) into `transit`
  (on the `transitd` ServiceAccount) and `flux-system` (ImageRepository). Flux
  image automation bumps the tag like the blog. CI's push token is
  `secret/transit/registry`. Public tunnel route comes later.
- **2026-12-22:** transitd imports GTFS schedules into SQLite on the 5Gi
  `transitd-data` volume (`synology-csi-iscsi-retain`, mounted at `/data`), one
  file per feed (CTA ~390 MB), checked daily. `/healthz` shows each feed's
  calendar end and warns under 14 days left.
- **2026-12-21:** Forgejo Actions runner (`flux/clusters/k3s/forgejo-runner`,
  forgejo-runner 13.3.0 + privileged `docker:29.10.2-dind`, capacity 1, 30Gi
  iSCSI volume for the Docker layer cache and `actions/cache`). Registered offline
  with a shared secret in OpenBao (`secret/forgejo/runner`); ESO renders the
  runner config. Actions enabled in Forgejo (`DEFAULT_ACTIONS_URL`
  data.forgejo.org). Tested: checkout, `docker build`, push to the Forgejo
  registry with a `write:package` token; restart keeps the same runner.
- **2026-12-21:** Blog Grafana dashboard "Blog" (uid `blog`,
  `flux/clusters/k3s/blag/dashboards/blog.json`): nginx, Cloudflare tunnel
  (requests, status codes, 5xx share, tunnel connections) and pod panels.
  cloudflared metrics are now scraped by a PodMonitor (`fca4690`, `2c9561d`).
- **2026-12-21:** Istio upgraded 1.30.5 → 1.31.6 → 1.32.2 in place
  (`a56ba91`, `87cf9e5`); 1.30 went EOL 2026-12-17. Gateway sites, Prometheus
  targets and DNS checked after each hop. A reconcile of `istio` briefly shows
  dependents as "dependency not ready"; reconcile them in order to clear it.
- **2026-12-21:** Forgejo 15.0.14 deployed (`flux/clusters/k3s/forgejo`, chart
  17.3.5 from `oci://code.forgejo.org/forgejo-helm`): SQLite on a 10Gi
  `synology-csi-iscsi-retain` volume, one replica, registration off and sign-in
  required. Web via the Istio gateway (`git-tls` from Let's Encrypt; `/metrics`
  blocked there). SSH on MetalLB 192.168.1.162 with an external-dns record.
  Admin login and `SECRET_KEY`/`INTERNAL_TOKEN`/`JWT_SECRET` come from
  OpenBao (`secret/forgejo/*`) via ESO. Daily `forgejo dump` to krang NFS
  (`forgejo-backups`, 14 days). Tested: SSH push, HTTPS clone, backup, moving
  to another node.
- **2026-12-21:** External Secrets Operator 2.15.0 deployed
  (`flux/clusters/k3s/external-secrets`) with ClusterSecretStore `openbao`
  (`flux/clusters/k3s/external-secrets-config`): KV v2 mount `secret`, Kubernetes
  auth role `external-secrets`, read-only policy `external-secrets`. The policy
  and role were created by hand in OpenBao and aren't in Git. Tested with an
  ExternalSecret syncing a value into a Secret.
- **2026-12-21:** OpenBao 2.7.4 deployed (`flux/clusters/k3s/openbao`, chart
  0.30.9): 1 replica, Raft storage on `synology-csi-iscsi-retain`, static-key
  auto-unseal from a SOPS Secret, listener TLS from a private cert-manager CA
  (`openbao-ca` ClusterIssuer), Istio gateway with Let's Encrypt at
  `vault.xhousebreakx.org`. Configured: KV v2 at `secret/`, Kubernetes and
  userpass auth, `admin` user, stdout audit log (declared in the server config).
  Daily Raft snapshots to krang NFS (`openbao-snapshots`, 14 days), restore
  tested. ServiceMonitor, alerts (`OpenBaoSealed`, `OpenBaoDown`,
  `OpenBaoUnhealthy`) and a Grafana dashboard. Moved between nodes and came back
  unsealed on its own.
- **2026-12-21:** Monitoring volumes (Prometheus, Alertmanager, Grafana)
  moved from `local-path` to `synology-csi-iscsi-delete` with their data. The
  old local-path PVs were kept (Retain, Released) as a fallback; delete them
  once the new ones are trusted.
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

- **Using an OpenBao secret in an app:** write it with `bao kv put
  secret/<app>/<name> key=value`, then add an `ExternalSecret` (store
  `ClusterSecretStore/openbao`, `remoteRef.key: <app>/<name>`) next to the app
  in Git. Any namespace can read any path under `secret/` through this store.
- **OpenBao config changes need a pod restart.** The chart doesn't roll the
  pod when `openbao-config` changes; `kubectl delete pod -n openbao openbao-0`
  after Flux applies it (wait ~1 min for the ConfigMap to reach the pod first).
  Audit devices can only be declared in that config, not via the API.
- **Changing VM memory/CPU reboots the VM** (no memory hotplug). Roll one node
  at a time: drain, `terraform apply -target=<one VM>`, wait Ready, uncordon.
  `-target` pulls in dependencies: any `proxmox_vm_qemu.agent[N]` also takes
  `proxmox_vm_qemu.server` (`depends_on`), and `null_resource.storage_prereqs`
  takes every VM. Do the server first, on its own, so later agent targets
  find nothing left to change on it.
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
