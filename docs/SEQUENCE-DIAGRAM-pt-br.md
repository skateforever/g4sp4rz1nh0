# g4sp4rz1nh0 — arquitetura, diagramas de sequência & guia de integração

Este documento tem dois objetivos:

1. **Explicar como o g4sp4rz1nh0 executa** — a fronteira host/container, os componentes (wrapper, entry, TOR, Privoxy, dnsdist, HAProxy, validação externa, helpers) e a sequência completa desde `g4sp4rz1nh0-docker -i 2 -c 5 -re exit -l` até o tráfego saindo pelos proxies.
2. **Explicar como estender o g4sp4rz1nh0** — os contratos de configuração, CLI, componentes, ciclo de vida e testes que uma nova feature precisa respeitar para ser integrada sem quebrar o resto.

Tudo aqui é derivado do código atual (`g4sp4rz1nh0`, `g4sp4rz1nh0-docker`, `functions/*.sh`, `sources/*.sh`, `conf.d/*.conf`, `tests/`), não apenas dos exemplos do README. Uma versão navegável em HTML é gerada a partir deste Markdown em [`sequence-diagram-pt-br.html`](sequence-diagram-pt-br.html); o espelho em inglês é [`SEQUENCE-DIAGRAM-en-us.md`](SEQUENCE-DIAGRAM-en-us.md) / [`sequence-diagram-en-us.html`](sequence-diagram-en-us.html).

## Sumário

