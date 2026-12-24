# Hetzner Cloud VPS fleet for g4sp4rz1nh0 remote nodes.
# Only TCP/22 is reachable from outside (firewall below); the g4sp4rz1nh0
# proxy ports are never published — the operator reaches them through SSH
# tunnels (g4sp4rz1nh0-docker -r). IPv6 is disabled on the nodes to keep the
# egress surface single-stack behind the host VPN.
#
# Swapping provider: replace this file with the equivalent resources for your
# provider, keeping the same variables (variables.tf) and outputs (outputs.tf)
# so g4sp4rz1nh0-docker --provision keeps working.

resource "hcloud_firewall" "g4sp4rz1nh0" {
  name = "${var.server_name}-fw"

  rule {
    direction  = "in"
    protocol   = "tcp"
    port       = "22"
    source_ips = split(",", var.allowed_ssh_cidrs)
  }

  labels = {
    app = var.label_scope
  }
}

resource "hcloud_server" "g4sp4rz1nh0" {
  count       = var.server_count
  name        = "${var.server_name}-${count.index + 1}"
  image       = var.image
  server_type = var.server_type
  location    = var.location
  ssh_keys    = var.ssh_key_name != "" ? [var.ssh_key_name] : []
  firewall_ids = [hcloud_firewall.g4sp4rz1nh0.id]

  public_net {
    ipv4_enabled = true
    ipv6_enabled = false
  }

  labels = {
    app  = var.label_scope
    node = "${count.index + 1}"
  }
}
