# TOR, relay modes, tuning e bridges — g4sp4rz1nh0

Documento de apoio sobre como o g4sp4rz1nh0 usa o TOR, o que cada modo de relay faz, o que o tuning default prioriza (opsec + velocidade), como funcionam bridges opcionais e quais limites você precisa aceitar.

> **Aviso:** TOR não é magia; o não-TOR (proxies externos, vazamentos de DNS, tráfego fora do proxy) quebra o anonimato. Use só em alvos autorizados e verifique o IP/DNS de saída antes de cada engajamento.

## 1. Modos de relay (`-re|--relay-enforcing`)

| Modo | EntryNodes | ExitNodes | Observação |
|---|---|---|---|
| `entry` | país escolhido | outro país do pool de `exit_countries` (round-robin) | país definido como entrada; saída variada |
| `exit` | outro país do pool de `entry_countries` (round-robin) | país escolhido | padrão comum para forçar saída por país |
| `speed` | mesmo país | mesmo país | mais rápido, menos anonimato; `StrictNodes 0`; HAProxy leastconn/http-reuse safe |
| `none` | pool de `accepted_countries` | pool de `accepted_countries` | nenhum país forçado; blacklist sempre excluída |

As listas `entry_countries`, `exit_countries`, `accepted_countries`, `blacklist_countries` ficam em `conf.d/g4sp4rz1nh0_tor.conf` e usam formato `{CC}`. `my_country_list="RANDOM"` sorteia países do pool do modo; pode ser uma lista explícita `{US},{DE}`.

`-p|--paranoid` ativa rotação de país: cada instância recebe lifetime aleatório entre `keep_same_country_for_at_least` (default 170) e `change_country_interval` (default 200), uma instância por vez; só ativa com `my_country_list="RANDOM"`, mais de 5 países em uso e modo diferente de `none`. O watchdog usa cache de DataDirectory por país (`tor_country_datadir_cache="yes"`) e encerra a instância anterior com TERM→KILL antes de subir a nova.

## 2. Tuning default (opsec + speed)

Os valores renderizados por `sources/torrc.sh` ficam em `g4sp4rz1nh0_tor.conf` e priorizam circuitos responsivos sem abrir mão de padding/leak protection:

| Grupo | Diretivas principais | Por quê |
|---|---|---|
| Ciclo de circuito | `NewCircuitPeriod 30`, `MaxCircuitDirtiness 60` com jitter `30..60`, `CircuitsAvailableTimeout 120` | renova circuitos com frequência (~1 min) e mantém um circuito pré-construído pronto |
| Timeouts adaptativos | `CircuitBuildTimeout 60`, `LearnCircuitBuildTimeout 1`, `CircuitStreamTimeout 20`, `SocksTimeout` derivado | falha rápido em circuitos lentos; `SocksTimeout = circuit_stream_timeout + minimum_timeout` (default 35s) |
| Padding | `ConnectionPadding auto`, `ReducedConnectionPadding 0` | padding completo negociado com o guard (mais resistência a análise de tráfego) |
| Guardas/países | `UseEntryGuards 1`, `NumEntryGuards 0`, `GeoIPExcludeUnknown 1`, `StrictNodes` 1 (0 em speed) | guardas decididos pelo consenso; exclusão de países unknown/blacklist |
| DNS/leak | `SafeSocks 1`, `TestSocks 1`, `AllowNonRFC953Hostnames 0`, `ClientRejectInternalAddresses 1` | evita DNS/interno vazando fora do TOR |
| Concorrência | `MaxClientCircuitsPending 1024`, `ConfluxClientUX latency` | mais streams simultâneos e UX de latência (Tor >= 0.4.8) |
| IPv4 | `ClientUseIPv4 1`, `ClientUseIPv6 0` | simplifica e evita surpresas de conectividade |

