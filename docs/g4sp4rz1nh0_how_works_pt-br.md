# Manual de utilização — g4sp4rz1nh0

## 1. O que é o g4sp4rz1nh0 e qual o foco como ferramenta ofensiva

O `g4sp4rz1nh0` é um fork do Splitter (https://github.com/renergr1nch/splitter) reorganizado no mesmo padrão de layout do `collector`. Ele fornece uma malha de proxies para testes black-box: instâncias TOR com seleção de países e modos de relay configuráveis, um HAProxy mestre com frontends HTTP/SOCKS5, Privoxy por instância TOR, balanceamento de DNS via dnsdist, geração de `proxychains.conf`, e um pool opcional de proxies externos validados (isolado ou em paralelo ao TOR).

O foco ofensivo é sair do host com uma origem controlada e descartável durante um engajamento: o VPN continua no host (fora do runtime), o container Docker egressa pelo default route do host e todo o tráfego dos clientes passa pelos endpoints publicados em `127.0.0.1` por padrão. O tool também suporta uma frota remota de VPS provisionadas com Terraform/Ansible, cada nó rodando o mesmo projeto atrás do VPN do host.

> **Aviso:** o g4sp4rz1nh0 gera tráfego e pode quebrar opsec se usado sem cuidado. Proxies públicos gratuitos podem registrar, injetar ou modificar tráfego. Use apenas em alvos com autorização explícita e leia a seção de opsec abaixo.

## 2. Estrutura em árvore do repositório

```
g4sp4rz1nh0/
├── g4sp4rz1nh0                 entry script: CLI, validação, orquestração local
├── g4sp4rz1nh0-docker          wrapper do host: Docker local, frota -r, --provision, --shutdown/--status
├── Dockerfile                  debian:bookworm-slim + tor/privoxy/haproxy/dnsdist/curl/expect/proxychains4
├── README.md                   documentação de uso do dia a dia
│
├── docs/                       documentação estendida (tudo exceto README.md)
│   ├── g4sp4rz1nh0_how_works_pt-br.md      este manual
│   ├── g4sp4rz1nh0_how_works_en-us.md      espelho em inglês
│   ├── SEQUENCE-DIAGRAM-pt-br.md           arquitetura, diagramas e guia de integração
│   ├── CONTRIBUTING-pt-br.md               guia de colaboração e checklist de revisão
│   ├── external-proxies-opsec-pt-br.md     proxies externos, validação e opsec
│   ├── tor-opsec-tuning-pt-br.md           TOR, relay modes, tuning e bridges
│   ├── TODO.md                             backlog e pontos de atenção
│   ├── index.html                          índice navegável PT-BR/EN-US
│   ├── assets/style.css                    estilo compartilhado (sem JS)
│   └── tools/md_to_html.py                 conversor Markdown → HTML usado nesta pasta
│
├── conf.d/                     configuração dividida por função (7 arquivos .conf)
│   ├── g4sp4rz1nh0_core.conf            cores/datas/user/defaults, runtime root, client path, redação de senha, Docker wrapper
│   ├── g4sp4rz1nh0_remote.conf          frota remota + provisionamento (Terraform/Ansible)
│   ├── g4sp4rz1nh0_haproxy.conf         portas HTTP/SOCKS/stats, health checks, header controls
│   ├── g4sp4rz1nh0_privoxy.conf         instâncias Privoxy
│   ├── g4sp4rz1nh0_dns.conf             dnsdist DNS load balancer
│   ├── g4sp4rz1nh0_tor.conf             países, base TOR, bootstrap, bridges, tuning torrc
│   └── g4sp4rz1nh0_external_proxies.conf pool externo, validação, cache
│
├── functions/                  lógica do tool
│   ├── utils.sh                banner, reset_vars, config loader, validação central, helpers de porta/aleatoriedade, segredos
│   ├── message.sh              message_info / message_ok / message_error
│   ├── usage.sh                help no estilo collector
│   ├── menu.sh                 registro de opções CLI + parser
│   ├── check_binaries.sh       dependências
│   ├── check_execution.sh      parâmetros obrigatórios + conflitos + validação de bridges
│   ├── check_structure.sh      criação da runtime tree /tmp/g4sp4rz1nh0
│   ├── haproxy.sh              config e ciclo de vida do HAProxy
│   ├── tor.sh                  instâncias TOR, seleção de relays, NEWNYM, bootstrap
│   ├── privoxy.sh              instâncias Privoxy (HTTP -> TOR SOCKS5)
│   ├── dns.sh                  dnsdist (DNS load balancer)
│   ├── watchdog.sh             rotação de país com -p|--paranoid
│   ├── external_proxies.sh     fontes remotas, validação, cache e proxies externos
│   ├── remote.sh               HAProxy mestre para a frota remota
│   └── run.sh                  orquestração, summary, hold, stop (PIDs rastreados)
│
├── sources/                    corpos de configuração renderizados por componente
│   ├── torrc.sh                torrc por instância
│   ├── privoxy.sh              config por instância Privoxy
│   ├── haproxy.sh              HAProxy mestre, health checks, headers
│   ├── tor_expect.sh           script expect do ControlPort NEWNYM
│   └── dnsdist.sh              política dnsdist + servidores DNSPort
│
├── support/
│   ├── templates/              7 g4sp4rz1nh0_*.conf.example + proxies.txt.example + README
│   ├── terraform/              criação de VPS Hetzner Cloud (hcloud)
│   ├── ansible/                preparo dos nós: Docker + VPN no host + kill switch opcional
│   ├── proxies/                gitignored: listas locais/validadas
│   └── user.js                 hardening de Firefox (arkenfox-based)
│
├── tests/                      suíte em bash puro (bash 3.2/Linux)
│   ├── lib.sh                  asserts e helpers temporários
│   ├── run_tests.sh            runner
│   ├── test_cli.sh             --help, erros de CLI
│   ├── test_config.sh          loader, preflight, paridade de templates, bash -n
│   └── test_external_proxies.sh normalização, parser de fontes, HTML/JSON/CSV
│
└── .github/workflows/ci.yml    bash -n + shellcheck + tests
```

## 3. Pontos de entrada e fronteira host/container

Há dois pontos de entrada e dois modos de execução:

- `./g4sp4rz1nh0`: o entry script. Roda dentro do container (quando chamado pelo wrapper com `--hold`) ou diretamente no host em modo local/validação.
- `./g4sp4rz1nh0-docker`: o wrapper do host. Faz preflight de configuração, build de imagem se necessário, `docker run -d --read-only --tmpfs /tmp ... --hold <args>`, acompanha o summary e copia a lista validada para o host.

O wrapper publica as portas do HAProxy e DNS LB no endereço `g4sp4rz1nh0_docker_host_address` (default `127.0.0.1`) e passa `HAPROXY_LISTEN_ADDR=0.0.0.0` para dentro do container. TOR, Privoxy e dnsdist continuam escutando em loopback/endereço interno conforme o componente. O VPN não entra no container: o egress do container segue o default route do host.

## 4. Fluxo de execução

1. **Wrapper (host)** — `check_config_files` alerta se algum `conf.d/g4sp4rz1nh0_*.conf` estiver ausente e imprime o `cp` manual do template; `source_g4sp4rz1nh0_config` carrega os 7 arquivos na ordem definida; `validate_g4sp4rz1nh0_config` valida portas, numéricos, países, booleanos, URLs e campos novos; overrides de ambiente são aplicados.
2. **Container** — o entry faz o mesmo carregamento/validação, checa binários e parâmetros, e cria a runtime tree em `/tmp/g4sp4rz1nh0` (root e subdiretórios de `tor`, `privoxy`, `haproxy`, `dnsdist.conf`, `pids/`).
3. **Preparação de segredos** — gera a senha de controle TOR (persistida em `.control_password`, usada no torrc e no stats auth do HAProxy); por padrão a senha aparece redigida nos logs/status.
4. **Validação externa (se `proxy_mode=external|both`)** — carrega o arquivo local `external_proxies_file`/`-pl` e as fontes remotas `external_proxy_sources`, extrai/deduplica candidatos (round-robin entre fontes; cap `external_proxy_max_candidates`), testa com `curl` e grava `/tmp/g4sp4rz1nh0/proxies_validated.txt` + cópia em `support/proxies/validated.txt`. Com `external_proxy_reuse_validated="yes"`, o start pode reaproveitar a lista dentro do TTL; `--validate-proxies` sempre revalida.
5. **TOR** — se habilitado, aloca países/SocksPort/ControlPort/DNSPort, grava torrcs (incluindo bridges quando `tor_use_bridges="yes"`), inicia instâncias em background, sobe dnsdist (`--supervised`) e os loops de `--renew-circuits` e `--status-loop`.
6. **Proxies externos** — se habilitado, sobe uma instância Privoxy por proxy externo validado (HTTP via `forward`, SOCKS5/auth via `forward-socks5`), adiciona SOCKS5 sem auth direto ao backend SOCKS do HAProxy, e configura o backend HTTP externo (com health check próprio quando `haproxy_health_check_url_external` está definido).
7. **HAProxy** — renderiza config mestre, adiciona backends/servers na ordem append-only (TOR → SOCKS externo → Privoxy TOR → Privoxy externo), inicia HAProxy e imprime endpoints/credenciais (senha redigida por padrão).
8. **Client helpers** — gera `/tmp/g4sp4rz1nh0/proxychains.conf`, instala `~/.proxychains/proxychains.conf` quando gravável, e configura variáveis de proxy no `~/.bashrc` (quando não é container read-only).
9. **Hold e encerramento** — `--hold` mantém o container em foreground; SIGTERM/SIGINT ou `--shutdown`/`--kill` encerram somente os PIDs rastreados (TERM, espera ~2s, depois KILL) e removem a runtime tree.

## 5. Configuração (conf.d)

A configuração é dividida por função e carregada por `g4sp4rz1nh0_config_files` em `functions/utils.sh`. Todos os arquivos têm template correspondente em `support/templates/<arquivo>.example`; a cópia para `conf.d/` é manual (o preflight só alerta e imprime o comando `cp`).

| Arquivo | Responsabilidade |
|---|---|
| `g4sp4rz1nh0_core.conf` | cores/datas/user/defaults, raiz de runtime, `proxychains_file`, `redact_stats_password`, configurações do wrapper Docker |
| `g4sp4rz1nh0_remote.conf` | `remote_nodes`, SSH, diretório remoto, portas base de túneis, master container, `provision_*` |
| `g4sp4rz1nh0_haproxy.conf` | caminhos/portas do HAProxy, URI/portas de stats, health checks TOR/externo, timeouts, balanceamento/http-reuse, UA/header controls |
| `g4sp4rz1nh0_privoxy.conf` | caminho, diretório, listen address e porta base do Privoxy |
| `g4sp4rz1nh0_dns.conf` | `dns_lb_*` (porta interna/host/anúncio, política, timeouts, qps), `start_dns_port` |
| `g4sp4rz1nh0_tor.conf` | listas de países, rotação, bootstrap readiness, portas/base TOR, bridges, cache de DataDirectory, leak protection, diretivas de tuning do torrc |
| `g4sp4rz1nh0_external_proxies.conf` | `proxy_mode`, arquivo local, fontes remotas, validação, candidatos/ativos, portas Privoxy externas, cache/TTL |

A validação central (`validate_g4sp4rz1nh0_config`) verifica portas 1-65535 e colisões entre SOCKS/HTTP/stats/DNS, inteiros e faixas de timeouts/limites, listas de países `{CC}`, `proxy_mode`, booleanos, URLs http(s), entradas de fontes e os novos campos de cache/health externo/bridges.

## 6. Modos de proxy e pool externo

- `-pm tor` (default): apenas instâncias TOR.
- `-pm external`: sem TOR, sem dnsdist, sem rotação; apenas proxies externos validados.
- `-pm both`: TOR + proxies externos no mesmo HAProxy mestre.

Entradas do pool externo: `external_proxies_file` (arquivo local, default `support/proxies/proxies.txt`), `-pl|--proxy-list <arquivo>` (sobrescreve o arquivo local) e `external_proxy_sources` (lista de URLs de sites de listas e/ou arquivos locais). Cada entrada de fonte aceita `http|<url>` ou `socks5|<url>` para definir o protocolo de linhas `host:port` sem esquema; URLs sem prefixo assumem `http://` para linhas bare. O parser aceita texto puro, URLs/credenciais embutidas, JSON/CSV simples e tabelas HTML (`<td>IP</td><td>PORT</td>`). O arquivo padrão já vem com endpoints públicos (TheSpeedX, monosans, proxy-list.download); edite/limpe conforme sua política de opsec.

Validação: `external_proxy_validation_url` com `attempts`, `required_success`, `timeout`, `workers`, `max_latency_ms`; `external_proxy_max_candidates` limita candidatos após dedupe (default 200; 0 sem limite); `external_proxy_max_active` limita quantos proxies entram no HAProxy (default 50). Saídas: `/tmp/g4sp4rz1nh0/proxies_validated.txt` (runtime), `support/proxies/validated.txt` (cópia persistente no host), `/tmp/g4sp4rz1nh0/proxies_candidates.txt` (intermediário). `--validate-proxies` roda só a validação e força revalidação; o start com `-pm external/both` usa cache apenas se `external_proxy_reuse_validated="yes"` e dentro do TTL.

> **Aviso:** proxies externos públicos podem registrar, injetar ou modificar tráfego. Validação de alcance/latência não atesta integridade, anonimato ou ausência de MITM.

## 7. TOR: relay modes, rotação, tuning e bridges

Modos de `-re|--relay-enforcing`: `entry` (país como EntryNodes, outro como ExitNodes em round-robin), `exit` (país como ExitNodes, outro como EntryNodes), `speed` (mesmo país para entrada/saída, leastconn/safe, `StrictNodes 0`) e `none` (sem país forçado; usa `accepted_countries`, blacklist continua excluída).

`-p|--paranoid` ativa rotação de país: cada instância recebe lifetime aleatório entre `keep_same_country_for_at_least` e `change_country_interval` (default 170-200s), uma instância por vez; só roda com `my_country_list="RANDOM"`, mais de 5 países em uso e modo diferente de `none`.

O tuning torrc fica em `g4sp4rz1nh0_tor.conf` (seção de tuning): `ConnectionPadding auto`, `ReducedConnectionPadding 0`, `NumEntryGuards 0`, `CircuitsAvailableTimeout 120`, `MaxCircuitDirtiness 60` com jitter, `NewCircuitPeriod 30`, `LearnCircuitBuildTimeout 1`, `CircuitBuildTimeout 60`, `CircuitStreamTimeout 20`, `SocksTimeout` derivado (`circuit_stream_timeout + minimum_timeout`), `MaxClientCircuitsPending 1024`, SafeSocks/TestSocks/ClientRejectInternalAddresses 1, IPv4-only e `ConfluxClientUX latency`.

Bridges opcionais: `tor_use_bridges="no"` (default) ou `"yes"` + array `tor_bridges=("obfs4 <host:port> <fingerprint> cert=... iat-mode=0" ...)`, sem a palavra `Bridge`; quando habilitado cada torrc recebe `UseBridges 1` e uma linha `Bridge` por entrada. Tipos suportados na validação: `obfs4`, `meek_lite`, `snowflake`, `webtunnel` (formato básico `<tipo> <host:port>`).

## 8. Portas, endpoints, DNS LB e client helpers

| Endpoint | Default | Variável |
|---|---|---|
| SOCKS5 | `127.0.0.1:63535` | `haproxy_master_socks_port` |
| HTTP | `127.0.0.1:63536` | `haproxy_master_proxy_port` |
| Stats | `http://127.0.0.1:63537/g4sp4rz1nh0_tor_status` | `haproxy_master_proxy_stat_port` / `haproxy_master_proxy_stat_uri` |
| DNS LB (container/interno) | `5353` | `dns_lb_port` |
| DNS LB (host Docker) | `127.0.0.1:15353` | `dns_lb_host_port` |
| DNS LB (anúncio) | vazio = host port ou interno | `dns_lb_advertise_port` |

Todas as portas são configuráveis; o wrapper, templates e sumários leem as variáveis. Em `-pm both`, quando `haproxy_health_check_url_external` é diferente de `haproxy_health_check_url`, os proxies externos vão para backend próprio e o frontend HTTP divide o tráfego por proporção; caso contrário usam o mesmo backend dos TOR.

Client helpers: `proxychains.conf` é gerado em `/tmp/g4sp4rz1nh0/proxychains.conf` e instalado em `~/.proxychains/proxychains.conf` quando gravável; `host_proxychains_type` escolhe `http` ou `socks5`. O wrapper também imprime snippets de `http_proxy`/`https_proxy`/`all_proxy` para collector/outras tools.

## 9. Ciclo de vida, PIDs e frota remota

O encerramento não usa mais `pkill` genérico: cada componente registra PID/pidfile sob `/tmp/g4sp4rz1nh0/pids/` ou seus próprios pidfiles (HAProxy, Privoxy, tor, dnsdist, helpers de renovação/rotação/status). `stop_g4sp4rz1nh0` coleta os PIDs rastreados, envia `TERM`, aguarda ~2s e escala para `KILL` somente nos que sobraram, depois remove a runtime tree. O container usa `--init`, `--read-only`, `--tmpfs /tmp`, `--cap-drop ALL` e `no-new-privileges`.

Frota remota (`./g4sp4rz1nh0-docker -r ...`): antes de sincronizar/subir, `remote_preflight` valida SSH, Docker/daemon e escrita em `remote_repo_dir` em cada `remote_nodes`; aborta sem estado parcial se algum nó falhar. O sync é via tar sobre SSH; cada nó roda em modo local atrás do VPN do host; túneis SSH locais são abertos nas portas base `64535`/`64635` e um HAProxy mestre local (`--remote-master`) distribui os upstreams. Provisionamento: `--provision plan|apply|output|configure|destroy` usa `support/terraform/` (Hetzner Cloud, token via `HCLOUD_TOKEN`) e `support/ansible/` (Docker + VPN no host + kill switch opcional). O VPN nunca entra no runtime do tool.

## 10. Segredos e opsec

- `redact_stats_password="yes"` (default) redige a senha de stats em summary, `--status`/`--status-loop`, `access.log` e logs do container; para revelar use `redact_stats_password="no"` no `g4sp4rz1nh0_core.conf` ou `G4SP4RZ1NH0_SHOW_SECRETS=yes` no ambiente (o auth do HAProxy continua usando a senha real em `.control_password`).
- `support/proxies/` é gitignored (listas podem conter credenciais); `HCLOUD_TOKEN` e configs de VPN nunca devem ser commitados.
- O VPN e o firewall/kill switch ficam no host, fora do g4sp4rz1nh0.
- Em `-pm speed`/`-re speed` o anonimato é enfraquecido por design (mesmo país, `StrictNodes 0`); proxies externos públicos quebram opsec/anonymity.
- Header spoof (`haproxy_spoof_tor_browser_headers="yes"`) só afeta HTTP em texto claro; `include_security_headers_in_http_response="no"` por padrão para não mascarar headers reais do alvo em achados de pentest.

## 11. Testes e CI

```
/bin/bash tests/run_tests.sh       # 29 testes (config loader/preflight, CLI, external parser/HTML)
bash -n g4sp4rz1nh0 g4sp4rz1nh0-docker functions/*.sh sources/*.sh conf.d/*.conf
shellcheck --shell=bash --severity=error g4sp4rz1nh0 g4sp4rz1nh0-docker functions/*.sh sources/*.sh tests/*.sh
```

O workflow `.github/workflows/ci.yml` roda `bash -n`, shellcheck (erros em produção, warnings nos testes com exclusões) e a suíte em `ubuntu-latest`. Os testes usam `mktemp` e stubs; não precisam de Docker e não tocam `/tmp/g4sp4rz1nh0` real.

## 12. Referência rápida de comandos

```
./g4sp4rz1nh0-docker -i 2 -c 15 -re exit -l       # TOR-only local (imagem auto-build se faltar)
./g4sp4rz1nh0-docker -i 2 -c 5  -re speed -l -p   # TOR com rotação de países
./g4sp4rz1nh0-docker --validate-proxies           # baixa fontes + valida, sem subir stack
./g4sp4rz1nh0-docker -pm external -l              # só proxies externos validados
./g4sp4rz1nh0-docker -i 2 -c 5 -re exit -l -pm both
./g4sp4rz1nh0-docker --shutdown                   # stop via SIGTERM + limpeza de PIDs
./g4sp4rz1nh0-docker --status
./g4sp4rz1nh0-docker --logs
./g4sp4rz1nh0-docker -r -i 2 -c 5 -re exit        # frota remota + túneis + master local
./g4sp4rz1nh0-docker --provision plan|apply|output|configure|destroy
```

## 13. Mais detalhes

Para cada variável e exemplo de configuração, consulte `conf.d/g4sp4rz1nh0_*.conf` e `support/templates/`. Para arquitetura e integração de novos componentes, veja [`docs/SEQUENCE-DIAGRAM-pt-br.md`](SEQUENCE-DIAGRAM-pt-br.md) e [`docs/CONTRIBUTING-pt-br.md`](CONTRIBUTING-pt-br.md). Para o risco de proxies externos e o tuning de TOR, veja [`docs/external-proxies-opsec-pt-br.md`](external-proxies-opsec-pt-br.md) e [`docs/tor-opsec-tuning-pt-br.md`](tor-opsec-tuning-pt-br.md).

> **Aviso:** o g4sp4rz1nh0 gera tráfego e altera rotas de saída. Use apenas contra alvos para os quais você tenha autorização explícita.
