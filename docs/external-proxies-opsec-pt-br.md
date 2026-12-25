# Proxies externos, validação e opsec — g4sp4rz1nh0

Documento de apoio para usar o pool externo com `-pm external` (isolado, substitui o TOR) ou `-pm both` (paralelo ao TOR), entender de onde vêm os proxies, como são validados e quais são os limites de segurança.

> **Aviso:** proxies públicos/gratuitos podem registrar, injetar, vender ou modificar tráfego. A validação do g4sp4rz1nh0 mede alcance e latência, não integridade, anonimato, geolocalização real ou ausência de MITM. Use apenas em testes que exijam explicitamente uma saída não-TOR e com autorização do alvo.

## 1. De onde vêm os proxies

O g4sp4rz1nh0 combina duas origens de candidatos:

1. **Arquivo local** — `external_proxies_file` (default `support/proxies/proxies.txt`, gitignored) ou `-pl|--proxy-list <arquivo>` (sobrescreve o arquivo local). Uma linha por proxy: `http://[user:pass@]host:port`, `socks5://[user:pass@]host:port` ou `host:port` (bare = `http://`). O template é `support/templates/proxies.txt.example` (cópia manual).
2. **Fontes remotas** — array `external_proxy_sources=()` em `conf.d/g4sp4rz1nh0_external_proxies.conf`. Cada entrada é uma URL `http(s)` baixada com `curl` na validação/start ou um arquivo local. O conf padrão inclui endpoints públicos (TheSpeedX, monosans, proxy-list.download) para HTTP e SOCKS5; edite, substitua ou limpe a lista conforme seus sites de confiança.

Formato das entradas de `external_proxy_sources`:

- `https://site/lista.txt` — linhas bare `host:port` viram `http://host:port`.
- `socks5|https://site/lista-socks5.txt` — linhas bare viram `socks5://host:port`.
- `http|https://site/lista.txt` — força `http://` para linhas bare.
- `/caminho/lista.txt` ou `socks5|/caminho/lista.txt` — arquivo local com a mesma convenção.
- Esquemas explícitos no conteúdo (`socks5://...`, `http://user:pass@...`) sempre vencem o hint da fonte.

O parser extrai proxies de texto puro, URLs/credenciais embutidas, JSON/CSV simples e tabelas HTML (`<td>IP</td><td>PORT</td>` após achatar as tags). Candidatos do arquivo local e das fontes são intercalados em round-robin, deduplicados e limitados por `external_proxy_max_candidates` (default 200; `0` sem limite) para não disparar milhares de probes de uma vez.

## 2. Validação real antes de subir

O fluxo de start (`-pm external`/`-pm both`) chama `run_external_proxy_validation` antes de subir qualquer serviço. A validação standalone é `./g4sp4rz1nh0-docker --validate-proxies` (roda o entry no host) ou `./g4sp4rz1nh0 --validate-proxies` (dentro do container/entry local).

Parâmetros principais:

| Variável | Default | Função |
|---|---|---|
| `external_proxy_validation_url` | `https://www.google.com/` | URL de teste (http/https) |
| `external_proxy_validation_attempts` | `2` | tentativas por proxy |
| `external_proxy_validation_required_success` | `2` | sucessos necessários (HTTP 1xx-3xx) |
| `external_proxy_validation_timeout` | `8` | timeout por tentativa em segundos |
| `external_proxy_validation_workers` | `10` | probes paralelos por lote |
| `external_proxy_max_latency_ms` | `5000` | latência média máxima (0 desliga) |
| `external_proxy_max_candidates` | `200` | cap de candidatos após dedupe (0 sem limite) |
| `external_proxy_max_active` | `50` | máximo de proxies ativos no HAProxy |
| `external_proxy_reuse_validated` | `no` | reutiliza a lista validada no start se `yes` |
| `external_proxy_validated_ttl` | `1800s` | idade máxima da lista reutilizada (`0` sem expiração) |

