# Terraform — Hetzner Cloud VPS fleet for g4sp4rz1nh0 remote nodes

Run via the wrapper (settings come from the `provision` section of
`conf.d/g4sp4rz1nh0_provision.conf`):

```
export HCLOUD_TOKEN=...                 # Hetzner Cloud API token (never commit)
./g4sp4rz1nh0-docker --provision plan
./g4sp4rz1nh0-docker --provision apply
./g4sp4rz1nh0-docker --provision output  # prints node_ips + remote_nodes_hint
```

Then paste `remote_nodes_hint` into `remote_nodes=()` in
`conf.d/g4sp4rz1nh0_remote.conf`, drop the VPN configs into `support/ansible/vpn_configs/`
and run `./g4sp4rz1nh0-docker --provision configure`.

Destroy with `./g4sp4rz1nh0-docker --provision destroy`.

What it creates (variables mapped 1:1 from conf):
- `hcloud_server` x `provision_server_count` (name `<provision_server_name>-N`,
  type/location/image from conf, IPv6 disabled);
- `hcloud_firewall` allowing only TCP/22 from `provision_allowed_ssh_cidrs`
  — g4sp4rz1nh0 proxy ports are never exposed; access is via SSH tunnels from
  `g4sp4rz1nh0-docker -r`.

Provider: Hetzner Cloud (`hetznercloud/hcloud`). To use another provider,
replace `main.tf` keeping the same variables and outputs — the wrapper's
`--provision` mapping stays unchanged.
