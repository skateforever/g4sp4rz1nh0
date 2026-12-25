# Contributing to g4sp4rz1nh0

This document is g4sp4rz1nh0's collaboration playbook: how to propose, review, and land a change so that someone else — or you in a future session with no memory of this one — can continue without re-deriving context. It assumes you have read [`docs/g4sp4rz1nh0_how_works_en-us.md`](g4sp4rz1nh0_how_works_en-us.md) and [`docs/SEQUENCE-DIAGRAM-en-us.md`](SEQUENCE-DIAGRAM-en-us.md).

## 1. There is already a contract — use it, don't reinvent it

Before writing code, read §8 “Extension points overview” in the sequence diagram. The base contract is:

| # | Change | Register in |
|---|---|---|
| ① | Configuration variable | `conf.d/g4sp4rz1nh0_<area>.conf` + `support/templates/<file>.example` + central validation |
| ② | CLI option | `functions/menu.sh` (`g4sp4rz1nh0_options`, `_*_modes`, `_*_types` arrays + parser) + `functions/usage.sh` + `functions/check_execution.sh` |
| ③ | New component/service | `functions/<name>.sh` + `sources/<name>.sh` (when rendering config) + entry source list + `functions/run.sh` + PID/stop tracking |
| ④ | New mode/collector | `functions/run.sh` + conf + validation + summary/status + docs + tests |

Do not create parallel option lists, config copies, or alternate loading paths. Options live only in `functions/menu.sh`; configuration is read only through `source_g4sp4rz1nh0_config`; templates are copied manually by the user.

## 2. Bash and portability rules

- The host may be macOS with `/bin/bash` 3.2. Do not use `declare -A`, `mapfile`, `local -A`, `${var,,}`, or `${var^^}`.
- Config colors use `\033` (not `\e`) and help functions must not use a heredoc inside `$(...)` (it prints literal escapes on bash 3.2). Prefer real escape colors `$'\033[33m'` in help.
- Randomness uses the `random_shuffle`, `random_line`, `random_int` helpers in `functions/utils.sh` (portable bash + awk/sort/cut); do not introduce GNU-only `shuf` or `sort -R`.
- Prefer `awk`, `sed`, and POSIX utilities; test with `/bin/bash` and, when relevant, simulate a `PATH` without GNU coreutils.
- Keep comments short and explain why; do not inflate line counts or reformat existing style for taste.

## 3. Configuration and templates

- Every new knob goes in **one** functional `conf.d/` file (`core`, `remote`, `haproxy`, `privoxy`, `dns`, `tor`, `external_proxies`) and its matching `.example`.
- `tests/test_config.sh::test_conf_files_match_templates()` requires byte-for-byte equality between `conf.d/X.conf` and `support/templates/X.conf.example`; edit both before committing.
- Preflight (`check_config_files`) only alerts and prints the manual `cp`; never auto-copy templates.
- Derived values (timeouts, health-check Host, etc.) live in `sources/`/`functions/`, not in conf.
- Add validation in `validate_g4sp4rz1nh0_config` for ports/ranges/enums/booleans/URLs; aggregate errors with collector-style banner/colors and exit 1, without rejecting the default config.
- Secrets never go to git: `HCLOUD_TOKEN`, `.control_password`, VPN configs, `support/proxies/`. `support/proxies/validated.txt` is chmod 600 and gitignored.
- The stats password is redacted by default (`redact_stats_password="yes"`); new status/log output must use `stats_password_display`/`stats_password_redacted_hint`.

## 4. CLI and help

- Add the option/alias in `functions/menu.sh` (`g4sp4rz1nh0_options`, `g4sp4rz1nh0_option_takes_value`, `menu()`).
- Document it in `functions/usage.sh` in collector style: `Basic usage:`, `Options: `, `Notes:`, aligned columns, without breaking wrapper help (`g4sp4rz1nh0-docker` reuses `g4sp4rz1nh0_usage_body with-docker`).
- Requirement/conflict rules go in `functions/check_execution.sh`; preserve relaxing `-i/-c/-re` in `-pm external`.
- New wrapper options: implement in `g4sp4rz1nh0-docker` and update the help note without duplicating the help body.

## 5. Lifecycle and PIDs

- Every background process needs a trackable PID under the runtime tree: `register_runtime_pid "<name>" "$!"` in `functions/run.sh` or its own pidfile (Privoxy `--pidfile`, HAProxy `-p`, TOR `PidFile`, `pids/dnsdist.pid`).
- `stop_g4sp4rz1nh0` collects tracked PIDs, sends `TERM`, waits ~2s, then `KILL` only survivors. Do not use a broad `pkill`.
- If the component writes config, create its directory in `create_directory_structure` and add it to the runtime tree; keep HAProxy backend append-only order (TOR -> external SOCKS -> PRIVOXY backend -> TOR Privoxy -> external).
- Respect the read-only/non-root container: do not write to the mounted repo; use `/tmp/g4sp4rz1nh0` (tmpfs) and skip `$HOME` when not writable.
- In `functions/run.sh`, preserve the startup order described in the sequence diagram; any new ordering dependency must be documented there.

## 6. Review — checklist before opening/merging

- [ ] `bash -n` on every changed file.
- [ ] `/bin/bash tests/run_tests.sh` passes (without touching real `/tmp/g4sp4rz1nh0` or Docker).
- [ ] `conf.d/*.conf` and `support/templates/*.example` are in parity; missing-template preflight tested when templates change.
- [ ] No secrets in files/logs; stats password redaction preserved.
- [ ] Entry and wrapper help: `./g4sp4rz1nh0 -h` and `./g4sp4rz1nh0-docker -h` rc=0; new notes visible.
- [ ] Config changes pass `validate_g4sp4rz1nh0_config` (default and current config).
- [ ] Shellcheck has no hard errors (CI uses `--severity=error` on production).
- [ ] Docs updated: manual, sequence diagram, contributing/TODO when applicable; README when usage changes.
- [ ] No gratuitous refactor in the same commit; one topic per commit.

## 7. Done criteria

A change is done when:

1. the relevant extension-point contract was followed (registered at every required point);
2. current default behavior is byte-identical when the feature is disabled (e.g., torrc unchanged without bridges);
3. automated tests cover the happy path and at least one error case;
4. honest limits/caveats are documented (e.g., missing real HAProxy, VPS, or `tor --verify-config` test);
5. the working tree is clean and the handoff states commit, files touched, tests run, and what remains pending.

If a real test could not run (Docker/VPS/tor unavailable), say so explicitly in the summary and record it in `docs/TODO.md`; never claim something was validated when it was only stub-tested.

## 8. Session handoff

When finishing, leave a short summary:

- current branch/commit and what is applied in the working tree;
- changed files and why;
- commands executed and actual results (never invent output);
- caveats and actionable next steps;
- if you touched a running container, state its final state (Up/stopped) and expected endpoint/port.

Future sessions should be able to continue by reading `git log`, `docs/TODO.md`, and this guide — without relying on chat memory.
