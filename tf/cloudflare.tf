variable "cloudflare_zone_name" {
  description = "Existing Cloudflare zone that hosts the tunnel hostname."
  type        = string
  default     = "roylarsen.xyz"
}

variable "cloudflare_tunnel_id" {
  description = "ID of the existing Cloudflare tunnel (the one the in-cluster cloudflared connects to)."
  type        = string
  default     = "cf1ee413-2a43-4dc7-997f-18c3a17946b1"
}

variable "cloudflare_tunnel_subdomain" {
  description = "Record name inside the zone that is routed through the tunnel."
  type        = string
  default     = "home"
}

variable "cloudflare_tunnel_origin" {
  description = "Local service the tunnel forwards to."
  type        = string
  default     = "http://plex.xhousebreakx.local:32400"
}

variable "blag_origin" {
  description = "In-cluster service that serves the blog."
  type        = string
  default     = "http://blag.blag.svc.cluster.local:8080"
}

variable "transit_origin" {
  description = "In-cluster service that serves the transit API (roylarsen/transit, issue #12)."
  type        = string
  default     = "http://transitd.transit.svc.cluster.local:8080"
}

variable "transit_api_hostname" {
  description = "Public hostname of the transit API, in the xhousebreakx.org zone."
  type        = string
  default     = "transit-api.xhousebreakx.org"
}

# The zone already exists; it is only looked up here.
data "cloudflare_zone" "this" {
  filter = {
    name = var.cloudflare_zone_name
  }
}

locals {
  cloudflare_account_id    = data.cloudflare_zone.this.account.id
  cloudflare_tunnel_fqdn   = "${var.cloudflare_tunnel_subdomain}.${var.cloudflare_zone_name}"
  cloudflare_tunnel_target = "${var.cloudflare_tunnel_id}.cfargotunnel.com"
}

# The tunnel itself already exists and its connector runs in the cluster; only its
# ingress config and DNS are managed here.
resource "cloudflare_zero_trust_tunnel_cloudflared_config" "plex" {
  account_id = local.cloudflare_account_id
  tunnel_id  = var.cloudflare_tunnel_id

  config = {
    ingress = [
      {
        hostname = local.cloudflare_tunnel_fqdn
        service  = var.cloudflare_tunnel_origin
      },
      {
        hostname = "plex.roylarsen.xyz"
        service  = "http://plex.xhousebreakx.local:32400"
      },
      {
        hostname = "blag.${var.cloudflare_zone_name}"
        service  = var.blag_origin
      },
      {
        hostname = "www.${var.cloudflare_zone_name}"
        service  = var.blag_origin
      },
      {
        hostname = "blog.${var.cloudflare_zone_name}"
        service  = var.blag_origin
      },
      {
        hostname = var.cloudflare_zone_name
        service  = var.blag_origin
      },
      # Transit API: only the app's endpoints are public. /healthz and
      # /v1/{feed}/rtcompare stay LAN-only (transit.xhousebreakx.org).
      {
        hostname = var.transit_api_hostname
        path     = "^/v1/(slack|[a-z]+/(slack|departures))$"
        service  = var.transit_origin
      },
      {
        hostname = var.transit_api_hostname
        service  = "http_status:404"
      },
      {
        service = "http_status:404"
      },
    ]
    warp-routing = {
      enabled = false
    }
  }
}

resource "cloudflare_dns_record" "tunnel" {
  zone_id = data.cloudflare_zone.this.zone_id
  name    = var.cloudflare_tunnel_subdomain
  type    = "CNAME"
  content = local.cloudflare_tunnel_target
  proxied = true
  ttl     = 1
}

# Staging hostname for the blog; www, blog and the apex are cut over separately.
resource "cloudflare_dns_record" "blag" {
  zone_id = data.cloudflare_zone.this.zone_id
  name    = "blag"
  type    = "CNAME"
  content = local.cloudflare_tunnel_target
  proxied = true
  ttl     = 1
}

# Public blog names, adopted from the former DigitalOcean App Platform CNAMEs.
locals {
  blog_records = {
    www  = "www"
    blog = "blog"
    apex = "@"
  }
}

resource "cloudflare_dns_record" "blog" {
  for_each = local.blog_records

  zone_id = data.cloudflare_zone.this.zone_id
  name    = each.value
  type    = "CNAME"
  content = local.cloudflare_tunnel_target
  proxied = true
  ttl     = 1
}

# Transit API (roylarsen/transit #12): proxied through the tunnel. Unlike the
# rest of the xhousebreakx.org zone (dns.tf), this record is public.
resource "cloudflare_dns_record" "transit_api" {
  zone_id = data.cloudflare_zone.lab.zone_id
  name    = var.transit_api_hostname
  type    = "CNAME"
  content = local.cloudflare_tunnel_target
  proxied = true
  ttl     = 1
}

# Edge rate limit for the transit API: a flood guard, looser than transitd's
# own per-client limit (60 tokens a minute). The free plan allows one rule per
# zone, with a 10 s period and a 10 s block.
resource "cloudflare_ruleset" "lab_ratelimit" {
  zone_id     = data.cloudflare_zone.lab.zone_id
  name        = "default"
  description = "Rate limits for public hostnames in xhousebreakx.org"
  kind        = "zone"
  phase       = "http_ratelimit"

  rules = [
    {
      ref         = "transit_api_flood"
      description = "Transit API: 100 requests per 10 s per IP"
      expression  = "(http.host eq \"${var.transit_api_hostname}\")"
      action      = "block"
      ratelimit = {
        characteristics     = ["cf.colo.id", "ip.src"]
        period              = 10
        requests_per_period = 100
        mitigation_timeout  = 10
      }
    },
  ]
}
