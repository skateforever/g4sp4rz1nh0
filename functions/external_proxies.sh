#!/bin/bash
#############################################################
# External proxy pool: candidates -> validation -> HAProxy    #
#                                                             #
# This file is an essential part of g4sp4rz1nh0's execution!  #
# And is responsible to get the functions:                    #
#                                                             #
#   * normalize_external_proxy_line / parse_external_proxy    #
#   * parse_external_proxy_source / load_external_proxy_candidates #
#   * external_validate_proxy_worker                          #
#   * external_proxy_validated_ttl_seconds                    #
#   * external_proxy_file_age_seconds                         #
#   * reuse_external_proxy_validated_cache                    #
#   * run_external_proxy_validation                           #
#   * count_validated_external_proxies                        #
#   * count_external_socks_direct_proxies                     #
#   * start_external_proxies                                  #
#                                                             #
# WARNING: third-party/free proxies can log, inject or break  #
# traffic and destroy opsec/anonymity — use only for tests    #
# that explicitly require them (proxy_mode external|both).    #
#                                                             #
#############################################################

# normalize_external_proxy_line <raw> — trims, ignores comments/blank lines
# and prints scheme://[user:pass@]host:port (http or socks5; bare host:port
# defaults to http://). Returns 1 when invalid/ignored.
normalize_external_proxy_line(){
    local line="$1" scheme rest creds hostport host port
    line="$(printf '%s' "${line}" | tr -d '\r' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    [[ -z "${line}" || "${line:0:1}" == "#" ]] && return 1
    if [[ "${line}" == *"://"* ]]; then
        scheme="${line%%://*}"
        rest="${line#*://}"
    else
        scheme="http"
        rest="${line}"
    fi
    scheme="$(printf '%s' "${scheme}" | tr '[:upper:]' '[:lower:]')"
    case "${scheme}" in
        http) ;;
        socks5|socks5h) scheme="socks5" ;;
        *) return 1 ;;
    esac
    rest="${rest%%/*}"
    creds=""
    if [[ "${rest}" == *"@"* ]]; then
        creds="${rest%@*}"
        hostport="${rest##*@}"
    else
        hostport="${rest}"
    fi
    host="${hostport%:*}"
    port="${hostport##*:}"
    if [[ "${host}" == "${hostport}" || -z "${host}" || -z "${port}" || ! "${port}" =~ ^[0-9]+$ ]]; then
        return 1
    fi
    # Reject whitespace/extra separators that would slip through port-only checks
    # (e.g. two IP:PORT tokens on the same line).
    if [[ ! "${host}" =~ ^[A-Za-z0-9._-]+$ ]]; then
        return 1
    fi
    if [[ "${port}" -lt 1 || "${port}" -gt 65535 ]]; then
        return 1
    fi
    if [[ -n "${creds}" ]]; then
        printf '%s://%s@%s:%s\n' "${scheme}" "${creds}" "${host}" "${port}"
    else
        printf '%s://%s:%s\n' "${scheme}" "${host}" "${port}"
    fi
}

# parse_external_proxy <normalized_proxy> — sets globals ep_scheme, ep_creds,
# ep_host, ep_port, ep_hostport.
parse_external_proxy(){
    local proxy="$1" rest
    ep_scheme="${proxy%%://*}"
    rest="${proxy#*://}"
    ep_creds=""
    if [[ "${rest}" == *"@"* ]]; then
        ep_creds="${rest%@*}"
        ep_hostport="${rest##*@}"
    else
        ep_hostport="${rest}"
    fi
    ep_host="${ep_hostport%:*}"
    ep_port="${ep_hostport##*:}"
    return 0
}

