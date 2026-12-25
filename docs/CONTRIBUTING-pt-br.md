# Guia de colaboração — g4sp4rz1nh0

Este documento é o playbook de colaboração do g4sp4rz1nh0: como propor, revisar e mergear uma mudança para que outra pessoa — ou você numa sessão futura sem memória desta — consiga continuar sem redescobrir contexto. Ele pressupõe leitura prévia de [`docs/g4sp4rz1nh0_how_works_pt-br.md`](g4sp4rz1nh0_how_works_pt-br.md) e [`docs/SEQUENCE-DIAGRAM-pt-br.md`](SEQUENCE-DIAGRAM-pt-br.md).

## 1. Já existe um contrato — use-o, não reinvente

Antes de escrever código, leia a §8 “Visão geral dos pontos de extensão” do sequence diagram. O contrato base é:

| # | Mudança | Onde registrar |
|---|---|---|
| ① | Variável de configuração | `conf.d/g4sp4rz1nh0_<área>.conf` + `support/templates/<arquivo>.example` + validação central |
| ② | Opção de CLI | `functions/menu.sh` (arrays `g4sp4rz1nh0_options`, `_*_modes`, `_*_types` e parser) + `functions/usage.sh` + `functions/check_execution.sh` |
| ③ | Novo componente/serviço | `functions/<nome>.sh` + `sources/<nome>.sh` (se renderiza config) + lista de source no entry + `functions/run.sh` + registro de PID/stop |
| ④ | Novo modo/coletor | `functions/run.sh` + conf + validação + summary/status + docs + testes |

Não crie listas paralelas de opções, cópias da config, ou caminhos de carregamento alternativos. Opções vivem só em `functions/menu.sh`; configuração é lida só por `source_g4sp4rz1nh0_config`; templates são cópia manual do usuário.

## 2. Regras de bash e portabilidade

- O host pode ser macOS com `/bin/bash` 3.2. Não use `declare -A`, `mapfile`, `local -A`, `${var,,}` ou `${var^^}`.
- Cores de config usam `\033` (não `\e`) e funções de help não usam heredoc dentro de `$(...)` (imprime escapes literais no bash 3.2). Prefira cores em escape real `$'\033[33m'` em help.
- Aleatoriedade usa os helpers `random_shuffle`, `random_line`, `random_int` de `functions/utils.sh` (bash + awk/sort/cut portáteis); não introduza `shuf` ou `sort -R` GNU-only.
- Prefira `awk`, `sed` e utilitários POSIX; teste com `/bin/bash` e, quando aplicável, simule `PATH` sem GNU coreutils.
- Comentários são curtos e explicam o porquê; não infle linhas nem reescreva estilo existente só por estética.

## 3. Configuração e templates

- Todo knob novo vai em **um** arquivo funcional de `conf.d/` (`core`, `remote`, `haproxy`, `privoxy`, `dns`, `tor`, `external_proxies`) e no `.example` correspondente.
- `tests/test_config.sh::test_conf_files_match_templates()` exige igualdade byte-a-byte entre `conf.d/X.conf` e `support/templates/X.conf.example`; se editar um, sincronize o outro antes do commit.
- O preflight (`check_config_files`) só alerta e imprime o `cp` manual; nunca copie templates automaticamente.
- Valores derivados (timeouts, Host de health check, etc.) ficam em `sources/`/`functions/`, não no conf.
- Adicione validação em `validate_g4sp4rz1nh0_config` para portas/faixas/enums/booleanos/URLs; erros agregados com banner/cores e exit 1, sem rejeitar a config default.
- Segredos jamais vão para git: `HCLOUD_TOKEN`, `.control_password`, VPN configs, `support/proxies/`. `support/proxies/validated.txt` é chmod 600 e gitignored.
- A senha de stats é redigida por padrão (`redact_stats_password="yes"`); novos pontos de log/status devem usar `stats_password_display`/`stats_password_redacted_hint`.

## 4. CLI e help