`RejectPlaintextPorts` fica vazio de propósito: alvos de pentest blackbox costumam ouvir em portas em texto claro (80 etc.); `WarnPlaintextPorts` continua avisando em log. `tor_https_proxy`/`tor_https_proxy_auth` permitem encadear o tráfego OR por outro proxy/VPS (SPLITTER NETWORK em camadas). O tuning é uma escolha de trade-off: `MaxCircuitDirtiness` baixo = mais rotação e mais builds; `ConnectionPadding 0` = mais throughput, menos resistência a análise.

## 3. DNS LB e portas

O dnsdist (`dns_lb_enabled="yes"`) escuta em `dns_lb_listen_addr:dns_lb_port` (default interno `127.0.0.1:5353`; no Docker o wrapper publica `dns_lb_host_port=15353` -> `5353` UDP/TCP) e balanceia queries sobre o DNSPort de cada instância TOR (`start_dns_port=5299`, primeira instância normalmente 5300). Ele usa health check TOR-DNS com `checkName` derivado de `haproxy_health_check_host`. Use `dig @127.0.0.1 -p 15353 example.com` no host ou `-p 5353` dentro do runtime. `start_dnsdist` usa `--supervised` para o daemon não morrer com EOF do console.

Portas do HAProxy: `haproxy_master_socks_port` (63535), `haproxy_master_proxy_port` (63536), `haproxy_master_proxy_stat_port` (63537), URI `haproxy_master_proxy_stat_uri`. Todas configuráveis e validadas sem colisão entre si e com DNS LB.

## 4. Bridges (redes restritivas)

Desligado por padrão (`tor_use_bridges="no"`). Para ativar:

```
tor_use_bridges="yes"
tor_bridges=(
    "obfs4 192.0.2.10:443 ABCD... cert=... iat-mode=0"
    "meek_lite 192.0.2.20:443 ABCD... url=https://meek-reflector.example/"
)
```

Regras: não incluir a palavra `Bridge` (o render adiciona); cada item é uma linha única; tipo suportado pela validação (`obfs4`, `meek_lite`, `snowflake`, `webtunnel`); formato básico `<tipo> <host:port>` (parâmetros extras do bridge são aceitos); sem duplicatas; `tor_use_bridges="yes"` exige pelo menos uma entrada. O `sources/torrc.sh` emite `UseBridges 1` + uma linha `Bridge` por entrada; com `no` o torrc fica byte-idêntico ao anterior. A validação ocorre em `validate_tor_bridges` (chamada por `check_execution.sh`, pulada em `-pm external`).

## 5. Limites e opsec

- O VPN e o firewall/kill switch ficam no host, fora do container; o container egressa pelo default route do host.
- O modo `speed` e `StrictNodes 0` enfraquecem anonimato por design; `-pm external`/`both` com proxies públicos quebra opsec completamente.
- Header spoof (`haproxy_spoof_tor_browser_headers="yes"`) afeta só HTTP em texto claro; HTTPS CONNECT não é tocado. `include_security_headers_in_http_response` default `no` preserva headers reais do alvo em achados de pentest.
- `redact_stats_password="yes"` redige a senha de stats em logs/status; a senha real continua em `.control_password` para o auth do HAProxy e para os helpers de NEWNYM/rotação.
- Bridges exigem teste real em rede restritiva e `tor --verify-config` com o binário TOR; ver pendências em `docs/TODO.md`.

## 6. Comandos úteis

```
./g4sp4rz1nh0-docker -i 2 -c 15 -re exit -l
./g4sp4rz1nh0-docker -i 2 -c 5 -re speed -l -p
./g4sp4rz1nh0-docker --status
./g4sp4rz1nh0-docker --shutdown
dig @127.0.0.1 -p 15353 example.com
curl -x http://127.0.0.1:63536 https://check.torproject.org/api/ip
```

> **Aviso:** verifique o IP e o DNS de saída antes de cada engajamento; não use o tool em alvos sem autorização explícita.