# parse_external_proxy_source <entry> — splits an external_proxy_sources entry
# into ep_source_scheme (optional "http"/"socks5" prefix, empty = auto/http for
# bare lines) and ep_source_target (URL or local file path). Entry syntax:
#   https://site/list.txt        (bare host:port lines -> http://)
#   socks5|https://site/list.txt (bare host:port lines -> socks5://)
#   socks5|/path/to/list.txt     (local file with the same convention)
parse_external_proxy_source(){
    local entry="$1" prefix
    ep_source_scheme=""
    ep_source_target="${entry}"
    if [[ "${entry}" == *"|"* ]]; then
        prefix="${entry%%|*}"
        case "${prefix}" in
            http|socks5)
                ep_source_scheme="${prefix}"
                ep_source_target="${entry#*|}"
                ;;
        esac
    fi
}

# append_external_proxy_candidates_from_file <file> <scheme_hint> <out_file>
# — extracts proxies from a downloaded/local list file and appends normalized
# entries to <out_file>. Handles plain text lists (one proxy per line, including
# user:pass@host:port), JSON/CSV-ish lines with embedded proxies, and simple
# HTML tables (<td>IP</td><td>PORT</td> becomes IP:PORT). Explicit schemes in
# the content win over the source hint; bare host:port uses <scheme_hint> when
# provided, otherwise http://.
append_external_proxy_candidates_from_file(){
    local file="$1" hint="${2:-}" out_file="$3"
    local pre_file="${out_file}.pre"
    local line norm tokens token token_clean
    # Flatten simple HTML tables so adjacent IP/port cells become IP:PORT.
    if ! sed -E -e 's#</t[dh]>[[:space:]]*<t[dh][^>]*>#:#g' -e 's#<[^>]*># #g' "${file}" > "${pre_file}" 2>/dev/null; then
        cp "${file}" "${pre_file}" 2>/dev/null || return 1
    fi
    while IFS= read -r line || [[ -n "${line}" ]]; do
        line="$(printf '%s' "${line}" | tr -d '\r' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
        [[ -z "${line}" || "${line:0:1}" == "#" ]] && continue
        # Whole-line forms first: preserves bare user:pass@host:port and exact lines.
        if [[ -n "${hint}" && "${line}" != *"://"* ]]; then
            if norm="$(normalize_external_proxy_line "${hint}://${line}")"; then
                printf '%s\n' "${norm}" >> "${out_file}"
                continue
            fi
        fi
        if norm="$(normalize_external_proxy_line "${line}")"; then
            printf '%s\n' "${norm}" >> "${out_file}"
            continue
        fi
        # Arbitrary text/HTML/JSON/CSV line: extract embedded proxy URLs and IP:port tokens.
        tokens="$(printf '%s\n' "${line}" | grep -Eo '(https?|socks5h?)://[^[:space:]"<>]+|([0-9]{1,3}\.){3}[0-9]{1,3}:[0-9]{1,5}' 2>/dev/null || true)"
        [[ -z "${tokens}" ]] && continue
        while IFS= read -r token; do
            [[ -z "${token}" ]] && continue
            token_clean="$(printf '%s' "${token}" | sed -e "s/[.,;)'\"\`>]*$//")"
            [[ -z "${token_clean}" ]] && continue
            if [[ "${token_clean}" == *"://"* ]]; then
                norm="$(normalize_external_proxy_line "${token_clean}")" || continue
            elif [[ -n "${hint}" ]]; then
                norm="$(normalize_external_proxy_line "${hint}://${token_clean}")" || continue
            else
                norm="$(normalize_external_proxy_line "${token_clean}")" || continue
            fi
            printf '%s\n' "${norm}" >> "${out_file}"
        done <<< "${tokens}"
    done < "${pre_file}"
    rm -f "${pre_file}" 2>/dev/null
    return 0
}

