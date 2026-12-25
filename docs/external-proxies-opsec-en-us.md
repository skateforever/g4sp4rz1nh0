# External proxies, validation and opsec — g4sp4rz1nh0

Supporting document for using the external pool with `-pm external` (isolated, replaces TOR) or `-pm both` (parallel to TOR), understanding where proxies come from, how they are validated, and the security limits.

> **Warning:** free/public proxies can log, inject, sell, or modify traffic. g4sp4rz1nh0 validation measures reachability and latency, not integrity, anonymity, real geolocation, or absence of MITM. Use them only in tests that explicitly require a non-TOR egress and with target authorization.

## 1. Where proxies come from

g4sp4rz1nh0 combines two candidate origins:

1. **Local file** — `external_proxies_file` (default `support/proxies/proxies.txt`, gitignored) or `-pl|--proxy-list <file>` (overrides the local file). One proxy per line: `http://[user:pass@]host:port`, `socks5://[user:pass@]host:port`, or `host:port` (bare = `http://`). Template: `support/templates/proxies.txt.example` (manual copy).
2. **Remote sources** — `external_proxy_sources=()` in `conf.d/g4sp4rz1nh0_external_proxies.conf`. Each entry is an `http(s)` URL fetched with `curl` at validation/start or a local file. The shipped conf includes public endpoints (TheSpeedX, monosans, proxy-list.download) for HTTP and SOCKS5; edit, replace, or clear it according to the sites you trust.

`external_proxy_sources` entry syntax:

- `https://site/list.txt` — bare `host:port` lines become `http://host:port`.
- `socks5|https://site/socks5-list.txt` — bare lines become `socks5://host:port`.
- `http|https://site/list.txt` — forces `http://` for bare lines.
- `/path/to/list.txt` or `socks5|/path/to/list.txt` — local file with the same convention.
- Explicit schemes in the content (`socks5://...`, `http://user:pass@...`) always win over the source hint.

The parser extracts proxies from plain text, embedded URLs/credentials, simple JSON/CSV, and HTML tables (`<td>IP</td><td>PORT</td>` after flattening tags). Local-file and source candidates are interleaved round-robin, deduped, and capped by `external_proxy_max_candidates` (default 200; `0` = unlimited) so thousands of probes are not launched at once.

## 2. Real validation before startup

The start flow (`-pm external`/`-pm both`) calls `run_external_proxy_validation` before starting any service. Standalone validation is `./g4sp4rz1nh0-docker --validate-proxies` (runs entry on the host) or `./g4sp4rz1nh0 --validate-proxies` (inside the container/local entry).

Main parameters:

| Variable | Default | Purpose |
|---|---|---|
| `external_proxy_validation_url` | `https://www.google.com/` | probe URL (http/https) |
| `external_proxy_validation_attempts` | `2` | attempts per proxy |
| `external_proxy_validation_required_success` | `2` | required HTTP 1xx-3xx successes |
| `external_proxy_validation_timeout` | `8` | per-attempt timeout in seconds |
| `external_proxy_validation_workers` | `10` | parallel probes per batch |
| `external_proxy_max_latency_ms` | `5000` | maximum average latency (0 disables) |
| `external_proxy_max_candidates` | `200` | candidate cap after dedupe (0 unlimited) |
| `external_proxy_max_active` | `50` | max proxies activated in HAProxy |
| `external_proxy_reuse_validated` | `no` | reuse validated list on start when `yes` |
| `external_proxy_validated_ttl` | `1800s` | max age of reused list (`0` = no expiry) |

`--validate-proxies` always revalidates (`force`). Startup reuses the list only with `external_proxy_reuse_validated="yes"` and within TTL; if the temp file disappeared it seeds from the host copy (`support/proxies/validated.txt`). If 0 proxies pass, startup aborts before starting HAProxy/Privoxy/TOR.

Outputs:

- `/tmp/g4sp4rz1nh0/proxies_candidates.txt` — normalized/deduped candidates (intermediate).
- `/tmp/g4sp4rz1nh0/proxies_validated.txt` — validated list sorted by latency (runtime; inside container it is tmpfs and disappears on stop).
- `support/proxies/validated.txt` — persistent host copy (`external_proxies_host_validated_file`); written by host `--validate-proxies` or pulled from the container by the wrapper after startup.

## 3. How proxies enter HAProxy/Privoxy

- External HTTP: one Privoxy per proxy (`forward / host:port`); with `user:pass@`, an actionsfile `privoxy_ext_<N>.action` injects `Proxy-Authorization: Basic <b64>` (chmod 600 file).
- External SOCKS5 with or without auth: one Privoxy per proxy using `forward-socks5 / [user:pass@]host:port .`; no-auth SOCKS5 is also added directly to the HAProxy SOCKS backend.
- If no usable SOCKS5 exists (HTTP-only or auth SOCKS5 only), the SOCKS frontend (`haproxy_master_socks_port`, default 63535) is omitted and only HTTP (`haproxy_master_proxy_port`, default 63536) starts; summary/status says so and host proxychains falls back to HTTP.
- `haproxy_health_check_url_external` (empty = inherit `haproxy_health_check_url`) defines the external HTTP proxies health check. If they can reach the test target but not the default check URL, point the external URL at something they can fetch; otherwise HAProxy marks them DOWN and returns 503.
- In `-pm both` with a distinct external URL, TOR Privoxy stays in `PRIVOXY_INSTANCES` while externals use `EXT_PRIVOXY_INSTANCES`; the HTTP frontend splits traffic proportionally via `rand(100)`.

## 4. Opsec and practical recommendations

- Treat free proxies as untrusted origins: they can log URLs/credentials, inject content over HTTP, and drop connections; HTTPS via CONNECT/Privoxy protects the payload if TLS is not intercepted, but metadata (destination, SNI/DNS if leaked) is still exposed to the proxy.
- Do not use `-pm external`/`-pm both` for sensitive operations or when strong anonymity is required; prefer TOR-only with an appropriate country/relay mode and host VPN.
- Validate with `--validate-proxies` before an engagement and keep cache TTL short if enabled; public proxies die within minutes.
- Keep the local list in `support/proxies/proxies.txt` (gitignored, credentials protected by local permissions) and never commit sources with private credentials.
- Validation only proves the proxy replied 1xx-3xx to the test URL within timeout/latency; it does not prove persistence, real geolocation, or absence of tampering. See `docs/TODO.md` for planned improvements (stability scoring, multiple validation URLs, richer cache).

## 5. Quick commands

```
cp support/templates/proxies.txt.example support/proxies/proxies.txt   # optional local list
./g4sp4rz1nh0-docker --validate-proxies
./g4sp4rz1nh0-docker -pm external -l
./g4sp4rz1nh0-docker -i 2 -c 5 -re exit -l -pm both
```

> **Warning:** never use public proxies for client traffic outside the authorized scope; leakage and misattribution risk belongs to the operator.
