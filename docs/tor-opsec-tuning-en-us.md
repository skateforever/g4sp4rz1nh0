# TOR, relay modes, tuning and bridges — g4sp4rz1nh0

Supporting document on how g4sp4rz1nh0 uses TOR, what each relay mode does, what the default tuning prioritizes (opsec + speed), how optional bridges work, and which limits you must accept.

> **Warning:** TOR is not magic; non-TOR traffic (external proxies, DNS leaks, traffic outside the proxy) breaks anonymity. Use only against authorized targets and verify egress IP/DNS before every engagement.

## 1. Relay modes (`-re|--relay-enforcing`)

| Mode | EntryNodes | ExitNodes | Note |
|---|---|---|---|
| `entry` | chosen country | another country from `exit_countries` (round-robin) | entry country fixed; exit varies |
| `exit` | another country from `entry_countries` (round-robin) | chosen country | usual mode to force exit country |
| `speed` | same country | same country | faster, weaker anonymity; `StrictNodes 0`; HAProxy leastconn/http-reuse safe |
| `none` | `accepted_countries` pool | `accepted_countries` pool | no enforced country; blacklist still excluded |

Country lists `entry_countries`, `exit_countries`, `accepted_countries`, `blacklist_countries` live in `conf.d/g4sp4rz1nh0_tor.conf` using `{CC}` format. `my_country_list="RANDOM"` picks countries from the mode pool; it can also be an explicit list `{US},{DE}`.

`-p|--paranoid` enables country rotation: each instance gets a random lifetime between `keep_same_country_for_at_least` (default 170) and `change_country_interval` (default 200), one instance at a time; it only runs with `my_country_list="RANDOM"`, more than 5 countries in use, and mode other than `none`. The watchdog uses per-country DataDirectory cache (`tor_country_datadir_cache="yes"`) and stops the old instance with TERM->KILL before starting the new one.

## 2. Default tuning (opsec + speed)

Values rendered by `sources/torrc.sh` live in `g4sp4rz1nh0_tor.conf` and aim for responsive circuits without dropping padding/leak protection:

| Group | Main directives | Why |
|---|---|---|
| Circuit lifecycle | `NewCircuitPeriod 30`, `MaxCircuitDirtiness 60` jittered `30..60`, `CircuitsAvailableTimeout 120` | frequent circuit renewal (~1 min) and one pre-built circuit ready |
| Adaptive timeouts | `CircuitBuildTimeout 60`, `LearnCircuitBuildTimeout 1`, `CircuitStreamTimeout 20`, derived `SocksTimeout` | fail fast on slow circuits; `SocksTimeout = circuit_stream_timeout + minimum_timeout` (default 35s) |
| Padding | `ConnectionPadding auto`, `ReducedConnectionPadding 0` | full negotiated padding (better traffic-analysis resistance) |
| Guards/countries | `UseEntryGuards 1`, `NumEntryGuards 0`, `GeoIPExcludeUnknown 1`, `StrictNodes` 1 (0 in speed) | guard count from consensus; exclude unknown/blacklisted countries |
| DNS/leak | `SafeSocks 1`, `TestSocks 1`, `AllowNonRFC953Hostnames 0`, `ClientRejectInternalAddresses 1` | prevents DNS/internal leaks outside TOR |
| Concurrency | `MaxClientCircuitsPending 1024`, `ConfluxClientUX latency` | more simultaneous streams and latency UX (Tor >= 0.4.8) |
| IPv4 | `ClientUseIPv4 1`, `ClientUseIPv6 0` | simpler and avoids IPv6 connectivity surprises |

`RejectPlaintextPorts` stays empty on purpose: black-box pentest targets commonly listen on plaintext ports (80 etc.); `WarnPlaintextPorts` still logs warnings. `tor_https_proxy`/`tor_https_proxy_auth` chain OR traffic through another proxy/VPS (layered SPLITTER NETWORK). Tuning is a trade-off: lower `MaxCircuitDirtiness` = more rotation and builds; `ConnectionPadding 0` = more throughput, less resistance to traffic analysis.

## 3. DNS LB and ports

dnsdist (`dns_lb_enabled="yes"`) listens on `dns_lb_listen_addr:dns_lb_port` (default internal `127.0.0.1:5353`; in Docker the wrapper publishes `dns_lb_host_port=15353` -> `5353` UDP/TCP) and load-balances queries across each TOR instance DNSPort (`start_dns_port=5299`, first instance usually 5300). It uses TOR-DNS health checks with `checkName` derived from `haproxy_health_check_host`. Test with `dig @127.0.0.1 -p 15353 example.com` on the host or `-p 5353` inside the runtime. `start_dnsdist` uses `--supervised` so the daemon does not exit on console EOF.

HAProxy ports: `haproxy_master_socks_port` (63535), `haproxy_master_proxy_port` (63536), `haproxy_master_proxy_stat_port` (63537), URI `haproxy_master_proxy_stat_uri`. All are configurable and validated for collisions among themselves and DNS LB.

## 4. Bridges (restrictive networks)

Disabled by default (`tor_use_bridges="no"`). To enable:

```
tor_use_bridges="yes"
tor_bridges=(
    "obfs4 192.0.2.10:443 ABCD... cert=... iat-mode=0"
    "meek_lite 192.0.2.20:443 ABCD... url=https://meek-reflector.example/"
)
```

Rules: omit the `Bridge` keyword (renderer adds it); each item is a single line; validation-supported type (`obfs4`, `meek_lite`, `snowflake`, `webtunnel`); basic `<type> <host:port>` format (extra bridge parameters accepted); no duplicates; `tor_use_bridges="yes"` requires at least one entry. `sources/torrc.sh` emits `UseBridges 1` + one `Bridge` line per entry; with `no` the torrc is byte-identical to before. Validation lives in `validate_tor_bridges` (called from `check_execution.sh`, skipped in `-pm external`).

## 5. Limits and opsec

- VPN and firewall/kill switch stay on the host, outside the container; container egress uses the host default route.
- `speed` mode and `StrictNodes 0` weaken anonymity by design; `-pm external`/`both` with public proxies breaks opsec completely.
- Header spoofing (`haproxy_spoof_tor_browser_headers="yes"`) affects plaintext HTTP only; HTTPS CONNECT is untouched. `include_security_headers_in_http_response` defaults to `no` to preserve the target's real headers in pentest findings.
- `redact_stats_password="yes"` redacts the stats password in logs/status; the real password stays in `.control_password` for HAProxy auth and NEWNYM/rotation helpers.
- Bridges require real testing on a restrictive network and `tor --verify-config` with the TOR binary; see pending items in `docs/TODO.md`.

## 6. Useful commands

```
./g4sp4rz1nh0-docker -i 2 -c 15 -re exit -l
./g4sp4rz1nh0-docker -i 2 -c 5 -re speed -l -p
./g4sp4rz1nh0-docker --status
./g4sp4rz1nh0-docker --shutdown
dig @127.0.0.1 -p 15353 example.com
curl -x http://127.0.0.1:63536 https://check.torproject.org/api/ip
```

> **Warning:** verify egress IP and DNS before every engagement; never use the tool against targets without explicit authorization.
