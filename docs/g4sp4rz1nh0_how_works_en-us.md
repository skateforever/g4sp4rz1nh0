# Usage manual — g4sp4rz1nh0

## 1. What g4sp4rz1nh0 is and its offensive focus

`g4sp4rz1nh0` is a fork of Splitter (https://github.com/renergr1nch/splitter) reorganized with the same layout convention as the `collector` project. It provides a proxy mesh for black-box tests: TOR instances with configurable country selection and relay modes, a master HAProxy with HTTP/SOCKS5 frontends, one Privoxy per TOR instance, dnsdist DNS load balancing, a generated `proxychains.conf`, and an optional validated external-proxy pool (isolated or parallel to TOR).

The offensive focus is leaving the host from a controlled, disposable origin during an engagement: the VPN stays on the host (outside the runtime), the Docker container egresses through the host default route, and all client traffic goes through endpoints published on `127.0.0.1` by default. The tool also supports a remote fleet of VPSs provisioned with Terraform/Ansible, each node running the same project behind the node's host VPN.

> **Warning:** g4sp4rz1nh0 generates traffic and can break opsec if used carelessly. Free public proxies can log, inject or modify traffic. Use it only against targets you are explicitly authorized to test, and read the opsec sections below.

## 2. Repository tree

```
g4sp4rz1nh0/
├── g4sp4rz1nh0                 entry script: CLI, validation, local orchestration
├── g4sp4rz1nh0-docker          host wrapper: local Docker, -r fleet, --provision, --shutdown/--status
├── Dockerfile                  debian:bookworm-slim + tor/privoxy/haproxy/dnsdist/curl/expect/proxychains4
├── README.md                   day-to-day usage documentation
│
├── docs/                       extended documentation (everything except README.md)
│   ├── g4sp4rz1nh0_how_works_en-us.md      this manual
│   ├── g4sp4rz1nh0_how_works_pt-br.md      Portuguese mirror
│   ├── SEQUENCE-DIAGRAM-en-us.md           architecture, diagrams and integration guide
│   ├── CONTRIBUTING-en-us.md               collaboration guide and review checklist
│   ├── external-proxies-opsec-en-us.md     external proxies, validation and opsec
│   ├── tor-opsec-tuning-en-us.md           TOR, relay modes, tuning and bridges
│   ├── TODO.md                             backlog and points of attention (pt-BR)
│   ├── index.html                          navigable PT-BR/EN-US index
│   ├── assets/style.css                    shared style (no JavaScript)
│   └── tools/md_to_html.py                 Markdown → HTML converter used in this folder
│
├── conf.d/                     configuration split by function (7 .conf files)
│   ├── g4sp4rz1nh0_core.conf            colours/dates/user/defaults, runtime root, client path, password redaction, Docker wrapper
│   ├── g4sp4rz1nh0_remote.conf          remote fleet + provisioning (Terraform/Ansible)
│   ├── g4sp4rz1nh0_haproxy.conf         HTTP/SOCKS/stats ports, health checks, header controls
│   ├── g4sp4rz1nh0_privoxy.conf         Privoxy instances
│   ├── g4sp4rz1nh0_dns.conf             dnsdist DNS load balancer
│   ├── g4sp4rz1nh0_tor.conf             countries, TOR base, bootstrap, bridges, torrc tuning
│   └── g4sp4rz1nh0_external_proxies.conf external pool, validation, cache
│
├── functions/                  tool logic
│   ├── utils.sh                banner, reset_vars, config loader, central validation, port/randomness helpers, secrets
│   ├── message.sh              message_info / message_ok / message_error
│   ├── usage.sh                collector-style help
│   ├── menu.sh                 CLI option registry + parser
│   ├── check_binaries.sh       dependency check
│   ├── check_execution.sh      required parameters + conflicts + bridge validation
│   ├── check_structure.sh      runtime tree creation under /tmp/g4sp4rz1nh0
│   ├── haproxy.sh              HAProxy config and lifecycle
│   ├── tor.sh                  TOR instances, relay selection, NEWNYM, bootstrap
│   ├── privoxy.sh              Privoxy instances (HTTP -> TOR SOCKS5)
│   ├── dns.sh                  dnsdist (DNS load balancer)
│   ├── watchdog.sh             -p|--paranoid country rotation
│   ├── external_proxies.sh     remote sources, validation, cache and external proxies
│   ├── remote.sh               remote fleet master HAProxy
│   └── run.sh                  orchestration, summary, hold, tracked-PID stop
│
├── sources/                    config bodies rendered per component
│   ├── torrc.sh                per-instance torrc
│   ├── privoxy.sh              per-instance Privoxy config
│   ├── haproxy.sh              master HAProxy, health checks, headers
│   ├── tor_expect.sh           ControlPort NEWNYM expect script
│   └── dnsdist.sh              dnsdist policy + DNSPort servers
│
├── support/
│   ├── templates/              7 g4sp4rz1nh0_*.conf.example + proxies.txt.example + README
│   ├── terraform/              Hetzner Cloud VPS creation (hcloud)
│   ├── ansible/                node prep: Docker + host VPN + optional kill switch
│   ├── proxies/                gitignored: local/validated lists
│   └── user.js                 Firefox hardening (arkenfox-based)
│
├── tests/                      pure-bash suite (bash 3.2/Linux)
│   ├── lib.sh                  assertions and temporary helpers
│   ├── run_tests.sh            runner
│   ├── test_cli.sh             --help, CLI errors
│   ├── test_config.sh          loader, preflight, template parity, bash -n
│   └── test_external_proxies.sh normalization, source parser, HTML/JSON/CSV
│
└── .github/workflows/ci.yml    bash -n + shellcheck + tests
```

## 3. Entry points and the host/container boundary

There are two entry points and two execution modes:

- `./g4sp4rz1nh0`: the entry script. Runs inside the container (when invoked by the wrapper with `--hold`) or directly on the host for local/validation runs.
- `./g4sp4rz1nh0-docker`: the host wrapper. Runs config preflight, builds the image when needed, starts `docker run -d --read-only --tmpfs /tmp ... --hold <args>`, follows the summary output, and copies the validated proxy list back to the host.

The wrapper publishes HAProxy and DNS LB ports on `g4sp4rz1nh0_docker_host_address` (default `127.0.0.1`) and passes `HAPROXY_LISTEN_ADDR=0.0.0.0` into the container. TOR, Privoxy and dnsdist keep their loopback/internal bindings. The VPN never enters the container: container egress follows the host default route.

## 4. Execution flow

1. **Wrapper (host)** — `check_config_files` alerts when a `conf.d/g4sp4rz1nh0_*.conf` file is missing and prints the manual template `cp` command; `source_g4sp4rz1nh0_config` loads the 7 files in the declared order; `validate_g4sp4rz1nh0_config` validates ports, numbers, countries, booleans, URLs and newer fields; environment overrides are applied.
2. **Container** — the entry script performs the same config load/validation, checks binaries and parameters, and creates the runtime tree under `/tmp/g4sp4rz1nh0` (root plus `tor`, `privoxy`, `haproxy`, `dnsdist.conf`, `pids/`).
3. **Secret preparation** — generates the TOR control password (stored in `.control_password`, hashed into torrcs and used for HAProxy stats auth); by default it is redacted from summaries/status/logs.
4. **External validation (when `proxy_mode=external|both`)** — loads local `external_proxies_file`/`-pl` and remote `external_proxy_sources`, extracts/dedupes candidates (round-robin across sources; `external_proxy_max_candidates` cap), probes with `curl`, and writes `/tmp/g4sp4rz1nh0/proxies_validated.txt` plus host copy `support/proxies/validated.txt`. With `external_proxy_reuse_validated="yes"` startup may reuse a fresh validated list within TTL; `--validate-proxies` always revalidates.
5. **TOR** — when enabled, allocates countries/SocksPort/ControlPort/DNSPort, writes torrcs (including bridges when `tor_use_bridges="yes"`), starts instances in the background, starts dnsdist (`--supervised`) and the `--renew-circuits` / `--status-loop` helpers.
6. **External proxies** — when enabled, starts one Privoxy per validated external proxy (HTTP via `forward`, SOCKS5/auth via `forward-socks5`), adds no-auth SOCKS5 proxies directly to the HAProxy SOCKS backend, and configures the external HTTP backend (with its own health check when `haproxy_health_check_url_external` is set).
7. **HAProxy** — renders the master config, appends backends/servers in append-only order (TOR -> external SOCKS -> TOR Privoxy -> external Privoxy), starts HAProxy, and prints endpoints/credentials (password redacted by default).
8. **Client helpers** — writes `/tmp/g4sp4rz1nh0/proxychains.conf`, installs `~/.proxychains/proxychains.conf` when writable, and configures proxy env vars in `~/.bashrc` when not a read-only container.
9. **Hold and shutdown** — `--hold` keeps the container in foreground; SIGTERM/SIGINT or `--shutdown`/`--kill` terminate only tracked PIDs (TERM, wait ~2s, then KILL) and remove the runtime tree.

## 5. Configuration (conf.d)

Configuration is split by function and loaded through `g4sp4rz1nh0_config_files` in `functions/utils.sh`. Every file has a matching `support/templates/<file>.example`; copying into `conf.d/` is manual (preflight only alerts and prints the `cp` command).

| File | Responsibility |
|---|---|
| `g4sp4rz1nh0_core.conf` | colours/dates/user/defaults, runtime root, `proxychains_file`, `redact_stats_password`, Docker wrapper settings |
| `g4sp4rz1nh0_remote.conf` | `remote_nodes`, SSH, remote dir, tunnel base ports, master container, `provision_*` |
| `g4sp4rz1nh0_haproxy.conf` | HAProxy paths/ports, stats URI/ports, TOR/external health checks, timeouts, balancing/http-reuse, UA/header controls |
| `g4sp4rz1nh0_privoxy.conf` | Privoxy path, directory, listen address and base port |
| `g4sp4rz1nh0_dns.conf` | `dns_lb_*` (internal/host/advertise ports, policy, timeouts, qps), `start_dns_port` |
| `g4sp4rz1nh0_tor.conf` | country lists, rotation, bootstrap readiness, TOR ports/base, bridges, DataDirectory cache, leak protection, torrc tuning directives |
| `g4sp4rz1nh0_external_proxies.conf` | `proxy_mode`, local file, remote sources, validation, candidate/active caps, external Privoxy ports, cache/TTL |

Central validation (`validate_g4sp4rz1nh0_config`) checks ports 1-65535 and collisions among SOCKS/HTTP/stats/DNS, integer ranges for timeouts/limits, `{CC}` country lists, `proxy_mode`, booleans, http(s) URLs, source entries, and the newer cache/external health/bridges fields.

## 6. Proxy modes and external pool

- `-pm tor` (default): TOR instances only.
- `-pm external`: no TOR, no dnsdist, no rotation; only validated external proxies.
- `-pm both`: TOR + external proxies in the same master HAProxy.

External pool inputs: `external_proxies_file` (local file, default `support/proxies/proxies.txt`), `-pl|--proxy-list <file>` (overrides the local file), and `external_proxy_sources` (list of remote list-site URLs and/or local files). Each source entry accepts `http|<url>` or `socks5|<url>` to tag bare `host:port` lines with the protocol; unprefixed URLs default bare lines to `http://`. The parser accepts plain text, embedded proxy URLs/credentials, simple JSON/CSV, and HTML tables (`<td>IP</td><td>PORT</td>`). The shipped config already includes public endpoints (TheSpeedX, monosans, proxy-list.download); edit or clear it according to your opsec policy.

Validation: `external_proxy_validation_url` with `attempts`, `required_success`, `timeout`, `workers`, `max_latency_ms`; `external_proxy_max_candidates` caps deduped candidates (default 200; 0 = unlimited); `external_proxy_max_active` caps how many proxies enter HAProxy (default 50). Outputs: `/tmp/g4sp4rz1nh0/proxies_validated.txt` (runtime), `support/proxies/validated.txt` (persistent host copy), `/tmp/g4sp4rz1nh0/proxies_candidates.txt` (intermediate). `--validate-proxies` runs validation only and forces fresh probes; `-pm external/both` reuse cache only when `external_proxy_reuse_validated="yes"` and within TTL.

> **Warning:** public external proxies can log, inject, or modify traffic. Reachability/latency checks do not attest integrity, anonymity, or absence of MITM.

## 7. TOR: relay modes, rotation, tuning and bridges

Relay modes (`-re|--relay-enforcing`): `entry` (country as EntryNodes, another as ExitNodes in round-robin), `exit` (country as ExitNodes, another as EntryNodes), `speed` (same country for entry/exit, leastconn/safe, `StrictNodes 0`), and `none` (no enforced country; uses `accepted_countries`, blacklist still excluded).

`-p|--paranoid` enables country rotation: each instance gets a random lifetime between `keep_same_country_for_at_least` and `change_country_interval` (default 170-200s), one instance at a time; it only runs when `my_country_list="RANDOM"`, more than 5 countries are in use, and mode is not `none`.

TOR tuning lives in `g4sp4rz1nh0_tor.conf` (tuning section): `ConnectionPadding auto`, `ReducedConnectionPadding 0`, `NumEntryGuards 0`, `CircuitsAvailableTimeout 120`, `MaxCircuitDirtiness 60` with jitter, `NewCircuitPeriod 30`, `LearnCircuitBuildTimeout 1`, `CircuitBuildTimeout 60`, `CircuitStreamTimeout 20`, derived `SocksTimeout` (`circuit_stream_timeout + minimum_timeout`), `MaxClientCircuitsPending 1024`, SafeSocks/TestSocks/ClientRejectInternalAddresses 1, IPv4-only, and `ConfluxClientUX latency`.

Optional bridges: `tor_use_bridges="no"` (default) or `"yes"` plus `tor_bridges=("obfs4 <host:port> <fingerprint> cert=... iat-mode=0" ...)`, without the `Bridge` keyword; when enabled each torrc receives `UseBridges 1` and one `Bridge` line per entry. Validation supports basic `<type> <host:port>` formats for `obfs4`, `meek_lite`, `snowflake`, and `webtunnel`.

## 8. Ports, endpoints, DNS LB and client helpers

| Endpoint | Default | Variable |
|---|---|---|
| SOCKS5 | `127.0.0.1:63535` | `haproxy_master_socks_port` |
| HTTP | `127.0.0.1:63536` | `haproxy_master_proxy_port` |
| Stats | `http://127.0.0.1:63537/g4sp4rz1nh0_tor_status` | `haproxy_master_proxy_stat_port` / `haproxy_master_proxy_stat_uri` |
| DNS LB (container/internal) | `5353` | `dns_lb_port` |
| DNS LB (Docker host) | `127.0.0.1:15353` | `dns_lb_host_port` |
| DNS LB (advertised) | empty = host port or internal | `dns_lb_advertise_port` |

All ports are configurable; wrapper, templates and summaries read the variables. In `-pm both`, when `haproxy_health_check_url_external` differs from `haproxy_health_check_url`, external proxies go to a separate backend and the HTTP frontend splits traffic proportionally; otherwise they share the TOR backend.

Client helpers: `proxychains.conf` is generated at `/tmp/g4sp4rz1nh0/proxychains.conf` and installed to `~/.proxychains/proxychains.conf` when writable; `host_proxychains_type` chooses `http` or `socks5`. The wrapper also prints `http_proxy`/`https_proxy`/`all_proxy` snippets for collector/other tools.

## 9. Lifecycle, PIDs and remote fleet

Shutdown no longer uses a broad `pkill`: each component registers a PID/pidfile under `/tmp/g4sp4rz1nh0/pids/` or its own pidfile (HAProxy, Privoxy, tor, dnsdist, renewal/rotation/status helpers). `stop_g4sp4rz1nh0` collects tracked PIDs, sends `TERM`, waits ~2s, escalates to `KILL` only for survivors, then removes the runtime tree. The container runs with `--init`, `--read-only`, `--tmpfs /tmp`, `--cap-drop ALL`, and `no-new-privileges`.

Remote fleet (`./g4sp4rz1nh0-docker -r ...`): before syncing/starting, `remote_preflight` checks SSH, Docker/daemon, and write access to `remote_repo_dir` on every `remote_nodes` entry; it aborts without partial state if any node fails. Sync uses tar over SSH; each node runs in local mode behind its host VPN; local SSH tunnels are opened on base ports `64535`/`64635` and a local master HAProxy (`--remote-master`) balances upstreams. Provisioning: `--provision plan|apply|output|configure|destroy` uses `support/terraform/` (Hetzner Cloud, `HCLOUD_TOKEN`) and `support/ansible/` (Docker + host VPN + optional kill switch). The VPN never enters the tool runtime.

## 10. Secrets and opsec

- `redact_stats_password="yes"` (default) redacts the stats password in summary, `--status`/`--status-loop`, `access.log`, and container logs; reveal it with `redact_stats_password="no"` in `g4sp4rz1nh0_core.conf` or `G4SP4RZ1NH0_SHOW_SECRETS=yes` in the environment (HAProxy auth still uses the real password in `.control_password`).
- `support/proxies/` is gitignored (lists may contain credentials); never commit `HCLOUD_TOKEN` or VPN configs.
- VPN and host firewall/kill switch stay on the host, outside g4sp4rz1nh0.
- `-re speed` weakens anonymity by design (same country, `StrictNodes 0`); public external proxies break opsec/anonymity.
- Header spoofing (`haproxy_spoof_tor_browser_headers="yes"`) only affects plaintext HTTP; `include_security_headers_in_http_response="no"` by default to preserve the target's real headers for pentest findings.

## 11. Tests and CI

```
/bin/bash tests/run_tests.sh       # 29 tests (config loader/preflight, CLI, external parser/HTML)
bash -n g4sp4rz1nh0 g4sp4rz1nh0-docker functions/*.sh sources/*.sh conf.d/*.conf
shellcheck --shell=bash --severity=error g4sp4rz1nh0 g4sp4rz1nh0-docker functions/*.sh sources/*.sh tests/*.sh
```

`.github/workflows/ci.yml` runs `bash -n`, shellcheck (errors for production, warnings for tests with exclusions), and the suite on `ubuntu-latest`. Tests use `mktemp` and stubs; they do not need Docker and never touch the real `/tmp/g4sp4rz1nh0`.

## 12. Quick command reference

```
./g4sp4rz1nh0-docker -i 2 -c 15 -re exit -l       # local TOR-only (auto-builds image if missing)
./g4sp4rz1nh0-docker -i 2 -c 5  -re speed -l -p   # TOR with country rotation
./g4sp4rz1nh0-docker --validate-proxies           # fetch sources + validate without starting the stack
./g4sp4rz1nh0-docker -pm external -l              # validated external proxies only
./g4sp4rz1nh0-docker -i 2 -c 5 -re exit -l -pm both
./g4sp4rz1nh0-docker --shutdown                   # SIGTERM + tracked PID cleanup
./g4sp4rz1nh0-docker --status
./g4sp4rz1nh0-docker --logs
./g4sp4rz1nh0-docker -r -i 2 -c 5 -re exit        # remote fleet + tunnels + local master
./g4sp4rz1nh0-docker --provision plan|apply|output|configure|destroy
```

## 13. More details

For every variable and configuration example, see `conf.d/g4sp4rz1nh0_*.conf` and `support/templates/`. For architecture and extending components, see [`docs/SEQUENCE-DIAGRAM-en-us.md`](SEQUENCE-DIAGRAM-en-us.md) and [`docs/CONTRIBUTING-en-us.md`](CONTRIBUTING-en-us.md). For external proxy risk and TOR tuning, see [`docs/external-proxies-opsec-en-us.md`](external-proxies-opsec-en-us.md) and [`docs/tor-opsec-tuning-en-us.md`](tor-opsec-tuning-en-us.md).

> **Warning:** g4sp4rz1nh0 generates traffic and changes egress routes. Use it only against targets you are explicitly authorized to test.