- Adicione a opção e alias em `functions/menu.sh` (`g4sp4rz1nh0_options`, `g4sp4rz1nh0_option_takes_value`, `menu()`).
- Documente em `functions/usage.sh` no formato collector: `Basic usage:`, `Options: `, `Notes:`, colunas alinhadas, sem quebrar o help do wrapper (`g4sp4rz1nh0-docker` reutiliza `g4sp4rz1nh0_usage_body with-docker`).
- Regras de obrigatoriedade/conflito ficam em `functions/check_execution.sh`; preserve o relaxamento de `-i/-c/-re` em `-pm external`.
- Novas opções do wrapper: implemente em `g4sp4rz1nh0-docker` e atualize a nota no help, sem duplicar o corpo de ajuda.

## 5. Ciclo de vida e PIDs

- Todo processo em background precisa de PID rastreável sob a runtime tree: `register_runtime_pid "<nome>" "$!"` em `functions/run.sh` ou pidfile próprio (`--pidfile` do Privoxy, `-p` do HAProxy, `PidFile` do TOR, `pids/dnsdist.pid`).
- `stop_g4sp4rz1nh0` coleta PIDs rastreados, envia `TERM`, espera ~2s e só então `KILL`. Não use `pkill` genérico.
- Se o novo componente escreve config, crie o diretório em `create_directory_structure` e adicione ao runtime tree; mantenha a ordem append-only dos backends do HAProxy (TOR → SOCKS externo → backend PRIVOXY → TOR Privoxy → externos).
- Respeite o container read-only/non-root: não escreva no repo montado; use `/tmp/g4sp4rz1nh0` (tmpfs) e pule `$HOME` quando não gravável.
- Em `functions/run.sh` mantenha a ordem do startup que o sequence diagram descreve; qualquer nova dependência de ordem deve ser documentada lá.

## 6. Revisão — checklist antes de abrir/mergear

- [ ] `bash -n` em todos os arquivos alterados.
- [ ] `/bin/bash tests/run_tests.sh` passa (sem tocar `/tmp/g4sp4rz1nh0` real nem Docker).
- [ ] `conf.d/*.conf` e `support/templates/*.example` em paridade; preflight de arquivo faltante testado se mudou template.
- [ ] Nenhum segredo em arquivo/log; redação da senha de stats preservada.
- [ ] Help entry e wrapper: `./g4sp4rz1nh0 -h` e `./g4sp4rz1nh0-docker -h` rc=0; notas novas visíveis.
- [ ] Mudanças de config passam em `validate_g4sp4rz1nh0_config` (default e config atual).
- [ ] Shellcheck sem erros (CI usa `--severity=error` em produção).
- [ ] Docs atualizados: manual, sequence diagram, contributing/TODO quando aplicável; README se o uso mudar.
- [ ] Nada de refactor gratuito no mesmo commit; um assunto por commit.

## 7. Critério de “pronto”

Uma mudança está pronta quando:

1. o contrato de extensão correspondente foi seguido (registro em todos os pontos exigidos);
2. o comportamento default atual continua idêntico quando a feature está desligada (ex.: torrc byte-idêntico sem bridges);
3. testes automatizados cobrem o caminho feliz e pelo menos um caso de erro;
4. o limite/caveat honesto está documentado (ex.: falta de teste com HAProxy real, VPS real ou `tor --verify-config`);
5. o working tree está limpo e o handoff informa commit, arquivos tocados, testes e o que ficou pendente.

Se o teste real não pôde rodar (Docker/VPS/tor ausente), diga isso explicitamente no summary e registre em `docs/TODO.md`; não declare validado o que só foi verificado com stub.

## 8. Handoff entre sessões

Ao terminar, deixe um resumo curto:

- branch/commit atual e o que está aplicado no working tree;
- arquivos alterados e por quê;
- comandos executados e resultado real (não invente saída);
- caveats e próximos passos acionáveis;
- se mexeu em container em execução, informe estado final (Up/parado) e porta/endpoint esperado.

Sessões futuras devem conseguir continuar lendo `git log`, `docs/TODO.md` e este guia — sem depender de memória de chat.