**Parte A — Usando o g4sp4rz1nh0**
- [1. Participantes e fronteiras](#1-participantes-e-fronteiras)
- [2. Start em modo TOR-only](#2-start-em-modo-tor-only)
- [3. Validação e start com proxies externos (`external`/`both`)](#3-validação-e-start-com-proxies-externos-externalboth)
- [4. Caminho de uma requisição do cliente](#4-caminho-de-uma-requisição-do-cliente)
- [5. Rotação de circuitos, país e health checks](#5-rotação-de-circuitos-país-e-health-checks)
- [6. Ciclo de vida, PIDs e shutdown](#6-ciclo-de-vida-pids-e-shutdown)
- [7. Frota remota e provisionamento](#7-frota-remota-e-provisionamento)

**Parte B — Integrando uma nova feature**
- [8. Visão geral dos pontos de extensão](#8-visão-geral-dos-pontos-de-extensão)
- [9. Contrato de configuração e templates](#9-contrato-de-configuração-e-templates)
- [10. Contrato de CLI e validação](#10-contrato-de-cli-e-validação)
- [11. Contrato de componente/source e ciclo de vida](#11-contrato-de-componentesource-e-ciclo-de-vida)
- [12. Contrato de testes, docs e revisão](#12-contrato-de-testes-docs-e-revisão)
- [13. Checklist de integração — exemplo aplicado a bridges TOR](#13-checklist-de-integração--exemplo-aplicado-a-bridges-tor)

## 1. Participantes e fronteiras

- **Operador** — executa `./g4sp4rz1nh0-docker` no host.
- **Wrapper (`g4sp4rz1nh0-docker`)** — lê o mesmo `conf.d/g4sp4rz1nh0_*.conf` do entry, valida, builda imagem se preciso, roda/para container, provisiona frota, gera `~/.proxychains/proxychains.conf`, copia `support/proxies/validated.txt`, e executa o preflight remoto.
- **Container Docker** — `--read-only`, `--tmpfs /tmp:...`, `--cap-drop ALL`, `--security-opt no-new-privileges`, non-root (uid 1000). Runtime tree em `/tmp/g4sp4rz1nh0`.
- **Entry (`g4sp4rz1nh0`)** — valida config/parâmetros/binários, prepara segredos, sobe TOR/Privoxy/dnsdist/HAProxy, imprime summary, mantém `--hold` e encerra via PIDs rastreados.
- **Componentes** — `tor` (uma instância por país/instância), `privoxy` (HTTP→SOCKS TOR, e um por proxy externo), `dnsdist` (DNS LB), `haproxy` (frontends SOCKS/HTTP/stats), helpers `--renew-circuits`, `--country-rotation`, `--status-loop`.
- **Host** — VPN e firewall ficam no host; o container egressa pelo default route do host.
- **Frota remota (opcional)** — nós Linux com Docker + VPN no host; o wrapper sincroniza o repo via tar/SSH, abre túneis locais e sobe um HAProxy mestre local (`--remote-master`).

## 2. Start em modo TOR-only

```mermaid
sequenceDiagram
    autonumber
    actor U as Operador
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
    W->>W: ensure_image (build se necessário)
    W->>C: docker run -d --read-only --tmpfs /tmp ... --hold -i 2 -c 5 ...
    C->>E: entry executa
    E->>E: config loader + validação + check_binaries + check_execution
    E->>E: create_directory_structure /tmp/g4sp4rz1nh0
    E->>E: prepare_runtime_secrets (.control_password)
    E->>E: select countries / allocate ports
    E->>T: start tor -f tor_<N>.cfg (background, PidFile)
    E->>D: create_dnsdist_config + start dnsdist --supervised
    E->>E: start --renew-circuits e --status-loop (PIDs registrados)
    E->>P: start privoxy_<N>.cfg (HTTP -> TOR SocksPort)
    E->>H: create_haproxy_config + append backends/servers
    E->>H: start haproxy -f master.cfg -p pidfile
    E->>E: create proxychains/shell helpers
    E-->>C: summary + endpoints
    E->>T: wait Bootstrapped 100% (tor_ready_timeout)
    W-->>C: wait_for_summary + copy_validated_proxies_from_container (se aplicável)
    W-->>U: summary + endpoint host-facing + proxychains
    E->>E: hold --hold (SIGTERM/SIGINT trap)
```

## 3. Validação e start com proxies externos (`external`/`both`)

```mermaid
sequenceDiagram
    autonumber
    actor U as Operador
    participant W as g4sp4rz1nh0-docker
    participant E as Entry g4sp4rz1nh0
    participant S as Fontes remotas (curl)
    participant V as Validação curl paralela
    participant H as HAProxy master
    participant X as Privoxy externo
    U->>W: -pm external -l  OU  -i 2 -c 5 -re exit -l -pm both
    W->>E: inicia container com --hold e args
    E->>E: load_local external_proxies_file/-pl
    E->>E: loop external_proxy_sources (http|/socks5| hints)
    E->>S: curl -fsSL --connect-timeout --max-time <url>
    S-->>E: lista texto / JSON / CSV / HTML
    E->>E: extrai proxies, aplica hint nos bare, dedupe round-robin
    E->>E: aplica external_proxy_max_candidates
    alt external_proxy_reuse_validated=yes e arquivo fresco <= TTL
        E->>E: reaproveita proxies_validated.txt (ou copia host validated)
    else validação normal / --validate-proxies (force)
        E->>V: workers em lotes, attempts x required_success
        V->>V: curl --proxy <proxy> external_proxy_validation_url
        V-->>E: resultados ordenados por latência
        E->>E: grava /tmp/g4sp4rz1nh0/proxies_validated.txt + host copy
    end
    alt 0 proxies válidos
        E-->>W: erro e aborta antes de qualquer serviço
        W-->>U: exit 1
    else ao menos 1 proxy válido
        E->>E: cap external_proxy_max_active
        E->>H: create_haproxy_config + backend SOCKS/HTTP
        E->>X: um Privoxy por proxy externo (forward/forward-socks5)
        E->>H: append servidores externos + backend EXT_PRIVOXY_INSTANCES (se URL externa distinta)
        E->>H: start haproxy + summary
        E-->>W: endpoints publicados
        W->>W: copy_validated_proxies_from_container
        W-->>U: summary + proxychains
    end
```

Detalhes do contrato de validação:

- Cada `external_proxy_sources[i]` é `URL`/arquivo local ou `http|...` / `socks5|...`; o hint só se aplica a linhas `host:port` sem esquema.
- `--validate-proxies` chama `run_external_proxy_validation force`, sempre baixando e validando.
- `external_proxy_max_candidates` limita o total após dedupe/round-robin (default 200; `0` sem limite); `external_proxy_max_active` limita quantos entram no HAProxy (default 50).
- `external_proxies_validated_file` é runtime (`/tmp/g4sp4rz1nh0/proxies_validated.txt`); a cópia persistente no host é `external_proxies_host_validated_file` (`support/proxies/validated.txt`).

## 4. Caminho de uma requisição do cliente

```mermaid
sequenceDiagram
    autonumber
    actor Client as Cliente (curl/browser/collector)
    participant H as HAProxy master (63535/63536)
    participant TP as TOR backend
    participant PP as Privoxy TOR
    participant PX as Privoxy externo
    participant SX as SOCKS5 externo (no-auth)
    Client->>H: SOCKS5 127.0.0.1:63535
    alt backend TOR habilitado
        H->>TP: SocksPort 127.0.0.1:<5000+N>
    else proxy externo SOCKS5 sem auth
        H->>SX: host:port validado
    end
    Client->>H: HTTP proxy 127.0.0.1:63536
    alt backend TOR habilitado
        H->>PP: Privoxy_<N> -> TOR SocksPort
    end
    alt backend externo habilitado
        H->>PX: Privoxy_ext_<N> -> HTTP/SOCKS5 externo
    end
    Note over H: TCP não reapresenta payload, L7 retry desabilitado em POST
```

Health checks: backends TOR Privoxy usam `haproxy_health_check_url` (precisa ser `http://`); proxies externos usam `haproxy_health_check_url_external` quando definido (senão herdam o URL TOR). O check SOCKS é layer4 (`inter 2s`, `rise 10`); o check HTTP é layer7 (`inter 12s`, `rise 3`).

## 5. Rotação de circuitos, país e health checks

```mermaid
sequenceDiagram
    autonumber
    participant E as Entry/PIDs rastreados
    participant T as TOR instances
    participant Wd as watchdog (--country-rotation)
    participant Rn as renew (--renew-circuits)
    participant St as status-loop (--status-loop)
    E->>Rn: inicia loop infinito (PID registrado)
    loop a cada ~10s por instância (ordem aleatória)
        Rn->>T: expect ControlPort NEWNYM
    end
    E->>Wd: se -p e condições válidas
    loop lifetime aleatório 170-200s
        Wd->>T: escolhe país novo (random_int/random_line)
        Wd->>Wd: troca DataDirectory cache da instância (se habilitado)
        Wd->>T: TERM->KILL na instância e restart com novo torrc
    end
    E->>St: se status_show_interval > 0
    loop intervalo
        St->>St: show_runtime_status (senha redigida por padrão)
    end
```

## 6. Ciclo de vida, PIDs e shutdown

```mermaid
sequenceDiagram
    autonumber
    participant U as Operador/Wrapper
    participant E as Entry --hold
    participant PIDs as Runtime PIDs/pidfiles
    participant K as Componentes
    U->>E: docker stop (SIGTERM) ou --kill/--shutdown
    E->>E: trap SIGTERM/SIGINT -> stop_g4sp4rz1nh0
    E->>PIDs: collect_runtime_pids (pids/*.pid, haproxy/privoxy/tor pidfiles)
    E->>K: terminate_runtime_pids (TERM)
    E->>E: espera ~2s (20 x 0.1s)
    E->>K: KILL somente PIDs rastreados ainda vivos
    E->>E: rm -rf /tmp/g4sp4rz1nh0
    W->>W: docker stop -> remove container (--shutdown)
```

Não há mais `pkill -9 -f /tmp/g4sp4rz1nh0`: o encerramento é por PIDs registrados, evitando matar processos alheios. Se um componente não chegar a escrever pidfile antes de um stop imediato, ele não é rastreado (limitação conhecida, ver TODO).

## 7. Frota remota e provisionamento

```mermaid
sequenceDiagram
    autonumber
    actor U as Operador
    participant W as g4sp4rz1nh0-docker (host)
    participant N as Nós remotos (SSH)
    participant M as HAProxy master local
    U->>W: ./g4sp4rz1nh0-docker -r -i 2 -c 5 -re exit
    W->>W: build_ssh_args (BatchMode=yes, ConnectTimeout=10)
    W->>N: remote_preflight por nó (ssh docker info, mkdir -p, test -w)
    alt algum nó falha
        W-->>U: relatório por nó + aborta sem sync/túnel/master
    else todos OK
        W->>N: tar | ssh (sync do repo)
        W->>N: ./g4sp4rz1nh0-docker <args> -l (modo local atrás do VPN do host)
        W->>N: ssh -N -L túneis (64535/64635 base por nó)
        W->>M: docker run --remote-master (REMOTE_UPSTREAM_SOCKS/HTTP)
        W-->>U: summary + endpoints
    end
```

`--provision plan|apply|output|configure|destroy` executa `support/terraform/` (Hetzner Cloud, `HCLOUD_TOKEN`) e `support/ansible/` (Docker + host VPN + kill switch). `outputs.tf` imprime `remote_nodes_hint` para colar em `conf.d/g4sp4rz1nh0_remote.conf`.

## 8. Visão geral dos pontos de extensão

| # | Você está adicionando... | Precisa registrar em |
|---|---|---|
| ① | Variável de configuração | `conf.d/g4sp4rz1nh0_<área>.conf` + `support/templates/<arquivo>.example` + validação central se aplicável |
| ② | Opção de CLI | `functions/menu.sh` (arrays e parser) + `functions/usage.sh` + `functions/check_execution.sh` se houver conflitos/obrigatoriedade |
| ③ | Novo componente/serviço | `functions/<componente>.sh` + `sources/<componente>.sh` (se renderiza config) + source list no entry + orquestração em `functions/run.sh` + registro de PID/stop |
| ④ | Novo modo/coletor | `functions/run.sh` (orquestração) + conf + validação + summary/status + docs + tests |

## 9. Contrato de configuração e templates

- Todo knob novo vive em **um** dos 7 `conf.d/g4sp4rz1nh0_*.conf`, na área funcional correta; não espalhe variáveis por arquivos de outra área.
- Toda variável nova precisa existir no `.example` correspondente em `support/templates/`. `tests/test_config.sh::test_conf_files_match_templates()` exige paridade byte-a-byte entre `conf.d/X.conf` e `support/templates/X.conf.example`.
- O carregamento é centralizado em `g4sp4rz1nh0_config_files` (`functions/utils.sh`) e `source_g4sp4rz1nh0_config`; não adicione `source` manual em entry/wrapper.
- Cópia de template é manual (o preflight só lista o arquivo faltante e imprime `cp`); nunca auto-copie templates silenciosamente.
- Valores derivados (timeouts de HAProxy/Privoxy, Host de health check, etc.) são calculados em `sources/`/`functions/`, não armazenados no conf.
- Novo campo deve entrar em `validate_g4sp4rz1nh0_config` (porta/faixa/enum/url/booleano) quando fizer sentido, com erro claro e sem rejeitar a config default.

## 10. Contrato de CLI e validação

- Opções e aliases vivem em `functions/menu.sh` nos arrays planos (`g4sp4rz1nh0_options`, `_*-modes`, `_*_types`) — nada de `declare -A`/`mapfile`, pois o host é bash 3.2.
- Opção que consome valor deve ser adicionada em `g4sp4rz1nh0_option_takes_value` e no `case` do `menu()`.
- `functions/usage.sh` deve documentar a opção no mesmo estilo collector (alinhamento, tabs, cores `\033` reais, sem heredoc dentro de `$(...)`).
- Validação obrigatória/conflitos entram em `functions/check_execution.sh`; `-pm external` deve continuar relaxando `-i/-c/-re` quando aplicável.
- `--validate-proxies` e `-h|--help` devem continuar evitando `check_binaries`.
- Qualquer nova opção do wrapper precisa ser refletida em `g4sp4rz1nh0-docker` e no help `with-docker`, sem editar o corpo de help duplicado.

## 11. Contrato de componente/source e ciclo de vida

1. Crie `functions/<nome>.sh` com start/config/lifecycle e `sources/<nome>.sh` se houver config renderizada; adicione ambos nas listas de source do entry.
2. Registre o processo em background assim que subir: `register_runtime_pid "<nome>" "$!"` ou pidfile próprio sob runtime tree (HAProxy/Privoxy/TOR já usam pidfile; dnsdist usa `pids/dnsdist.pid`).
3. Em `stop_g4sp4rz1nh0`/`collect_runtime_pids`, o componente precisa ser coletável sem `pkill` genérico; se usar daemon com pidfile, inclua no coletor.
4. Em `functions/run.sh`, coloque a etapa na ordem correta; backends do HAProxy são append-only: TOR servers -> SOCKS externo -> backend PRIVOXY -> servers TOR Privoxy -> servers externos.
5. Se o componente escreve config em runtime tree, crie diretórios em `create_directory_structure` (ou use `g4sp4rz1nh0_dir_temp_files` com `mkdir -p`).
6. Atualize `summary`/`--status`/`--status-loop` quando o componente expõe endpoint/estado; nunca imprima segredos sem passar pelos helpers de redação.
7. Respeite `proxy_mode` (`tor|external|both`) e o ambiente read-only/non-root do container.

## 12. Contrato de testes, docs e revisão

- Rode `bash -n` em todo arquivo alterado e `/bin/bash tests/run_tests.sh` (deve ficar 29+ passed).
- Testes devem usar `mktemp` e nunca tocar `/tmp/g4sp4rz1nh0` real nem subir Docker; stubs em PATH são o padrão para binários externos.
- Onde possível, adicione testes ao `tests/` em vez de validação manual descartável; se criar teste novo em arquivo `tests/test_*.sh` com funções `test_*`, o runner descobre automaticamente.
- Atualize `docs/` (manual, sequence diagram, TODO se ficar pendência) e README quando a mudança alterar uso ou contrato.
- Nunca commite segredos (`HCLOUD_TOKEN`, `.control_password`, VPN configs, `support/proxies/`). Confirme `redact_stats_password` e logs.
- Commits devem ser pequenos e com mensagem que explique o contrato alterado; o handoff deve citar arquivos, testes e caveats.

## 13. Checklist de integração — exemplo aplicado a bridges TOR

- [x] Config: `tor_use_bridges` e `tor_bridges` em `conf.d/g4sp4rz1nh0_tor.conf` e no `.example`.
- [x] Render: `sources/torrc.sh` emite `UseBridges 1` + linhas `Bridge` somente quando habilitado.
- [x] Validação: `validate_tor_bridges` em `functions/tor.sh`, chamada em `check_execution.sh` (ignorada em `-pm external`).
- [x] Docs/help: `functions/usage.sh`, README, `docs/tor-opsec-tuning-*.md`.
- [x] Testes: harness temporário com torrc desligado byte-idêntico e ligado com bridges; falta `tor --verify-config` real (ver TODO).
- [ ] Execução real com bridge em rede restritiva + verificação de bootstrap: pendente de teste em campo.