# load_external_proxy_candidates — gathers candidates from external_proxies_file
# plus every external_proxy_sources entry (remote site URL via curl or local
# file), normalizes/dedupes them and writes ${external_proxies_candidates_file}.
# Returns 1 when nothing valid.
load_external_proxy_candidates(){
    local candidates_file="${external_proxies_candidates_file}"
    local raw_tmp="${external_proxies_candidates_file}.raw"
    local source entry count=0 total_before_cap=0 max_candidates
    local source_files=() source_file idx=0
    mkdir -p "$(dirname "${candidates_file}")" 2>/dev/null
    if [[ ! -r "${external_proxies_file}" && "${#external_proxy_sources[@]}" -eq 0 ]]; then
        message_error "No external proxy list found: ${external_proxies_file}"
        message_info "Copy support/templates/proxies.txt.example to ${external_proxies_file}, fill it (or use -pl <file> / external_proxy_sources in conf) and rerun."
        return 1
    fi
    if [[ -r "${external_proxies_file}" ]]; then
        source_file="${external_proxies_candidates_file}.src_${idx}"
        idx=$((idx + 1))
        : > "${source_file}"
        append_external_proxy_candidates_from_file "${external_proxies_file}" "" "${source_file}"
        if [[ -s "${source_file}" ]]; then
            source_files+=("${source_file}")
        else
            rm -f "${source_file}" 2>/dev/null
        fi
    fi
    for source in "${external_proxy_sources[@]}"; do
        [[ -z "${source}" ]] && continue
        parse_external_proxy_source "${source}"
        entry="${ep_source_target}"
        source_file="${external_proxies_candidates_file}.src_${idx}"
        : > "${source_file}" 2>/dev/null
        case "${entry}" in
            http://*|https://*)
                if curl -fsSL --connect-timeout "${external_proxy_validation_timeout:-8}" --max-time "${external_proxy_validation_timeout:-8}" "${entry}" -o "${raw_tmp}" 2>/dev/null; then
                    append_external_proxy_candidates_from_file "${raw_tmp}" "${ep_source_scheme}" "${source_file}"
                else
                    message_error "Could not fetch external proxy source ${entry} (skipped)."
                fi
                rm -f "${raw_tmp}" 2>/dev/null
                ;;
            *)
                if [[ -r "${entry}" ]]; then
                    append_external_proxy_candidates_from_file "${entry}" "${ep_source_scheme}" "${source_file}"
                else
                    message_error "External proxy source file not readable: ${entry} (skipped)."
                fi
                ;;
        esac
        if [[ -s "${source_file}" ]]; then
            source_files+=("${source_file}")
            idx=$((idx + 1))
        else
            rm -f "${source_file}" 2>/dev/null
        fi
    done
    : > "${candidates_file}"
    if [[ "${#source_files[@]}" -gt 0 ]]; then
        # Round-robin across local file + every source so the candidate cap is
        # shared across HTTP and SOCKS5 lists instead of taking only the first
        # (often huge) HTTP list.
        awk 'FNR == 1 { f++ } { line[f, FNR] = $0; if (FNR > max) max = FNR } END { for (n = 1; n <= max; n++) for (j = 1; j <= f; j++) if ((j, n) in line) print line[j, n] }' "${source_files[@]}" | awk '!seen[$0]++' > "${candidates_file}"
        for source_file in "${source_files[@]}"; do
            rm -f "${source_file}" 2>/dev/null
        done
        count="$(grep -c . "${candidates_file}" 2>/dev/null)"
        count="${count:-0}"
    fi
    if [[ "${count}" -eq 0 ]]; then
        message_error "No valid proxy lines found in candidate list/sources."
        message_info "Expected lines: http://[user:pass@]host:port or socks5://[user:pass@]host:port (see support/templates/proxies.txt.example)."
        return 1
    fi
    total_before_cap="${count}"
    max_candidates="${external_proxy_max_candidates:-0}"
    if [[ "${max_candidates}" =~ ^[0-9]+$ && "${max_candidates}" -gt 0 && "${count}" -gt "${max_candidates}" ]]; then
        head -n "${max_candidates}" "${candidates_file}" > "${candidates_file}.cap" && mv -f "${candidates_file}.cap" "${candidates_file}"
        count="${max_candidates}"
        message_info "External proxy candidate cap: ${count} of ${total_before_cap} (external_proxy_max_candidates)"
    fi
    external_proxy_candidate_count="${count}"
    message_info "External proxy candidates: ${count}"
    echo "       file    : ${external_proxies_file}"
    echo "       sources : ${#external_proxy_sources[@]}"
    return 0
}

