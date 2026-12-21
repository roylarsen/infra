# Homelab topology

How traffic, storage and secrets flow through the homelab. Source of truth is
`tf/` (VMs, DNS, tunnel routes) and `flux/clusters/k3s/` (everything in the
cluster). Update this chart when either changes.

```mermaid
flowchart TB
    internet(("Internet"))
    lan(("LAN clients"))

    subgraph cloudflare["Cloudflare"]
        cfdns["DNS<br/>roylarsen.xyz (proxied)<br/>xhousebreakx.org (DNS-only, private IPs)"]
        cfedge["Tunnel edge"]
    end

    github["GitHub<br/>roylarsen/infra<br/>ghcr.io/roylarsen/blag"]

    subgraph home["Home network 192.168.1.0/24"]
        plex["plex<br/>192.168.1.148"]

        subgraph krang["krang: Synology DS 192.168.1.22"]
            iscsi[("iSCSI LUNs<br/>/volume1")]
            nfs[("NFS share<br/>/volume1/k8s")]
        end

        subgraph technodrome["technodrome: Proxmox 192.168.1.61"]
            subgraph k3s["k3s cluster: k3s-node-1 .201 (server), k3s-node-2 .202, k3s-node-3 .203"]
                metallb["MetalLB<br/>pool .160-.180"]
                gw["Istio ingress gateway<br/>192.168.1.161"]
                flux["Flux"]
                certmgr["cert-manager<br/>Let's Encrypt DNS-01"]
                extdns["external-dns"]
                cloudflared["cloudflared x2"]
                blag["blag x2<br/>nginx + exporter"]
                grafana["Grafana"]
                prom["Prometheus +<br/>Alertmanager"]
                openbao["OpenBao<br/>vault.xhousebreakx.org"]
                eso["External Secrets"]
                forgejo["Forgejo<br/>git.xhousebreakx.org<br/>SSH 192.168.1.162"]
                runner["Forgejo runner<br/>+ privileged dind"]
                csi["synology-csi +<br/>csi-driver-nfs"]
            end
        end
    end

    %% Public traffic: only through the tunnel
    internet --> cfdns --> cfedge
    cloudflared -- "outbound tunnel" --> cfedge
    cfedge -. "roylarsen.xyz, www, blog, blag" .-> cloudflared --> blag
    cfedge -. "home, plex" .-> cloudflared --> plex

    %% LAN traffic: private IPs in public DNS
    lan --> gw
    lan -- "git SSH" --> forgejo
    metallb -. "assigns IPs" .-> gw
    metallb -. "assigns IPs" .-> forgejo
    gw --> grafana
    gw --> openbao
    gw --> forgejo

    %% GitOps and automation
    flux -- "pulls manifests, image updates" --> github
    extdns -- "records" --> cfdns
    certmgr -- "DNS-01" --> cfdns

    %% Secrets
    eso -- "kubernetes auth" --> openbao
    eso -. "Secrets" .-> forgejo
    eso -. "Secrets" .-> runner
    runner -- "jobs, registry pushes" --> forgejo

    %% Monitoring
    prom -- "scrapes" --> blag
    prom -- "scrapes" --> cloudflared
    prom -- "scrapes" --> openbao
    prom -- "scrapes" --> forgejo
    grafana --> prom

    %% Storage
    csi --> iscsi
    csi --> nfs
    prom -. "PVC" .-> iscsi
    grafana -. "PVC" .-> iscsi
    forgejo -. "PVC" .-> iscsi
    runner -. "PVC: Docker cache" .-> iscsi
    openbao -. "PVC: Raft" .-> iscsi
    openbao -. "daily snapshots" .-> nfs
    forgejo -. "daily dumps" .-> nfs
```

## Notes

- **Public exposure** goes only through the Cloudflare tunnel: the blog and Plex.
  Everything behind the Istio gateway (Grafana, OpenBao, Forgejo) is LAN only.
- **Not in the chart:** k3s's bundled Traefik (`192.168.1.160`, unused),
  `tastefuldinosaurerotica.com` (DigitalOcean), and Terraform, which runs from
  the workstation with local state.
- **Bootstrap secrets** (Flux, the age key, the OpenBao unseal key) are SOPS in
  git; app secrets come from OpenBao through External Secrets.
