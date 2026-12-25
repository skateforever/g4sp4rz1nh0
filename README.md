# g4sp4rz1nh0
A fork of gr1nch's tool called splitter and changes by me to understand and improve some features.</br>

This is modified copy of Splitter (https://github.com/renergr1nch/splitter) made by Rener Alberto (aka Gr1nch), from DcLabs Security Team.</br>

I'm trying to create a minimum infrastructure to help me during a Black Box Pentest, using a modified splitter version that contemplates setup some VPS's with VPN's and running TOR instances.</br>

Use it for yourself and take responsibility for your actions if you are using it for any criminal act.</br>

If you have any doubts about how it works, go to the splitter page and read the documentation provided there or try to read the code generated here, as it has been modified to make it easier to read and make any modification simpler.</br>

# Documentation

This README covers day-to-day usage. Extended documentation lives under [`docs/`](docs/):

| File | What it is |
| --- | --- |
| [`docs/index.html`](docs/index.html) | Navigable index of everything below (PT-BR/EN-US toggle), with suggested reading order |
| [`docs/g4sp4rz1nh0_how_works_en-us.md`](docs/g4sp4rz1nh0_how_works_en-us.md) / [`pt-br`](docs/g4sp4rz1nh0_how_works_pt-br.md) | Full usage manual: repo tree, execution flow, 7-file config, proxy modes, ports, lifecycle and opsec |
| [`docs/g4sp4rz1nh0_how_works_en-us.html`](docs/g4sp4rz1nh0_how_works_en-us.html) / [`pt-br`](docs/g4sp4rz1nh0_how_works_pt-br.html) | Browser version of the manual above |
| [`docs/SEQUENCE-DIAGRAM-en-us.md`](docs/SEQUENCE-DIAGRAM-en-us.md) / [`pt-br`](docs/SEQUENCE-DIAGRAM-pt-br.md) | Architecture, sequence diagrams, and the integration guide for extending the tool |
| [`docs/sequence-diagram-en-us.html`](docs/sequence-diagram-en-us.html) / [`pt-br`](docs/sequence-diagram-pt-br.html) | Browser version of the sequence diagrams above |
| [`docs/CONTRIBUTING-en-us.md`](docs/CONTRIBUTING-en-us.md) / [`pt-br`](docs/CONTRIBUTING-pt-br.md) | Collaboration playbook: extension contract, review checklist, done criteria, session handoff |
| [`docs/CONTRIBUTING-en-us.html`](docs/CONTRIBUTING-en-us.html) / [`pt-br`](docs/CONTRIBUTING-pt-br.html) | Browser version of the contributing guide |
| [`docs/external-proxies-opsec-en-us.md`](docs/external-proxies-opsec-en-us.md) / [`pt-br`](docs/external-proxies-opsec-pt-br.md) | External proxies: remote list sources, validation, cache, file paths and opsec risks |
| [`docs/tor-opsec-tuning-en-us.md`](docs/tor-opsec-tuning-en-us.md) / [`pt-br`](docs/tor-opsec-tuning-pt-br.md) | TOR relay modes, paranoid rotation, opsec+speed tuning, DNS LB and bridges |
| [`docs/TODO.md`](docs/TODO.md) | Backlog and points of attention (real-world validation pending, known limits, future work) |
| [`docs/tools/md_to_html.py`](docs/tools/md_to_html.py) | Markdown → HTML converter used to render the browser pages under `docs/` |

# Layout

The project follows the same layout as the collector tool:

```
g4sp4rz1nh0            entry script (CLI, checks, dispatch)
g4sp4rz1nh0-docker     host-side wrapper: local Docker run, -r remote fleet, --provision, --shutdown/--status
Dockerfile             Debian image: tor, tor-geoipdb, privoxy, haproxy, dnsdist, curl, proxychains4, expect, iproute2, procps
docs/                  extended documentation (manual, sequence diagrams, CONTRIBUTING, opsec notes, TODO, index.html)
docs/assets/           shared CSS for the HTML docs (no JavaScript)
docs/tools/            md_to_html.py Markdown → HTML converter
tests/                 bash test suite (config loader/preflight, CLI, external proxies)
.github/workflows/     CI workflow (bash -n, shellcheck, tests)
support/terraform/             Hetzner Cloud VPS creation (hcloud provider; token via HCLOUD_TOKEN)
support/ansible/               node prep: Docker + host VPN + optional nftables kill switch
support/templates/             .example reference configs (g4sp4rz1nh0_*.conf, proxies.txt)
support/user.js                browser hardening (arkenfox-based user.js from upstream splitter; copy to a Firefox profile)
conf.d/
  g4sp4rz1nh0_core.conf            colours/dates/user/defaults + runtime root/client helper path
                                   + stats password redaction + docker wrapper (image/container/platform/bind addr/limits)
  g4sp4rz1nh0_remote.conf          remote fleet (nodes/tunnels/master) + provisioning (terraform/ansible)
  g4sp4rz1nh0_haproxy.conf         master HTTP/SOCKS/stats ports + health checks + header controls
  g4sp4rz1nh0_privoxy.conf         Privoxy instances
  g4sp4rz1nh0_dns.conf             dnsdist DNS LB ports/policy
  g4sp4rz1nh0_tor.conf             TOR countries + base ports/bootstrap/leak protection + torrc tuning
  g4sp4rz1nh0_external_proxies.conf  external proxy pool + validation
                       # loaded in order from g4sp4rz1nh0_config_files in functions/utils.sh;
                       # missing files must be copied manually from support/templates/*.example
functions/
  utils.sh             banner, reset_vars, config loader, central validation, random helpers, secrets, shell proxy
  message.sh           message_info / message_ok / message_error
  usage.sh             help output
  menu.sh              CLI option registry + menu() + check_argument()
  check_binaries.sh    dependency check
  check_execution.sh   required parameters + conflicts
  check_structure.sh   creates the runtime tree under /tmp/g4sp4rz1nh0
  haproxy.sh           HAProxy config + lifecycle
  tor.sh               TOR instances, relay selection, circuit renewal
  privoxy.sh           Privoxy instances (HTTP -> TOR SOCKS5)
  dns.sh               dnsdist DNS load balancer config + lifecycle
  external_proxies.sh  external proxy sources, validation, cache and activation
  watchdog.sh          --paranoid country rotation (internal --country-rotation mode)
  remote.sh            remote master (internal --remote-master mode: HAProxy only)
  run.sh               orchestration, summary, hold (--hold), stop (--kill / --shutdown)
sources/
  torrc.sh             per-instance TOR config body
  privoxy.sh           per-instance Privoxy config body
  haproxy.sh           HAProxy config/backend/server bodies
  tor_expect.sh        expect script body (ControlPort NEWNYM)
  dnsdist.sh           dnsdist policy + per-instance DNSPort backend body
```

Runtime tree (created on every run, removed by `--kill`/`--shutdown`):
`/tmp/g4sp4rz1nh0/` with `tor/`, `privoxy/`, `haproxy/`, `dnsdist.conf`,
`proxychains.conf`, `startup.log`, `access.log`.

# Usage (system)

```
./g4sp4rz1nh0 -i 2 -c 15 -re exit -l
./g4sp4rz1nh0 -i 2 -c 5  -re speed -l -p
./g4sp4rz1nh0 -i 2 -c 5  -re none -l
./g4sp4rz1nh0 --kill            # ignores other options
./g4sp4rz1nh0 --shutdown        # must be used alone
```

`-re` modes: `entry` (country = EntryNodes, other exit countries as
ExitNodes), `exit` (country = ExitNodes, other entry countries as
EntryNodes), `speed` (same country for entry and exit) and `none` (no country
enforced: EntryNodes/ExitNodes use `accepted_countries`). `entry`, `exit` and
`speed` pick the enforced country from `entry_countries`, `exit_countries` and
`accepted_countries` respectively (all shipped as the verified guard+exit set).

`-p|--paranoid` country rotation gives each instance its own random lifetime
between `keep_same_country_for_at_least` and `change_country_interval`
(170-200s default) and rotates one instance at a time; it only starts when
`my_country_list` is `RANDOM`, more than 5 countries are in use and mode is
not `none`.

Browser/tool entry points (defaults; ports live in `conf.d/g4sp4rz1nh0_haproxy.conf`
and `conf.d/g4sp4rz1nh0_dns.conf` and are configurable): SOCKS
`127.0.0.1:63535` (`haproxy_master_socks_port`), HTTP `127.0.0.1:63536`
(`haproxy_master_proxy_port`), HAProxy stats
`http://127.0.0.1:63537/g4sp4rz1nh0_tor_status` (`haproxy_master_proxy_stat_port`),
DNS load balancer `127.0.0.1:5353` inside the runtime / host `15353` in Docker
(`dns_lb_port` / `dns_lb_host_port`, UDP/TCP dnsdist).

# Host-facing endpoints (collector / other tools / proxychains)

The Docker wrapper publishes both proxy protocols on
`g4sp4rz1nh0_docker_host_address` (default `127.0.0.1`, loopback only — host
tools use 127.0.0.1 directly). To publish on the host IP/LAN/VPN or make it
reachable from collector containers, set it to `0.0.0.0` (every host
interface) or a specific host/VPN IP; combine with nftables/firewall rules to
restrict who can connect:

- HTTP proxy:   `http://<host>:63536`
- SOCKS5 proxy: `socks5h://<host>:63535` (also `socks5://`)
- Stats:        `http://<host>:63537/g4sp4rz1nh0_tor_status`
- DNS LB:       `<host>:15353` UDP/TCP (`dns_lb_host_port`, published from the
  container's `dns_lb_port` = 5353; 15353 avoids the host mDNS/avahi socket on 5353)

All four host-facing ports are configurable: `haproxy_master_socks_port`
(63535), `haproxy_master_proxy_port` (63536), `haproxy_master_proxy_stat_port`
(63537) in `conf.d/g4sp4rz1nh0_haproxy.conf`, and `dns_lb_port` (5353) /
`dns_lb_host_port` (15353) in `conf.d/g4sp4rz1nh0_dns.conf`. The wrapper, the
HAProxy/dnsdist templates and the summaries all read these variables, so
changing a port in conf rebinds and republishes it everywhere; defaults stay
the current values.

Preflight config validation (`validate_g4sp4rz1nh0_config` in
`functions/utils.sh`, called by both `g4sp4rz1nh0` and `g4sp4rz1nh0-docker`
right after loading `conf.d` and applying env overrides) aborts with exit 1
before starting anything if a value is invalid: ports must be integers
1-65535 with no collisions among `haproxy_master_socks_port`,
`haproxy_master_proxy_port`, `haproxy_master_proxy_stat_port`, `dns_lb_port`
and `dns_lb_host_port`; timeouts/attempts/workers/limits and
countries/instances must be numeric; `entry/exit/accepted/blacklist_countries`
(and `my_country_list` unless `RANDOM`) must be comma-separated `{CC}` lists;
`proxy_mode` must be `tor`, `external` or `both`; flags must be `yes`/`no`;
validation/source URLs must be `http://` or `https://` (sources may also be
local file paths). All problems are listed together in a single error block.

Addresses printed in summaries/status and written into client files come from
`g4sp4rz1nh0_advertise_address`: `g4sp4rz1nh0_docker_proxy_address` when set,
otherwise the bind address (`0.0.0.0` displays as `127.0.0.1`). Set
`g4sp4rz1nh0_docker_proxy_address` to the host LAN/VPN IP (or
`host.docker.internal` on Docker Desktop) when collector or other containers
outside the host namespace must reach the published ports. Env overrides:
`G4SP4RZ1NH0_BIND_ADDRESS`, `G4SP4RZ1NH0_PROXY_ADDRESS`,
`G4SP4RZ1NH0_PROXYCHAINS_TYPE`.

On every start (and with `./g4sp4rz1nh0-docker --proxychains`) the wrapper:

- prints the host-facing HTTP/SOCKS5/stats/DNS endpoints and an `export
  http_proxy/...` snippet for collector/other tools;
- writes the HOST-side proxychains-ng config to `proxychains_file`
  (`~/.proxychains/proxychains.conf`) pointing at the published host
  `IP:PORT` (`host_proxychains_type="http"` -> `haproxy_master_proxy_port`,
  default 63536; `"socks5"` -> `haproxy_master_socks_port`, default 63535).
  Use it directly on the host: `proxychains4 <command>` (or
  `proxychains4 -f ~/.proxychains/proxychains.conf <command>`).

Note: `127.0.0.1` keeps the proxies host-loopback only. Setting
`g4sp4rz1nh0_docker_host_address="0.0.0.0"` exposes them to everything
reachable on the host interfaces (keep the host behind the VPN/firewall and
restrict with nftables if needed). Remote-fleet nodes are always started with
loopback-only binds (`G4SP4RZ1NH0_BIND_ADDRESS=127.0.0.1`); only the
operator-side master is published per this config.

# External proxies (isolated or parallel to TOR)

Use third-party proxies from list sites either **instead of TOR** (`-pm
external`, no TOR instances, no dnsdist, `-p` rotation skipped, TOR flags
optional) or **in parallel with TOR** (`-pm both`, merged into the same HAProxy
master). Only proxies that actually work are used: candidates are really probed
through `curl` before every external/both start (unless a fresh validated cache
is reused), and only proxies with
`external_proxy_validation_required_success` out of
`external_proxy_validation_attempts` HTTP 1xx-3xx replies through
`external_proxy_validation_url` and average latency <=
`external_proxy_max_latency_ms` are written to the validated list (sorted by
latency). The validated list is capped by `external_proxy_max_active` (default
50) at activation time.

```
cp support/templates/proxies.txt.example support/proxies/proxies.txt   # manual copy
# edit support/proxies/proxies.txt (http://[user:pass@]host:port, socks5://[user:pass@]host:port)
./g4sp4rz1nh0-docker --validate-proxies                                 # host/curl standalone validation
./g4sp4rz1nh0-docker -pm external -l                                    # isolated: replaces TOR
./g4sp4rz1nh0-docker -i 2 -c 5 -re exit -l -pm both                     # parallel: TOR + external
./g4sp4rz1nh0-docker -pm external -pl /path/to/custom-list.txt -l       # override candidate file
```

- Candidates: `external_proxies_file` (default local file
  `support/proxies/proxies.txt`) plus `external_proxy_sources=()` — the list of
  remote proxy sites/files to fetch at validation/start. By default it ships
  with public raw list endpoints (TheSpeedX, monosans, proxy-list.download);
  replace or clear it with the sites you trust. Each entry can be a plain URL
  or local file, or use a `http|` / `socks5|` prefix to tag bare `host:port`
  lines from that source with the protocol (explicit schemes in the content
  always win). Plain-text lists, proxy URLs and simple HTML tables
  (`<td>IP</td><td>PORT</td>`) are parsed. `-pl|--proxy-list <file>` overrides
  the local `external_proxies_file` (remote sources still apply).
  `external_proxy_max_candidates` (default 200; 0 = no cap) limits how many
  deduped candidates are sent to validation. `support/proxies/` is gitignored
  because lists may contain credentials.
- Validation output: `${external_proxies_validated_file}` inside the runtime
  tree (`/tmp/g4sp4rz1nh0/proxies_validated.txt`) and a host copy at
  `external_proxies_host_validated_file`
  (`support/proxies/validated.txt`) written by `--validate-proxies` or pulled
  from the container by the Docker wrapper after start.
- Cache/reuse: `external_proxy_reuse_validated="yes"` (default `no`) lets
  `-pm external` / `-pm both` reuse the validated list instead of probing all
  candidates again, as long as it is younger than
  `external_proxy_validated_ttl` (default `1800s`, optional `s` suffix; `0` =
  no expiry). The runtime copy is seeded from
  `external_proxies_host_validated_file` when the temp tree was wiped (also
  readable inside the read-only container). `--validate-proxies` always
  validates from scratch.
- Protocols: external HTTP proxies are fronted by one Privoxy per proxy
  (`forward / host:port`; HTTP `user:pass@` credentials are injected through
  an actionsfile with `Proxy-Authorization: Basic`), external SOCKS5 proxies
  are fronted by Privoxy (`forward-socks5 / [user:pass@]host:port .`) and
  no-auth SOCKS5 proxies are also added directly to the HAProxy SOCKS backend.
  If every working proxy needs auth or is HTTP-only, the HAProxy SOCKS
  frontend (`haproxy_master_socks_port`, default 63535) is omitted and only
  the HTTP frontend (`haproxy_master_proxy_port`, default 63536) is exposed;
  the summary/status says so.
- `-pm external` uses only validated external proxies: no TOR processes, no
  DNS LB, no circuit renewal/country rotation. `-pm both` keeps TOR behavior
  and appends external Privoxy/SOCKS backends to the same HAProxy frontends;
  DNS load balancing still covers only the TOR instances. In external mode
  the wrapper omits the DNS LB / disabled SOCKS5 lines from the host endpoint
  summary and falls back to HTTP in the host proxychains config when SOCKS5 is
  unavailable. When external proxies only reach a specific test target, point
  `haproxy_health_check_url_external` (or `haproxy_health_check_url` when
  empty) at a URL they can fetch so HAProxy keeps them UP (otherwise layer7
  checks can mark them DOWN and the master returns 503). TOR backends always
  use `haproxy_health_check_url`. With `-pm both` and a distinct external URL,
  external Privoxy servers are emitted in their own `EXT_PRIVOXY_INSTANCES`
  backend and the HTTP frontend splits traffic proportionally between both
  backends.
- Config keys live in `conf.d/g4sp4rz1nh0_external_proxies.conf`:
  `proxy_mode`, `external_proxies_file`,
  `external_proxy_sources` (remote proxy-list sites/files, with optional
  `http|`/`socks5|` hints), validation URL/attempts/required_success/timeout/
  workers/max_latency_ms/max_candidates/max_active,
  `external_proxy_reuse_validated`, `external_proxy_validated_ttl`,
  `external_privoxy_start_port`. CLI:
  `-pm|--proxy-mode <tor|external|both>`, `-pl|--proxy-list <file>`,
  `--validate-proxies`.
- **Opsec warning:** public/free proxies can log, inject or modify traffic and
  destroy anonymity. They are meant only for tests that explicitly require a
  non-TOR egress; keep the VPN/firewall on the host as usual.

# P2 runtime hardening

- Country DataDirectory cache: `tor_country_datadir_cache="yes"` makes the
  `-p` watchdog save each instance's TOR DataDirectory under
  `/tmp/g4sp4rz1nh0/tor/.country_cache/<CC>` before wiping it (config/pid/
  expect/logs/lock/state removed) and restore it when an instance rotates
  back to a used country, speeding up bootstrap. Guard/circuit state is not
  shared.
- Optional HTTPTunnelPort: `tor_http_tunnel_enabled="yes"` allocates one
  `HTTPTunnelPort` per TOR instance (5199+, localhost only) — HTTP proxy
  straight to TOR without privoxy. Disabled by default.
- Periodic status: `status_show_interval` (default 215s; 0 disables) starts
  an internal `--status-loop` helper printing endpoints, stats credentials
  and instances/countries (visible in docker logs via
  `g4sp4rz1nh0-docker --logs`). On demand: `./g4sp4rz1nh0 --status`.
- Header controls: `haproxy_spoof_tor_browser_headers="yes"` rewrites plain
  HTTP request headers to the configured `tor_browser_user_agent` (HTTPS
  CONNECT tunnels untouched); `include_security_headers_in_http_response`
  defaults to `no` (rewriting response headers masks the target's real
  headers during black-box pentests; set `yes` for extra hardening).
- Non-root container: the image runs as user `g4sp4rz1nh0` (uid 1000); the
  wrapper mounts `/tmp` tmpfs with `mode=1777` so the runtime tree under
  `/tmp/g4sp4rz1nh0` is writable. Writes to `$HOME` (proxychains/shell proxy)
  are skipped gracefully in the read-only container.

# Stats password redaction

The HAProxy stats password (random `.control_password` in the runtime tree) is
redacted by default in the startup summary, `--status`/`--status-loop` output,
`access.log` and container logs (`g4sp4rz1nh0-docker --logs`): it prints
`********` plus a hint. HAProxy still authenticates with the real password
(`stats auth` is unchanged). To reveal it, set
`redact_stats_password="no"` in `conf.d/g4sp4rz1nh0_core.conf`, or override
per invocation with `G4SP4RZ1NH0_SHOW_SECRETS=yes` (forwarded to the
container by the wrapper; `=no` forces redaction). The real value stays in
`/tmp/g4sp4rz1nh0/.control_password` (mode 600) inside the runtime.

# Client helpers (P1)

- DNS load balancing (dnsdist): `dns_lb_enabled="yes"` starts dnsdist on
  `dns_lb_listen_addr:dns_lb_port` (default `127.0.0.1:5353`; inside Docker
  the wrapper binds `0.0.0.0` and publishes `dns_lb_port` on
  `g4sp4rz1nh0_docker_host_address:dns_lb_host_port`, default host port 15353,
  both UDP and TCP) and allocates one `DNSPort` (5299+) per TOR instance;
  dnsdist balances every DNS query over all instances with TOR-DNS health
  checks. Point your resolver/tools at it to avoid local DNS leaks
  (`dig @127.0.0.1 -p 5353 example.com` or `-p 15353` on the host). Set
  `dns_lb_enabled="no"` to disable (DNSPort is then not emitted and dnsdist
  is not required).
- Proxychains: every run writes `/tmp/g4sp4rz1nh0/proxychains.conf`
  (strict_chain, proxy_dns, master HTTP proxy on `haproxy_master_proxy_port`,
  default 63536) and also installs it
  at `proxychains_file` (`~/.proxychains/proxychains.conf`) when HOME is
  writable; in the read-only container only the runtime copy is written.
- Shell proxy environment: `configure_shell_proxy` writes `http_proxy`,
  `https_proxy`, `ftp_proxy`, `rsync_proxy` (master HTTP port), `all_proxy`
  (`socks5h://` master SOCKS port — remote DNS) and `no_proxy` with the full
  RFC1918/loopback/CPE/reserved CIDR list into `~/.bashrc` (skipped when
  not writable, e.g. read-only container).
- TOR upstream proxy chaining: `tor_https_proxy` (`host:port`) and optional
  `tor_https_proxy_auth` (`user:pass`) in conf emit `HTTPSProxy` /
  `HTTPSProxyAuthenticator` in every torrc — chain TOR OR traffic through
  another proxy/VPS layer for the layered SPLITTER NETWORK topology.
- TOR bridges (networks that block direct TOR): set `tor_use_bridges="yes"`
  and fill `tor_bridges=("obfs4 ..." ...)` in
  `conf.d/g4sp4rz1nh0_tor.conf` (commented obfs4/meek_lite/snowflake examples
  in the file; entries omit the `Bridge ` keyword). Every torrc gets
  `UseBridges 1` plus one `Bridge` line per entry. Enabled with no entries,
  unknown type, malformed `<type> <host:port>` or duplicate line aborts at
  startup. Default `"no"` leaves the torrc unchanged.
- Browser hardening: `support/user.js` (arkenfox-based, from upstream
  splitter) hardens Firefox (remote DNS through SOCKS, WebRTC off, prefetch
  off, etc.). Copy it into a dedicated Firefox profile directory.

# Usage (Docker — recommended)

The VPN stays on the HOST: the container uses Docker's default bridge, so its
egress follows the host default route (the VPN). No VPN/NET_ADMIN/tun device
inside the container; running inside Docker only needs the ports published on
127.0.0.1 and `HAPROXY_LISTEN_ADDR=0.0.0.0` (passed by the wrapper).

```
./g4sp4rz1nh0-docker -i 2 -c 15 -re exit -l       # auto-builds image if missing, starts detached
./g4sp4rz1nh0-docker -i 2 -c 5  -re speed -l -p
./g4sp4rz1nh0-docker --shutdown                   # SIGTERM -> clean stop of TOR/Privoxy/HAProxy
./g4sp4rz1nh0-docker --status
./g4sp4rz1nh0-docker --logs
./g4sp4rz1nh0-docker --image-build
./g4sp4rz1nh0-docker --image-rm
```

The wrapper prints the runtime summary (endpoints, random stats credentials,
country list) as soon as it appears in the container logs; the container runs
in `--hold` mode (foreground while HAProxy lives) and traps SIGTERM/SIGINT to
stop everything cleanly. Image/container/platform/host bind address/limits
(tmpfs size, nofile, memory) all come from
`conf.d/g4sp4rz1nh0_core.conf`.

# Usage (remote fleet — -r|--remote)

Same wrapper, same flag — no extra script:

```
./g4sp4rz1nh0-docker -r -i 2 -c 5 -re exit [-p]   # deploy/start fleet + tunnels + local master
./g4sp4rz1nh0-docker --status                      # local container + master/tunnels/nodes
./g4sp4rz1nh0-docker --shutdown                    # local container + master/tunnels/nodes
```

Provisioning (support/terraform/ + support/ansible/, run from the same wrapper):

```
export HCLOUD_TOKEN=...                          # Hetzner Cloud API token
./g4sp4rz1nh0-docker --provision plan
./g4sp4rz1nh0-docker --provision apply           # creates the VPS (support/terraform/)
./g4sp4rz1nh0-docker --provision output          # prints node_ips + remote_nodes_hint
# paste remote_nodes_hint into remote_nodes=() in conf.d/g4sp4rz1nh0_remote.conf
# drop VPN configs in support/ansible/vpn_configs/<host>.ovpn|conf (see support/ansible/README.md)
./g4sp4rz1nh0-docker --provision configure       # installs Docker + host VPN on each node
./g4sp4rz1nh0-docker --provision destroy         # destroys the VPS (support/terraform/)
```

Configuration lives in `conf.d/g4sp4rz1nh0_remote.conf` (`remote_nodes` SSH
targets, `remote_repo_dir`, `remote_ssh_key`, tunnel base ports, state dir,
master container, `remote_load_balancing_algorithm`) and
`conf.d/g4sp4rz1nh0_remote.conf` (`provision_*`: server name/count, hcloud
location/type/image/ssh key, allowed SSH CIDRs, ansible user/playbook).

Each node is a Linux host with Docker installed and VPN configured ON THE HOST
(full tunnel) — arranged by support/terraform + support/ansible or manually. Start flow:
0. preflight every node before touching anything: SSH (non-interactive
   `BatchMode`/`ConnectTimeout`, honoring `~/.ssh/config`), `docker` binary and
   daemon (`docker info`), and that `remote_repo_dir` can be created/written.
   Per-node status is printed; if any node fails the fleet aborts before any
   sync/start/tunnel/master, so no partial state is left behind;
1. sync this repository to every node over SSH (`tar` over ssh);
2. run `./g4sp4rz1nh0-docker <args> -l` on each node (local stack behind the
   node's host VPN);
3. open SSH local tunnels (`ssh -N -L`) to each node's 127.0.0.1:63535/63536
   (node 1 -> 64535/64635, node 2 -> 64536/64636, ...);
4. start a local HAProxy master container (`--remote-master`) fronting all
   tunnel endpoints and print its summary.

The operator gets the same entry points as local mode: SOCKS
`127.0.0.1:63535`, HTTP `127.0.0.1:63536`, stats
`http://127.0.0.1:63537/g4sp4rz1nh0_tor_status`. On Linux the SSH tunnels bind
on the Docker bridge gateway IP (used as master upstream); on macOS/Docker
Desktop they bind 127.0.0.1 and the master uses `host.docker.internal`.

VPN is NOT part of the g4sp4rz1nh0 runtime: the VPN client (installed on the
host by ansible or by you) and the host-level kill switch stay outside the
container. Verify the exit IP/DNS before each engagement.

# TOR opsec + speed defaults

All values live in `conf.d/g4sp4rz1nh0_tor.conf` and are rendered per
instance by `sources/torrc.sh`. The shipped defaults balance traffic-analysis resistance
with responsive circuits; the container image ships TOR 0.4.9.x.

Circuit lifecycle (rotation vs latency):
- `NewCircuitPeriod 30`: consider a fresh circuit every 30s.
- `MaxCircuitDirtiness 60`, jittered `random_int 30 60` per instance: a stream
  never reuses a circuit older than ~1 min while new circuits keep coming.
  Lower (15-30) = more anti-correlation rotation, more circuit builds and
  slower failures; Tor default 600 = longer-lived circuits, less noise.
- `CircuitsAvailableTimeout 120` (TOR randomizes 120-240): keeps one idle,
  pre-built circuit ready so a new stream does not wait for a build. Idle
  circuits carry no data, so this costs little opsec.
- `StrictNodes`: 1 by default and 0 in `-re speed` (TOR applies StrictNodes to
  ExcludeNodes; entry/exit country enforcement still depends on relay
  availability per country).

Adaptive timeouts (fail fast on slow circuits = speed):
- `CircuitBuildTimeout 60` + `LearnCircuitBuildTimeout 1`: TOR adapts the build
  timeout to the fastest circuits observed on this host.
- `CircuitStreamTimeout 20`: detaches a stalled stream from a slow circuit and
  retries on another one sooner than TOR's internal schedule; `SocksTimeout`
  is derived as `tor_circuit_stream_timeout + minimum_timeout` (= 35s).

Traffic-analysis protection (opsec):
- `ConnectionPadding auto` (negotiated with the guard) and
  `ReducedConnectionPadding 0` = full connection padding.
- Set `ConnectionPadding 0` / `ReducedConnectionPadding 1` only when raw
  throughput matters more than padding protection (e.g. bulk file transfer).

Guards and relay selection (opsec):
- `UseEntryGuards 1` + `NumEntryGuards 0`: TOR consensus decides the guard
  count (modern guard design) instead of pinning one guard.
- `UseGuardFraction auto`, `EnforceDistinctSubnets 1`, `UseMicrodescriptors
  auto`, `GeoIPExcludeUnknown 1` (unknown-country relays are excluded when
  country constraints are set).
- TOR defaults are kept (no override) for `LongLivedPorts`,
  `NumDirectoryGuards`, `GuardLifetime`, `CircuitPriorityHalflife`,
  `TrackHostExitsExpire` and `ConfluxEnabled auto` — consensus-tuned values
  beat stale hardcoded ones (the original project pinned older values here).

DNS-leak and local-leak protection (opsec):
- `SafeSocks 1` + `TestSocks 1` (SOCKS4 / SOCKS5 without remote DNS rejected),
  `ClientRejectInternalAddresses 1`, `AllowNonRFC953Hostnames 0`.
- IPv4 only: `ClientUseIPv4 1`, `ClientUseIPv6 0` (matches the IPv4-only
  host VPN/Docker egress; removes IPv6 side channels).
- `SafeLogging 1`, `TruncateLogFile 1`, `DisableDebuggerAttachment 1`,
  `NoExec 1`; `RejectPlaintextPorts` stays empty on purpose (black-box
  pentest targets commonly listen on plaintext ports such as 80).
  `WarnPlaintextPorts` still warns about plaintext-port use in the TOR log.

Concurrency / throughput (speed):
- `MaxClientCircuitsPending 1024`, `KeepalivePeriod 30` (keeps idle
  circuits/connections warm behind NAT), `ConfluxClientUX latency`
  (TOR >= 0.4.8; empty string omits the directive for older TOR or TOR's
  default `throughput`). `OptimisticData` is always on in modern TOR (the
  directive is obsolete/skipped on 0.4.9, so the template no longer emits
  it), and the old `ClientBootstrapConsensus*Schedule` overrides were dropped
  — TOR's current bootstrap defaults are already aggressive (initial delays
  6s/0s/0s) and the schedule variants are deprecated.
- HAProxy/Privoxy timeouts derive from `minimum_timeout` (15s),
  `tor_circuit_stream_timeout` (20s) and `haproxy_master_client_timeout`
  (60s), so slow circuits are dropped before the client hangs. `retries` is
  10 (was 1000): the TCP SOCKS backend and the HTTP backend only retry
  connection failures, and `http-request disable-l7-retry if METH_POST` stops
  HAProxy from replaying POST requests across instances (no duplicated
  exploits/requests on the target). Health checks use separate rise/interval
  values for SOCKS (layer4, rise 10 at 2s) and Privoxy HTTP (layer7, rise 3
  at 12s).
- TOR logs a `[warn]` about excluding relays from all positions when country
  enforcement (StrictNodes + ExcludeNodes) is active — that is expected in
  this tool's design.

Trading speed for more opsec (or the opposite):
- More rotation: `tor_max_circuit_dirtiness="15"`, `tor_new_circuit_period="20"`.
- More throughput: `tor_connection_padding="0"`,
  `tor_reduced_connection_padding="1"`, `tor_conflux_client_ux="throughput"`,
  `tor_max_circuit_dirtiness="120"`.
- Validate a generated torrc after editing with:
  `docker run --rm --entrypoint bash -v /tmp/g4sp4rz1nh0:/tmp/g4sp4rz1nh0 g4sp4rz1nh0:latest -c 'tor --verify-config -f /tmp/g4sp4rz1nh0/tor/tor1/tor_1.cfg'`.

# References

https://gitlab.torproject.org/legacy/trac/-/wikis/doc/TorPlusVPN</br>
