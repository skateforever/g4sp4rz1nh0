# g4sp4rz1nh0 — architecture, sequence diagrams & integration guide

This document has two jobs:

1. **Explain how g4sp4rz1nh0 runs** — the host/container boundary, components (wrapper, entry, TOR, Privoxy, dnsdist, HAProxy, external validation, helpers), and the full call sequence from `g4sp4rz1nh0-docker -i 2 -c 5 -re exit -l` to traffic leaving through the proxies.
2. **Explain how to extend g4sp4rz1nh0** — the configuration, CLI, component, lifecycle, and test contracts a new feature must follow to integrate without breaking the rest.

Everything here is derived from the current code (`g4sp4rz1nh0`, `g4sp4rz1nh0-docker`, `functions/*.sh`, `sources/*.sh`, `conf.d/*.conf`, `tests/`), not just README examples. A browser-friendly HTML version is generated from this Markdown at [`sequence-diagram-en-us.html`](sequence-diagram-en-us.html); the Portuguese mirror is [`SEQUENCE-DIAGRAM-pt-br.md`](SEQUENCE-DIAGRAM-pt-br.md) / [`sequence-diagram-pt-br.html`](sequence-diagram-pt-br.html).

## Table of contents

**Part A — Using g4sp4rz1nh0**
- [1. Participants and boundaries](#1-participants-and-boundaries)
- [2. TOR-only startup](#2-tor-only-startup)
- [3. Validation and startup with external proxies (`external`/`both`)](#3-validation-and-startup-with-external-proxies-externalboth)
- [4. Client request path](#4-client-request-path)
- [5. Circuit/country rotation and health checks](#5-circuitcountry-rotation-and-health-checks)
- [6. Lifecycle, PIDs and shutdown](#6-lifecycle-pids-and-shutdown)
- [7. Remote fleet and provisioning](#7-remote-fleet-and-provisioning)

**Part B — Integrating a new feature**
- [8. Extension points overview](#8-extension-points-overview)
- [9. Configuration and template contract](#9-configuration-and-template-contract)
- [10. CLI and validation contract](#10-cli-and-validation-contract)
- [11. Component/source and lifecycle contract](#11-componentsource-and-lifecycle-contract)
- [12. Tests, docs and review contract](#12-tests-docs-and-review-contract)
- [13. Integration checklist — TOR bridges example](#13-integration-checklist--tor-bridges-example)

## 1. Participants and boundaries

- **Operator** — runs `./g4sp4rz1nh0-docker` on the host.
- **Wrapper (`g4sp4rz1nh0-docker`)** — reads the same `conf.d/g4sp4rz1nh0_*.conf` as the entry, validates, builds the image if needed, starts/stops the container, provisions the fleet, writes `~/.proxychains/proxychains.conf`, copies `support/proxies/validated.txt`, and runs the remote preflight.
- **Docker container** — `--read-only`, `--tmpfs /tmp:...`, `--cap-drop ALL`, `--security-opt no-new-privileges`, non-root (uid 1000). Runtime tree at `/tmp/g4sp4rz1nh0`.
- **Entry (`g4sp4rz1nh0`)** — validates config/params/binaries, prepares secrets, starts TOR/Privoxy/dnsdist/HAProxy, prints the summary, holds with `--hold`, and stops through tracked PIDs.
- **Components** — `tor` (one instance per country/instance), `privoxy` (HTTP -> TOR SOCKS, plus one per external proxy), `dnsdist` (DNS LB), `haproxy` (SOCKS/HTTP/stats frontends), helpers `--renew-circuits`, `--country-rotation`, `--status-loop`.
- **Host** — VPN and firewall stay on the host; the container egresses via the host default route.
- **Remote fleet (optional)** — Linux nodes with Docker + host VPN; the wrapper syncs the repo with tar/SSH, opens local SSH tunnels, and starts a local master HAProxy (`--remote-master`).

## 2. TOR-only startup

```mermaid
sequenceDiagram
    autonumber
    actor U as Operator
    participant W as g4sp4rz1nh0-docker (host)
    participant C as Container g4sp4rz1nh0
    participant E as Entry g4sp4rz1nh0
    participant T as TOR instances
    participant P as Privoxy instances
    participant D as dnsdist
    participant H as HAProxy master
    U->>W: ./g4sp4rz1nh0-docker -i 2 -c 5 -re exit -l
    W->>W: check_config_files + source_g4sp4rz1nh0_config
    W->>W: validate_g4sp4rz1nh0_config + env overrides
    W->>W: ensure_image (build when missing)
    W->>C: docker run -d --read-only --tmpfs /tmp ... --hold -i 2 -c 5 ...
    C->>E: entry runs
    E->>E: config loader + validation + check_binaries + check_execution
    E->>E: create_directory_structure /tmp/g4sp4rz1nh0
    E->>E: prepare_runtime_secrets (.control_password)
    E->>E: choose countries / allocate ports
    E->>T: start tor -f tor_<N>.cfg (background, PidFile)
    E->>D: create_dnsdist_config + start dnsdist --supervised
    E->>E: start --renew-circuits and --status-loop (registered PIDs)
    E->>P: start privoxy_<N>.cfg (HTTP -> TOR SocksPort)
    E->>H: create_haproxy_config + append backends/servers
    E->>H: start haproxy -f master.cfg -p pidfile
    E->>E: create proxychains/shell helpers
    E-->>C: summary + endpoints
    E->>T: wait Bootstrapped 100% (tor_ready_timeout)
    W-->>C: wait_for_summary + copy_validated_proxies_from_container (when applicable)
    W-->>U: summary + host-facing endpoints + proxychains
    E->>E: hold --hold (SIGTERM/SIGINT trap)
```

## 3. Validation and startup with external proxies (`external`/`both`)

```mermaid
sequenceDiagram
    autonumber
    actor U as Operator
    participant W as g4sp4rz1nh0-docker
    participant E as Entry g4sp4rz1nh0
    participant S as Remote sources (curl)
    participant V as Parallel curl validation
    participant H as HAProxy master
    participant X as External Privoxy
    U->>W: -pm external -l  OR  -i 2 -c 5 -re exit -l -pm both
    W->>E: start container with --hold and args
    E->>E: load local external_proxies_file/-pl
    E->>E: loop external_proxy_sources (http|/socks5| hints)
    E->>S: curl -fsSL --connect-timeout --max-time <url>
    S-->>E: plain text / JSON / CSV / HTML list
    E->>E: extract proxies, apply hint to bare lines, dedupe round-robin
    E->>E: apply external_proxy_max_candidates
    alt external_proxy_reuse_validated=yes and file fresh <= TTL
        E->>E: reuse proxies_validated.txt (or seed from host validated)
    else normal validation / --validate-proxies (force)
        E->>V: workers in batches, attempts x required_success
        V->>V: curl --proxy <proxy> external_proxy_validation_url
        V-->>E: results sorted by latency
        E->>E: write /tmp/g4sp4rz1nh0/proxies_validated.txt + host copy
    end
    alt 0 working proxies
        E-->>W: error and abort before starting any service
        W-->>U: exit 1
    else at least 1 working proxy
        E->>E: cap external_proxy_max_active
        E->>H: create_haproxy_config + SOCKS/HTTP backend
        E->>X: one Privoxy per external proxy (forward/forward-socks5)
        E->>H: append external servers + EXT_PRIVOXY_INSTANCES backend (when external URL differs)
        E->>H: start haproxy + summary
        E-->>W: published endpoints
        W->>W: copy_validated_proxies_from_container
        W-->>U: summary + proxychains
    end
```

Validation contract details:

- Each `external_proxy_sources[i]` is a URL/local file or `http|...` / `socks5|...`; the hint only applies to bare `host:port` lines.
- `--validate-proxies` calls `run_external_proxy_validation force` and always fetches/validates again.
- `external_proxy_max_candidates` caps total candidates after dedupe/round-robin (default 200; `0` = unlimited); `external_proxy_max_active` caps how many enter HAProxy (default 50).
- `external_proxies_validated_file` is runtime (`/tmp/g4sp4rz1nh0/proxies_validated.txt`); the persistent host copy is `external_proxies_host_validated_file` (`support/proxies/validated.txt`).

## 4. Client request path

```mermaid
sequenceDiagram
    autonumber
    actor Client as Client (curl/browser/collector)
    participant H as HAProxy master (63535/63536)
    participant TP as TOR backend
    participant PP as TOR Privoxy
    participant PX as External Privoxy
    participant SX as External SOCKS5 (no-auth)
    Client->>H: SOCKS5 127.0.0.1:63535
    alt TOR backend enabled
        H->>TP: SocksPort 127.0.0.1:<5000+N>
    else no-auth external SOCKS5 proxy
        H->>SX: validated host:port
    end
    Client->>H: HTTP proxy 127.0.0.1:63536
    alt TOR backend enabled
        H->>PP: Privoxy_<N> -> TOR SocksPort
    end
    alt External backend enabled
        H->>PX: Privoxy_ext_<N> -> external HTTP/SOCKS5
    end
    Note over H: TCP never replays payload, L7 retry disabled for POST
```

Health checks: TOR Privoxy backends use `haproxy_health_check_url` (must be `http://`); external proxies use `haproxy_health_check_url_external` when set (otherwise they inherit the TOR URL). SOCKS check is layer4 (`inter 2s`, `rise 10`); HTTP check is layer7 (`inter 12s`, `rise 3`).

## 5. Circuit/country rotation and health checks

```mermaid
sequenceDiagram
    autonumber
    participant E as Entry/tracked PIDs
    participant T as TOR instances
    participant Wd as watchdog (--country-rotation)
    participant Rn as renew (--renew-circuits)
    participant St as status-loop (--status-loop)
    E->>Rn: start infinite loop (registered PID)
    loop every ~10s per instance (random order)
        Rn->>T: expect ControlPort NEWNYM
    end
    E->>Wd: when -p and conditions hold
    loop random lifetime 170-200s
        Wd->>T: choose new country (random_int/random_line)
        Wd->>Wd: swap instance DataDirectory cache (when enabled)
        Wd->>T: TERM->KILL instance and restart with new torrc
    end
    E->>St: when status_show_interval > 0
    loop interval
        St->>St: show_runtime_status (password redacted by default)
    end
```

## 6. Lifecycle, PIDs and shutdown

```mermaid
sequenceDiagram
    autonumber
    participant U as Operator/Wrapper
    participant E as Entry --hold
    participant PIDs as Runtime PIDs/pidfiles
    participant K as Components
    U->>E: docker stop (SIGTERM) or --kill/--shutdown
    E->>E: trap SIGTERM/SIGINT -> stop_g4sp4rz1nh0
    E->>PIDs: collect_runtime_pids (pids/*.pid, haproxy/privoxy/tor pidfiles)
    E->>K: terminate_runtime_pids (TERM)
    E->>E: wait ~2s (20 x 0.1s)
    E->>K: KILL only surviving tracked PIDs
    E->>E: rm -rf /tmp/g4sp4rz1nh0
    W->>W: docker stop -> remove container (--shutdown)
```

There is no broad `pkill -9 -f /tmp/g4sp4rz1nh0` anymore: shutdown uses registered PIDs, avoiding killing unrelated processes. If a component has not written its pidfile before an immediate stop, it is not tracked (known limitation, see TODO).

## 7. Remote fleet and provisioning

```mermaid
sequenceDiagram
    autonumber
    actor U as Operator
    participant W as g4sp4rz1nh0-docker (host)
    participant N as Remote nodes (SSH)
    participant M as Local master HAProxy
    U->>W: ./g4sp4rz1nh0-docker -r -i 2 -c 5 -re exit
    W->>W: build_ssh_args (BatchMode=yes, ConnectTimeout=10)
    W->>N: remote_preflight per node (ssh docker info, mkdir -p, test -w)
    alt any node fails
        W-->>U: per-node report + abort before sync/tunnel/master
    else all OK
        W->>N: tar | ssh (repo sync)
        W->>N: ./g4sp4rz1nh0-docker <args> -l (local mode behind host VPN)
        W->>N: ssh -N -L tunnels (64535/64635 base per node)
        W->>M: docker run --remote-master (REMOTE_UPSTREAM_SOCKS/HTTP)
        W-->>U: summary + endpoints
    end
```

`--provision plan|apply|output|configure|destroy` runs `support/terraform/` (Hetzner Cloud, `HCLOUD_TOKEN`) and `support/ansible/` (Docker + host VPN + kill switch). `outputs.tf` prints `remote_nodes_hint` to paste into `conf.d/g4sp4rz1nh0_remote.conf`.

## 8. Extension points overview

| # | You are adding... | Must register in |
|---|---|---|
| ① | Configuration variable | `conf.d/g4sp4rz1nh0_<area>.conf` + `support/templates/<file>.example` + central validation when applicable |
| ② | CLI option | `functions/menu.sh` (arrays and parser) + `functions/usage.sh` + `functions/check_execution.sh` for conflicts/requirements |
| ③ | New component/service | `functions/<component>.sh` + `sources/<component>.sh` (when rendering config) + entry source list + `functions/run.sh` orchestration + PID/stop tracking |
| ④ | New mode/collector | `functions/run.sh` (orchestration) + conf + validation + summary/status + docs + tests |

## 9. Configuration and template contract

- Every new knob lives in **one** of the 7 `conf.d/g4sp4rz1nh0_*.conf` files, in the correct functional area; do not scatter variables across unrelated files.
- Every new variable must exist in the matching `.example` under `support/templates/`. `tests/test_config.sh::test_conf_files_match_templates()` requires byte-for-byte parity between `conf.d/X.conf` and `support/templates/X.conf.example`.
- Loading is centralized in `g4sp4rz1nh0_config_files` (`functions/utils.sh`) and `source_g4sp4rz1nh0_config`; do not add manual `source` calls in entry/wrapper.
- Template copying is manual (preflight only lists missing files and prints `cp`); never silently auto-copy templates.
- Derived values (HAProxy/Privoxy timeouts, health-check Host, etc.) are computed in `sources/`/`functions/`, not stored in conf.
- New fields should be covered by `validate_g4sp4rz1nh0_config` (port/range/enum/url/boolean) with clear errors that do not reject the default config.

## 10. CLI and validation contract

- Options and aliases live in `functions/menu.sh` flat arrays (`g4sp4rz1nh0_options`, `_*-modes`, `_*_types`) — no `declare -A`/`mapfile`, because the host is bash 3.2.
- Value-taking options must be added to `g4sp4rz1nh0_option_takes_value` and to the `menu()` `case`.
- `functions/usage.sh` must document the option in collector style (alignment, tabs, real `\033` colors, no heredoc inside `$(...)`).
- Required/conflict validation goes in `functions/check_execution.sh`; `-pm external` must keep relaxing `-i/-c/-re` where applicable.
- `--validate-proxies` and `-h|--help` must keep bypassing `check_binaries`.
- Any wrapper option must be reflected in `g4sp4rz1nh0-docker` and the `with-docker` help, without duplicating the help body.

## 11. Component/source and lifecycle contract

1. Create `functions/<name>.sh` with start/config/lifecycle and `sources/<name>.sh` when rendering config; add both to the entry source lists.
2. Register the background process as soon as it starts: `register_runtime_pid "<name>" "$!"` or its own pidfile under the runtime tree (HAProxy/Privoxy/TOR use pidfiles; dnsdist uses `pids/dnsdist.pid`).
3. `stop_g4sp4rz1nh0`/`collect_runtime_pids` must collect the component without a generic `pkill`; if using a daemon with pidfile, include it in the collector.
4. In `functions/run.sh`, place the step in the right order; HAProxy backends are append-only: TOR servers -> external SOCKS -> PRIVOXY backend -> TOR Privoxy servers -> external servers.
5. If the component writes config under the runtime tree, create directories in `create_directory_structure` (or use `mkdir -p` under `g4sp4rz1nh0_dir_temp_files`).
6. Update `summary`/`--status`/`--status-loop` when the component exposes endpoint/state; never print secrets without the redaction helpers.
7. Respect `proxy_mode` (`tor|external|both`) and the container's read-only/non-root environment.

## 12. Tests, docs and review contract

- Run `bash -n` on every changed file and `/bin/bash tests/run_tests.sh` (must stay 29+ passed).
- Tests must use `mktemp` and never touch the real `/tmp/g4sp4rz1nh0` or start Docker; PATH stubs are the standard for external binaries.
- Add tests under `tests/` rather than disposable manual checks; new `tests/test_*.sh` files with `test_*` functions are auto-discovered by the runner.
- Update `docs/` (manual, sequence diagram, TODO for pending items) and README when usage or contract changes.
- Never commit secrets (`HCLOUD_TOKEN`, `.control_password`, VPN configs, `support/proxies/`). Verify `redact_stats_password` and logs.
- Keep commits small and explain the changed contract; handoff must list files, tests, and caveats.

## 13. Integration checklist — TOR bridges example

- [x] Config: `tor_use_bridges` and `tor_bridges` in `conf.d/g4sp4rz1nh0_tor.conf` and its `.example`.
- [x] Render: `sources/torrc.sh` emits `UseBridges 1` + `Bridge` lines only when enabled.
- [x] Validation: `validate_tor_bridges` in `functions/tor.sh`, called from `check_execution.sh` (skipped in `-pm external`).
- [x] Docs/help: `functions/usage.sh`, README, `docs/tor-opsec-tuning-*.md`.
- [x] Tests: temporary harness with disabled torrc byte-identical and enabled bridges; real `tor --verify-config` still pending (see TODO).
- [ ] Real run with bridge in a restrictive network + bootstrap verification: pending field testing.