# external_validate_proxy_worker <index> <proxy> <result_dir> — probes one
# candidate <attempts> times through curl; a proxy passes when at least
# <required_success> attempts return HTTP 1xx-3xx through the validation URL
# and average latency <= external_proxy_max_latency_ms (0 disables). Writes
# "<latency_ms>|||<proxy>" to <result_dir>/result_<index> on success.
external_validate_proxy_worker(){
    local idx="$1" proxy="$2" result_dir="$3"
    local attempts="${external_proxy_validation_attempts:-2}"
    local required="${external_proxy_validation_required_success:-2}"
    local timeout="${external_proxy_validation_timeout:-8}"
    local url="${external_proxy_validation_url}"
    local max_ms="${external_proxy_max_latency_ms:-0}"
    local curl_proxy out rc code t ms success=0 sum=0 i avg
    [[ "${attempts}" =~ ^[0-9]+$ && "${attempts}" -gt 0 ]] || attempts=1
    [[ "${required}" =~ ^[0-9]+$ && "${required}" -gt 0 ]] || required="${attempts}"
    [[ "${required}" -gt "${attempts}" ]] && required="${attempts}"
    curl_proxy="${proxy}"
    case "${curl_proxy}" in
        socks5://*) curl_proxy="socks5h://${curl_proxy#socks5://}" ;;
    esac
    for ((i = 0; i < attempts; i++)); do
        out="$(curl -sS -o /dev/null --max-time "${timeout}" --connect-timeout "${timeout}" --proxy "${curl_proxy}" -w '%{http_code} %{time_total}' "${url}" 2>/dev/null)"
        rc=$?
        if [[ "${rc}" -eq 0 ]]; then
            code="${out%% *}"
            t="${out##* }"
            if [[ "${code}" =~ ^[1-3][0-9][0-9]$ ]]; then
                ms="$(awk -v t="${t}" 'BEGIN{printf "%d", t*1000}')"
                success=$((success + 1))
                sum=$((sum + ms))
            fi
        fi
        if [[ $((success + attempts - i - 1)) -lt "${required}" ]]; then
            break
        fi
    done
    if [[ "${success}" -lt "${required}" ]]; then
        return 1
    fi
    avg=$((sum / success))
    if [[ "${max_ms}" =~ ^[0-9]+$ && "${max_ms}" -gt 0 && "${avg}" -gt "${max_ms}" ]]; then
        return 1
    fi
    printf '%s|||%s\n' "${avg}" "${proxy}" > "${result_dir}/result_${idx}"
    return 0
}

# external_proxy_validated_ttl_seconds — parse external_proxy_validated_ttl
# (seconds with optional "s" suffix; 0 = no expiry). Invalid/empty = 1800.
external_proxy_validated_ttl_seconds(){
    local ttl="${external_proxy_validated_ttl:-1800s}"
    ttl="${ttl%s}"
    if [[ ! "${ttl}" =~ ^[0-9]+$ ]]; then
        ttl=1800
    fi
    printf '%s' "${ttl}"
}

# external_proxy_file_age_seconds <file> — seconds since the file mtime
# (portable stat: BSD/macOS -f %m, GNU -c %Y); 0 when unknown/future.
external_proxy_file_age_seconds(){
    local file="$1" mtime now
    mtime="$(stat -f '%m' "${file}" 2>/dev/null || stat -c '%Y' "${file}" 2>/dev/null)"
    [[ "${mtime}" =~ ^[0-9]+$ ]] || { printf '0'; return 0; }
    now="$(date +%s)"
    if [[ "${now}" -gt "${mtime}" ]]; then
        printf '%s' "$((now - mtime))"
    else
        printf '0'
    fi
}

