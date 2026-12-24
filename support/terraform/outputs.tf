output "node_names" {
  description = "VPS names"
  value       = hcloud_server.g4sp4rz1nh0[*].name
}

output "node_ips" {
  description = "Public IPv4 addresses of the VPS nodes"
  value       = hcloud_server.g4sp4rz1nh0[*].ipv4_address
}

output "remote_nodes_hint" {
  description = "Paste into remote_nodes=() in conf.d/g4sp4rz1nh0_remote.conf"
  value       = [for s in hcloud_server.g4sp4rz1nh0 : "root@${s.ipv4_address}"]
}
