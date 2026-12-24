# Ansible — prepare the remote VPS nodes

Run via the wrapper, after `terraform` created the VPS:

```
./g4sp4rz1nh0-docker --provision configure
```

The wrapper generates an inventory from `remote_nodes` in
`conf.d/g4sp4rz1nh0_remote.conf` (format `user@host[:port]` or `host`) and runs
`playbook.yml` against it.

What the playbook does on every node:
- installs `ca-certificates`, `curl`, `docker.io`, `nftables`, `tar` (Docker for
  the g4sp4rz1nh0 container);
- installs and enables the host VPN (`vpn_type`: `none` | `openvpn` | `wireguard`);
- optionally loads a host-level nftables kill switch (`killswitch_enabled`).

## VPN configs (gitignored — you supply them)

One config file per node, named after the inventory host (= host part of the
`remote_nodes` entry, without `user@`):

```
support/ansible/vpn_configs/<host>.ovpn   -> /etc/openvpn/g4sp4rz1nh0.conf   (vpn_type: openvpn)
support/ansible/vpn_configs/<host>.conf   -> /etc/wireguard/wg0.conf          (vpn_type: wireguard)
```

Per-host variables go in `support/ansible/host_vars/<host>.yml`; shared values in
`support/ansible/group_vars/all.yml` (see the comments there).

## Kill switch

Set `killswitch_enabled: true` plus `vpn_endpoint_ip` (VPN server IP on the
physical interface), `vpn_endpoint_port` and `vpn_interface` (`tun0` for
OpenVPN, `wg0` for WireGuard) per host. It filters OUTPUT + FORWARD (Docker
forwarded traffic included) and leaves INPUT untouched so SSH stays reachable.
Enable it only after the VPN is confirmed up; verify exit IP/DNS before usage.

After `--provision configure`, start the fleet with:

```
./g4sp4rz1nh0-docker -r -i 2 -c 5 -re exit
```