# reuse_external_proxy_validated_cache — cache hit when
# external_proxy_reuse_validated="yes" and the validated list is younger than
# external_proxy_validated_ttl. The runtime copy is seeded from
# external_proxies_host_validated_file when missing (temp tree wiped at start;
# also readable inside the read-only container). Fills
# external_proxy_validated_count and returns 0 on hit, 1 otherwise.
reuse_external_proxy_validated_cache(){
    local src="" count age ttl
    [[ "${external_proxy_reuse_validated:-no}" == "yes" ]] || return 1
    if [[ -s "${external_proxies_validated_file}" ]]; then
        src="${external_proxies_validated_file}"
    elif [[ -n "${external_proxies_host_validated_file}" && -s "${external_proxies_host_validated_file}" ]]; then
        mkdir -p "$(dirname "${external_proxies_validated_file}")" 2>/dev/null
        if cp -p "${external_proxies_host_validated_file}" "${external_proxies_validated_file}" 2>/dev/null; then
            chmod 600 "${external_proxies_validated_file}" 2>/dev/null
            src="${external_proxies_validated_file}"
        fi
    fi
    [[ -n "${src}" ]] || return 1
    count="$(grep -c . "${src}" 2>/dev/null)"
    count="${count:-0}"
    [[ "${count}" -gt 0 ]] || return 1
    age="$(external_proxy_file_age_seconds "${src}")"
    ttl="$(external_proxy_validated_ttl_seconds)"
    if [[ "${ttl}" -ne 0 && "${age}" -gt "${ttl}" ]]; then
        return 1
    fi
    external_proxy_validated_count="${count}"
    if [[ "${ttl}" -eq 0 ]]; then
        message_info "Reusing validated external proxy cache: ${count} proxies (age ${age}s, no expiry)"
    else
        message_info "Reusing validated external proxy cache: ${count} proxies (age ${age}s, ttl ${ttl}s)"
    fi
    message_info "Validated list: ${external_proxies_validated_file}"
    return 0
}