`--validate-proxies` sempre revalida (`force`). O start reaproveita a lista somente com `external_proxy_reuse_validated="yes"` e dentro do TTL; se o arquivo temporário sumiu, tenta semear a partir da cópia do host (`support/proxies/validated.txt`). Se 0 proxies passarem, o start aborta antes de subir HAProxy/Privoxy/TOR.

Saídas:

- `/tmp/g4sp4rz1nh0/proxies_candidates.txt` — candidatos normalizados/deduplicados (intermediário).
- `/tmp/g4sp4rz1nh0/proxies_validated.txt` — lista validada ordenada por latência (runtime; dentro do container é tmpfs e desaparece ao parar).
- `support/proxies/validated.txt` — cópia persistente no host (`external_proxies_host_validated_file`); escrita por `--validate-proxies` no host ou copiada do container pelo wrapper após o start.

## 3. Como os proxies entram no HAProxy/Privoxy

- HTTP externo: um Privoxy por proxy (`forward / host:port`); se houver `user:pass@`, um actionsfile `privoxy_ext_<N>.action` injeta `Proxy-Authorization: Basic <b64>` (arquivo chmod 600).
- SOCKS5 externo com ou sem auth: um Privoxy por proxy com `forward-socks5 / [user:pass@]host:port .`; SOCKS5 sem auth também é adicionado direto ao backend SOCKS do HAProxy.
- Se não houver nenhum SOCKS5 utilizável (só HTTP ou SOCKS5 com auth), o frontend SOCKS (`haproxy_master_socks_port`, default 63535) é omitido e só o HTTP (`haproxy_master_proxy_port`, default 63536) sobe; o summary/status avisa e o `proxychains` do host cai para HTTP.
- `haproxy_health_check_url_external` (vazio = herda `haproxy_health_check_url`) define o health check HTTP dos proxies externos. Se eles alcançam o alvo do teste mas não o check padrão, aponte o URL externo para algo que eles consigam buscar; senão o HAProxy marca DOWN e devolve 503.
- Em `-pm both` com URL externa distinta, TOR Privoxy fica em `PRIVOXY_INSTANCES` e externos em `EXT_PRIVOXY_INSTANCES`; o frontend HTTP divide o tráfego por proporção via `rand(100)`.

## 4. Opsec e recomendações práticas

- Trate proxies gratuitos como origens não confiáveis: podem logar URLs/credenciais, injetar conteúdo em HTTP e derrubar conexões; HTTPS via CONNECT/Privoxy protege o payload se o TLS não for interceptado, mas o metadado (destino, SNI/DNS se vazado) continua exposto ao proxy.
- Não use `-pm external`/`-pm both` para operações sensíveis ou quando anonimato forte for requisito; para isso prefira TOR-only com país/relay mode adequado e VPN no host.
- Valide com `--validate-proxies` antes de um engajamento e, se usar cache, escolha TTL curto; proxies públicos morrem em minutos.
- Mantenha a lista local em `support/proxies/proxies.txt` (gitignored, credenciais protegidas por permissão local) e não commite fontes com credenciais privadas.
- Lembre que a validação prova apenas que o proxy respondeu 1xx-3xx para a URL de teste dentro do timeout/latência; não prova persistência, geolocalização real ou ausência de adulteração. Ver `docs/TODO.md` para melhorias planejadas (score de estabilidade, múltiplas URLs de validação, cache mais rico).

## 5. Comandos rápidos

```
cp support/templates/proxies.txt.example support/proxies/proxies.txt   # opcional: lista local
./g4sp4rz1nh0-docker --validate-proxies
./g4sp4rz1nh0-docker -pm external -l
./g4sp4rz1nh0-docker -i 2 -c 5 -re exit -l -pm both
```

> **Aviso:** nunca use proxies públicos para tráfego de cliente fora de escopo autorizado; o risco de vazamento e de atribuição errada é do operador.
