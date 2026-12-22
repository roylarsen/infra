# xhousebreakx.org moved from DigitalOcean to Cloudflare on 2026-12-18.
# All records here point at private LAN addresses, so they are DNS-only (never
# proxied). The one public record in the zone, transit-api (proxied through the
# Cloudflare tunnel), lives in cloudflare.tf.
# grafana is managed by external-dns, not here.
data "cloudflare_zone" "lab" {
  filter = {
    name = var.dns_domain
  }
}

# Records are independent of VM provisioning; they only use the planned names and IPs.
resource "cloudflare_dns_record" "node" {
  count = var.vm_count

  zone_id = data.cloudflare_zone.lab.zone_id
  name    = "${local.node_names[count.index]}.${var.dns_domain}"
  type    = "A"
  content = local.node_ips[count.index]
  ttl     = var.dns_ttl
  proxied = false
}

# Hosts outside the cluster.
locals {
  lab_hosts = {
    technodrome = "192.168.1.61" # Proxmox
    plex        = "192.168.1.148"
  }
}

resource "cloudflare_dns_record" "lab_host" {
  for_each = local.lab_hosts

  zone_id = data.cloudflare_zone.lab.zone_id
  name    = "${each.key}.${var.dns_domain}"
  type    = "A"
  content = each.value
  ttl     = var.dns_ttl
  proxied = false
}

# Records created by hand during the cutover, adopted here.
import {
  for_each = {
    k3s-node-1 = { index = 0, id = "1cc36394a409ae4a8a9c0bed4880b116" }
    k3s-node-2 = { index = 1, id = "7ae0e37b2b7238758b0f6c09a68276a6" }
    k3s-node-3 = { index = 2, id = "90d7b6b3ca8fe1311b2bc55ae3423812" }
  }
  to = cloudflare_dns_record.node[each.value.index]
  id = "${data.cloudflare_zone.lab.zone_id}/${each.value.id}"
}

import {
  for_each = {
    technodrome = "b4f4100ba9a0f762bb005d5e47b9f4a1"
    plex        = "89a4efada94c4553908522c770967a5b"
  }
  to = cloudflare_dns_record.lab_host[each.key]
  id = "${data.cloudflare_zone.lab.zone_id}/${each.value}"
}