# run_external_proxy_validation [force] — loads candidates, runs the validation
# pool and writes only working proxies (sorted by latency) to
# ${external_proxies_validated_file} (plus host copy when writable). Used by
# the standalone --validate-proxies mode (passes "force" to skip the cache).
run_external_proxy_validation(){
    local force="${1:-}"
    if [[ "${force}" != "force" ]] && reuse_external_proxy_validated_cache; then
        return 0
    fi
    local workdir="${g4sp4rz1nh0_dir_temp_files}/proxies_validation"
    if ! command -v curl > /dev/null 2>&1; then
        message_error "curl not found — it is required to validate external proxies."
        return 1
    fi
    mkdir -p "${g4sp4rz1nh0_dir_temp_files}" 2>/dev/null
    chmod 700 "${g4sp4rz1nh0_dir_temp_files}" 2>/dev/null
    if ! load_external_proxy_candidates; then
        return 1
    fi
    rm -rf "${workdir}" 2>/dev/null
    mkdir -p "${workdir}" || return 1

    local proxies line
    proxies=()
    while IFS= read -r line || [[ -n "${line}" ]]; do
        [[ -n "${line}" ]] && proxies+=("${line}")
    done < "${external_proxies_candidates_file}"
    local total="${#proxies[@]}"
    local workers="${external_proxy_validation_workers:-10}"
    [[ "${workers}" =~ ^[0-9]+$ && "${workers}" -gt 0 ]] || workers=10

    message_info "Validating ${total} candidates (${external_proxy_validation_attempts} attempt(s), required ${external_proxy_validation_required_success}, workers ${workers})"
    echo "       url     : ${external_proxy_validation_url}"
    local start=0 end i pids pid
    while [[ "${start}" -lt "${total}" ]]; do
        end=$((start + workers))
        [[ "${end}" -gt "${total}" ]] && end="${total}"
        pids=""
        for ((i = start; i < end; i++)); do
            external_validate_proxy_worker "$((i + 1))" "${proxies[$i]}" "${workdir}" &
            pids="${pids} $!"
        done
        for pid in ${pids}; do
            wait "${pid}" 2>/dev/null
        done
        start="${end}"
    done

    local result_found="" result_file
    for result_file in "${workdir}"/result_*; do
        if [[ -f "${result_file}" ]]; then
            result_found="yes"
            break
        fi
    done
    : > "${external_proxies_validated_file}"
    if [[ -n "${result_found}" ]]; then
        cat "${workdir}"/result_* 2>/dev/null | sort -t'|' -k1,1n | awk -F'\\|\\|\\|' '{print $2}' > "${external_proxies_validated_file}"
    fi
    local validated_count
    validated_count="$(grep -c . "${external_proxies_validated_file}" 2>/dev/null)"
    external_proxy_validated_count="${validated_count:-0}"
    rm -rf "${workdir}" 2>/dev/null

    if [[ "${external_proxy_validated_count}" -eq 0 ]]; then
        message_error "No working external proxy found (0/${total}) — check candidates, validation URL (${external_proxy_validation_url}) and timeouts."
        return 1
    fi
    message_ok "External proxies validated: ${external_proxy_validated_count}/${total} working (max latency ${external_proxy_max_latency_ms}ms)"
    message_info "Validated list: ${external_proxies_validated_file}"
    if [[ -n "${external_proxies_host_validated_file}" ]]; then
        local host_dir
        host_dir="$(dirname "${external_proxies_host_validated_file}")"
        if mkdir -p "${host_dir}" 2>/dev/null && cp -p "${external_proxies_validated_file}" "${external_proxies_host_validated_file}" 2>/dev/null; then
            chmod 600 "${external_proxies_host_validated_file}" 2>/dev/null
            message_info "Host validated list saved"
            echo "       ${external_proxies_host_validated_file}"
        fi
    fi
    return 0
}

# count_validated_external_proxies — number of validated proxies that will be
# activated (capped by external_proxy_max_active).
count_validated_external_proxies(){
    local total max
    total="$(grep -c . "${external_proxies_validated_file}" 2>/dev/null)"
    total="${total:-0}"
    max="${external_proxy_max_active:-0}"
    if [[ "${max}" =~ ^[0-9]+$ && "${max}" -gt 0 && "${total}" -gt "${max}" ]]; then
        total="${max}"
    fi
    printf '%s' "${total}"
}

# count_external_socks_direct_proxies — validated SOCKS5 proxies without
# credentials can also be added directly to the HAProxy SOCKS backend.
count_external_socks_direct_proxies(){
    local proxy count=0 active=0 max="${external_proxy_max_active:-0}"
    [[ -s "${external_proxies_validated_file}" ]] || { printf '0'; return 0; }
    while IFS= read -r proxy || [[ -n "${proxy}" ]]; do
        [[ -z "${proxy}" ]] && continue
        if [[ "${max}" =~ ^[0-9]+$ && "${max}" -gt 0 && "${active}" -ge "${max}" ]]; then
            break
        fi
        active=$((active + 1))
        parse_external_proxy "${proxy}"
        if [[ "${ep_scheme}" == "socks5" && -z "${ep_creds}" ]]; then
            count=$((count + 1))
        fi
    done < "${external_proxies_validated_file}"
    printf '%s' "${count}"
}

