# tf

Terraform for a 3-node k3s cluster on Proxmox, with Cloudflare DNS and a Flux bootstrap.

## What it creates

- 3 VMs (`k3s-node-1..3`, IDs 200-202) cloned from template 9000 (see `../scripts`), static IPs `192.168.1.201-203`
- k3s: node 1 is the server, nodes 2-3 are agents. A kubeconfig is written to `tf/kubeconfig`
- DNS-only A records `k3s-node-N.xhousebreakx.org`, `technodrome` and `plex` in the Cloudflare `xhousebreakx.org` zone (`dns.tf`)
- Ingress config for the existing Cloudflare tunnel (`cloudflare.tf`): `home.roylarsen.xyz` to `http://plex.xhousebreakx.local:32400` (plus the existing `plex.roylarsen.xyz` rule), with the proxied CNAME in the `roylarsen.xyz` zone
- Blog routing on the same tunnel: `blag`, `www`, `blog` and the apex `roylarsen.xyz` go to the in-cluster `blag` service (`flux/clusters/k3s/blag`); the CNAMEs are proxied and adopted via `imports.tf`. `blog` and the apex 301 to `www` in nginx
- Transit API on the same tunnel: `transit-api.xhousebreakx.org` to the in-cluster `transitd` service, only for the paths `^/v1/(slack|[a-z]+/(slack|departures))$` (anything else on that host is 404 at the edge). Proxied CNAME in the `xhousebreakx.org` zone, plus a Cloudflare rate-limit rule (`cloudflare_ruleset.lab_ratelimit`, 100 requests per 10 s per IP)
- Flux, bootstrapped into the cluster against `roylarsen/infra` (`main`, `flux/clusters/k3s`)

## Prerequisites

Terraform >= 1.5, `flux` and `kubectl` on PATH, and these environment variables:

- `PM_API_URL` (ending `/api2/json`; use `technodrome.xhousebreakx.org`, which matches the Proxmox certificate), `PM_USER`, `PM_PASS`: Proxmox
- `CLOUDFLARE_API_TOKEN`: scoped token with Zone:DNS:Edit and Zone:Zone:Read on `roylarsen.xyz` and `xhousebreakx.org`, Zone:Zone WAF:Edit on `xhousebreakx.org` (rate-limit ruleset), and Account:Cloudflare Tunnel:Edit
- `TF_VAR_github_token`: GitHub PAT with repo access (needed when `bootstrap_flux=true`)

## Usage

```sh
terraform init
terraform apply -var tls_insecure=true   # needed if the Proxmox cert doesn't match the hostname
```

Set `-var bootstrap_flux=false` to skip Flux. `kvm` defaults to `true`; use `-var kvm=false` on hosts without `/dev/kvm` (slow emulation).

Common variables are in `variables.tf`: `vm_count`, `base_vmid`, `network_cidr`, `gateway`, `cores`, `memory`, `disk_size`, `dns_domain`, `dns_ttl`, `flux_branch`, `flux_path`.

## Files

`main.tf` (VMs and k3s), `dns.tf`, `cloudflare.tf`, `flux.tf`, `variables.tf`, `outputs.tf`, `versions.tf`.

## Secrets

State contains the SSH private key, k3s token, GitHub token. `tf/k3s_ssh_key`, `tf/kubeconfig` and state files are gitignored; keep them private.
