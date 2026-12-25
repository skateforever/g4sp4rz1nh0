# TODO — pontos de atenção para revisitar

Este arquivo registra o que ficou deliberadamente aberto no g4sp4rz1nh0: decisões que exigem teste/validação humana, limites conhecidos das features recém-integradas e melhorias que só valem a pena se a necessidade aparecer. Não é uma lista de bugs confirmados; cada item precisa de um gatilho concreto ou de um ambiente de teste (Docker real, VPS, rede restritiva).

## Pendências de validação real

- **HAProxy em `-pm both` com `haproxy_health_check_url_external` distinta.** A renderização do backend `EXT_PRIVOXY_INSTANCES` e o split `use_backend ... { rand(100) lt N }` foram validados por stubs/harness; falta subir o HAProxy real com TOR + proxies externos e confirmar que o balanceamento e as health checks se comportam como esperado em produção.
- **`tor --verify-config` com bridges habilitadas.** A validação de formato (`validate_tor_bridges`) e a renderização do torrc (desligado byte-idêntico; ligado com `UseBridges 1` + linhas `Bridge`) foram testadas com harness, mas não com o binário `tor` real (o host de desenvolvimento não tinha `tor`; o container não foi reiniciado com bridges). Testar obfs4/meek_lite/snowflake/webtunnel em uma rede restritiva e confirmar bootstrap 100%.
- **Preflight remoto com VPS reais.** `remote_preflight` (SSH BatchMode, Docker/daemon, `mkdir -p` e `test -w` em `remote_repo_dir`) foi testado com stubs de `ssh`/`docker`; falta validar contra nós Hetzner provisionados pelo `support/terraform` + `support/ansible` (incluindo usuário sem root com acesso ao grupo docker e VPN ativa no host).
- **CI no GitHub.** `.github/workflows/ci.yml` roda localmente equivalente (`bash -n`, shellcheck severity=error, testes), mas ainda não foi observado em um push/PR real no GitHub Actions; confirmar se `shellcheck` e os testes passam no runner Ubuntu.

## Limites conhecidos das features atuais

- **Cache da lista validada** (`external_proxy_reuse_validated`, default `no`): quando ativado, a lista é reaproveitada dentro de `external_proxy_validated_ttl`; não há validação incremental nem re-checagem de proxies individuais antes de usar. Proxies públicos morrem em minutos — use TTL curto ou deixe o default revalidando sempre.
- **Validação de proxies externos** mede apenas HTTP 1xx-3xx/latência em uma URL; não afere integridade do conteúdo, TLS/MITM, geolocalização real, estabilidade ao longo do tempo ou vazamentos do proxy. Melhorias possíveis: múltiplas URLs/rodadas, score de estabilidade, categoria/geo, exigir HTTPS ou cabeçalhos esperados.
- **Fontes públicas default** de `external_proxy_sources` (TheSpeedX, monosans, proxy-list.download) são listas gratuitas de terceiros: disponibilidade e qualidade variam, e o risco de opsec é inerente. São configuráveis; remova/substitua por fontes confiáveis conforme o engajamento.
- **Encerramento por PID rastreado**: se um processo não conseguir escrever seu pidfile antes de um stop imediato, ele não será coletado por `stop_g4sp4rz1nh0` (mesma classe de limitação de pidfile; evita `pkill` genérico). Janela de graça do TERM é fixa em ~2s antes do KILL.
- **Split de tráfego `-pm both`** com health check externo distinto usa `rand(100)` por requisição (proporcional às contagens de backends), não round-robin determinístico entre TOR e externos.
- **Shellcheck em produção** roda CI apenas em `--severity=error`; o código legado tem warnings (source dinâmico/SC2154 do config split). Aumentar severidade exigirá limpeza gradual com testes.
- **Docs em Markdown/HTML**: o HTML é gerado por `docs/tools/md_to_html.py` (sem JS); `--render-mermaid` converte os fences Mermaid em SVG inline via kroki.io (fallback mermaid.ink) no momento da geração — os HTMLs de sequence diagram são estáticos/offline, mas a geração precisa de rede; se falhar, o diagrama fica como bloco de código com warning. O fonte Markdown continua sendo a referência para GitHub.

## Decisões/expansões que só valem com gatilho concreto

- **Reuso/agendamento de validação externa**: além do TTL simples, um cache com timestamp por proxy e refresh em background só se o tempo de validação de 200 candidatos virar gargalo real.
- **Bridges + VPN/frota**: testar bridge atrás de VPN de host e em nós remotos; se o bootstrap ficar instável, adicionar health check específico de bridge ou `tor_ready_timeout` maior por nó.
- **Roteamento por alvo/serviço**: separar proxies externos por target/health URL ou tags de país só se surgir necessidade de misturar múltiplas origens no mesmo mês/engajamento.
- **Auditoria de segredos**: hoje `redact_stats_password="yes"` cobre stats/logs; se novos segredos (ex.: tokens de fontes privadas) entrarem em conf/log, estender os helpers de redação e testes.
- **Compatibilidade macOS sem coreutils**: helpers de aleatoriedade já são portáteis; falta revisar outros utilitários (`tput` já tem fallback) caso o host não tenha `bash` moderno/ferramentas BSD específicas.

## O que já está coberto e não precisa revisitar sem sintoma

- Loader central de config (`g4sp4rz1nh0_config_files`/`source_g4sp4rz1nh0_config`) e preflight de templates com `cp` manual.
- Validação central de portas/numéricos/países/booleanos/URLs e dos campos novos (redação, cache, health externo, bridges).
- Tuning TOR opsec+speed, `--supervised` no dnsdist, `tor-geoipdb` na imagem e health check `http://` para Privoxy.
- PIDs rastreados com TERM→KILL, redação de senha de stats por padrão, bridges desligadas deixando torrc idêntico.
- Suíte de 29 testes em bash puro + shellcheck + workflow CI.