# add_external_socks_backend_servers — appends validated no-auth SOCKS5
# proxies directly to the HAProxy SOCKS backend. Must run after TOR server
# lines and before add_haproxy_privoxy_backend (append-only config file).
add_external_socks_backend_servers(){
    [[ "${external_enabled}" == "yes" && "${haproxy_enable_socks_frontend}" == "yes" ]] || return 0
    local idx=0 proxy max="${external_proxy_max_active:-0}"
    [[ -s "${external_proxies_validated_file}" ]] || return 0
    while IFS= read -r proxy || [[ -n "${proxy}" ]]; do
        [[ -z "${proxy}" ]] && continue
        if [[ "${max}" =~ ^[0-9]+$ && "${max}" -gt 0 && "${idx}" -ge "${max}" ]]; then
            break
        fi
        idx=$((idx + 1))
        parse_external_proxy "${proxy}"
        if [[ "${ep_scheme}" == "socks5" && -z "${ep_creds}" ]]; then
            add_haproxy_external_socks_server "${idx}" "${ep_host}" "${ep_port}"
        fi
    done < "${external_proxies_validated_file}"
    return 0
}

# start_external_proxies — starts one Privoxy per active validated proxy
# (HTTP frontend: external HTTP proxy via `forward`, external SOCKS5 proxy
# via `forward-socks5` with optional user:pass auth). No-auth SOCKS5 proxies
# are added directly to the SOCKS backend by add_external_socks_backend_servers.
start_external_proxies(){
    [[ "${external_enabled}" == "yes" ]] || return 0
    external_proxy_active_count=0
    external_proxy_socks_direct_count=0
    local idx=0 proxy max="${external_proxy_max_active:-0}"
    local creds_part b64 action_name action_file
    external_privoxy_current_port="${external_privoxy_start_port}"
    while IFS= read -r proxy || [[ -n "${proxy}" ]]; do
        [[ -z "${proxy}" ]] && continue
        if [[ "${max}" =~ ^[0-9]+$ && "${max}" -gt 0 && "${idx}" -ge "${max}" ]]; then
            break
        fi
        idx=$((idx + 1))
        parse_external_proxy "${proxy}"
        external_privoxy_current_instance="${idx}"
        privoxy_current_instance="${idx}"
        external_privoxy_current_port=$((external_privoxy_current_port + 1))
        check_port_available "${external_privoxy_current_port}"
        external_privoxy_current_port="${next_port_available}"
        external_privoxy_actionsfile=""
        creds_part=""
        [[ -n "${ep_creds}" ]] && creds_part="${ep_creds}@"

        if [[ "${ep_scheme}" == "socks5" ]]; then
            external_privoxy_forward_line="forward-socks5 / ${creds_part}${ep_host}:${ep_port} ."
            if [[ -z "${ep_creds}" ]]; then
                external_proxy_socks_direct_count=$((external_proxy_socks_direct_count + 1))
            fi
        else
            external_privoxy_forward_line="forward / ${ep_host}:${ep_port}"
            if [[ -n "${ep_creds}" ]]; then
                b64="$(printf '%s' "${ep_creds}" | base64 | tr -d '\n')"
                action_name="privoxy_ext_${idx}.action"
                action_file="${privoxy_dir_temp_files}/${action_name}"
                printf '{ +add-header{Proxy-Authorization: Basic %s} }\n/\n' "${b64}" > "${action_file}"
                chmod 600 "${action_file}" 2>/dev/null
                external_privoxy_actionsfile="${action_name}"
            fi
        fi

        local cfg_file="${privoxy_dir_temp_files}/privoxy_ext_${idx}.cfg"
        if ! privoxy_external_config_body > "${cfg_file}"; then
            message_error "Could not create external proxy privoxy config ${cfg_file}."
            exit 1
        fi
        add_haproxy_external_privoxy_server "${idx}" "${external_privoxy_current_port}"
        # Privoxy's --pidfile is under the runtime tree (tracked by stop).
        "${privoxy_path}" --pidfile "${privoxy_dir_temp_files}/privoxy_ext_${idx}.pid" "${cfg_file}" >> "${g4sp4rz1nh0_startup_log}" 2>&1 &
        disown 2>/dev/null
        external_proxy_active_count=$((external_proxy_active_count + 1))
    done < "${external_proxies_validated_file}"
    message_info "External proxies active: ${external_proxy_active_count} (SOCKS5 direct: ${external_proxy_socks_direct_count})"
}
