#!/bin/bash
#############################################################
# This file is an essential part of g4sp4rz1nh0's execution! #
# And is responsible to get the functions:                  #
#                                                           #
#   * banner                                                #
#   * reset_vars                                            #
#   * validate_g4sp4rz1nh0_config                           #
#   * check_port_available / port_is_in_use                 #
#   * prepare_runtime_secrets / load_control_password       #
#   * configure_shell_proxy                                 #
#   * random_shuffle / random_line / random_int             #
#                                                           #
#############################################################

banner(){
cat <<'EOF'
                       __ __                __ __               ___        __     ____
               ____ _ / // /  _____ ____   / // /  _____ ____  <  /____   / /_   / __ \
              / __ `// // /_ / ___// __ \ / // /_ / ___//_  /  / // __ \ / __ \ / / / /
             / /_/ //__  __/(__  )/ /_/ //__  __// /     / /_ / // / / // / / // /_/ /
             \__, /   /_/  /____// .___/   /_/  /_/     /___//_//_/ /_//_/ /_/ \____/
            /____/              /_/

                                                                          by skate4ever

EOF
}

# Always reset the variables to run the g4sp4rz1nh0
reset_vars(){
    unset countries countries_check
    unset instances_per_country instances_check
    unset relay_enforcing_mode relay_enforcing_check
    unset infra_check kill_check watchdog_check renew_circuits_check
    unset shutdown_check hold_check args_count status_check status_loop_check
    unset remote_master_check
    unset load_balancing_algorithm haproxy_http_reuse
    unset proxy_mode proxy_mode_check proxy_list_check validate_proxies_check
    unset external_proxy_validated_count external_proxy_active_count external_proxy_socks_direct_count
    unset external_privoxy_backend_created
    unset haproxy_enable_socks_frontend haproxy_enable_http_frontend tor_enabled external_enabled
    unset my_country_list
    unset rand_pass tor_pass
    unset tor_current_instance tor_current_socks_port tor_current_control_port tor_current_dns_port
    unset torrc_strict_nodes tor_total_instances
    unset privoxy_current_instance privoxy_current_port privoxy_current_tor_socks_port
    unset next_port_available tor_expect_control_port
}

# Ordered list of the functional configuration files under conf.d/. Both the
# entry script and g4sp4rz1nh0-docker source them through
# source_g4sp4rz1nh0_config; keep core first (it defines the runtime paths
# used by the files that follow) and every file's .example template in
# support/templates named <file>.example.
g4sp4rz1nh0_config_files=(
    g4sp4rz1nh0_core.conf
    g4sp4rz1nh0_remote.conf
    g4sp4rz1nh0_haproxy.conf
    g4sp4rz1nh0_privoxy.conf
    g4sp4rz1nh0_dns.conf
    g4sp4rz1nh0_tor.conf
    g4sp4rz1nh0_external_proxies.conf
)

# source_g4sp4rz1nh0_config <repo_path> — source every file in the ordered
# list above (quietly skips nothing; callers run check_config_files first).
source_g4sp4rz1nh0_config(){
    local repo_path="$1"
    local red_f="\033[31m" yellow_f="\033[33m" reset_f="\033[0m"
    local name dest
    for name in "${g4sp4rz1nh0_config_files[@]}"; do
        dest="${repo_path}/conf.d/${name}"
        if [[ ! -s "${dest}" ]]; then
            echo -e "${yellow_f}$(date +"%d/%m/%Y %H:%M")${reset_f} ${red_f}>>${reset_f} Missing configuration file: ${yellow_f}${dest}${reset_f}"
            return 1
        fi
        source "${dest}"
    done
    return 0
}

# check_config_files <repo_path> — preflight check for the required
# configuration files inside conf.d/. When one is missing, prints an alert
# listing every missing file, the support/templates/*.example template that
# fills it and the exact cp command to copy it into conf.d before running.
# Returns 1 when something is missing (callers exit), 0 otherwise.
check_config_files(){
    local repo_path="$1"
    local red_f="\033[31m" yellow_f="\033[33m" reset_f="\033[0m"
    local missing=()
    local name dest template i
    for name in "${g4sp4rz1nh0_config_files[@]}"; do
        dest="${repo_path}/conf.d/${name}"
        [[ -s "${dest}" ]] || missing+=("${name}" "${name}.example")
    done
    if [[ "${#missing[@]}" -eq 0 ]]; then
        return 0
    fi
    echo -e "${yellow_f}$(date +"%d/%m/%Y %H:%M")${reset_f} ${red_f}>>${reset_f} ${red_f}Missing configuration file(s) in conf.d — g4sp4rz1nh0 cannot run without them:${reset_f}"
    for ((i = 0; i < ${#missing[@]}; i += 2)); do
        name="${missing[$i]}"
        template="${missing[$((i + 1))]}"
        echo -e "    - ${yellow_f}conf.d/${name}${reset_f} (template: support/templates/${template})"
        if [[ -s "${repo_path}/support/templates/${template}" ]]; then
            echo -e "        cp \"${repo_path}/support/templates/${template}\" \"${repo_path}/conf.d/${name}\""
        else
            echo -e "        ${red_f}template support/templates/${template} also missing${reset_f}"
        fi
    done
    echo -e "  Reference config templates available in support/templates:"
    for template in g4sp4rz1nh0_core.conf.example g4sp4rz1nh0_remote.conf.example g4sp4rz1nh0_haproxy.conf.example g4sp4rz1nh0_privoxy.conf.example g4sp4rz1nh0_dns.conf.example g4sp4rz1nh0_tor.conf.example g4sp4rz1nh0_external_proxies.conf.example proxies.txt.example; do
        [[ -f "${repo_path}/support/templates/${template}" ]] && echo -e "    - support/templates/${template}"
    done
    echo -e "  Copy the needed configuration file(s) into conf.d and rerun.\\n"
    return 1
}

# validate_g4sp4rz1nh0_config — preflight validation of the values loaded from
# conf.d + env overrides. Checks ports (1-65535, no collisions among the five
# published endpoints), numeric settings, {CC} country lists, proxy_mode,
# yes/no booleans and http(s) validation/source URLs. Prints every problem
# with the collector-style banner and returns 1 (callers exit 1).
validate_g4sp4rz1nh0_config(){
    local red_f="\033[31m" yellow_f="\033[33m" reset_f="\033[0m"
    local errors=()
    local var val spec rest token entry prefix num i
    local seen_vars=() seen_vals=()

    # integer settings: "var min max" (empty is invalid)
    local numeric_specs=(
        "minimum_timeout 1 86400"
        "tor_ready_timeout 0 86400"
        "haproxy_master_client_timeout 1 86400"
        "haproxy_health_check_max_fail 1 1000"
        "haproxy_health_check_min_success_http 1 1000"
        "haproxy_health_check_min_success_socks 1 1000"
        "retries 0 10000"
        "max_concurrent_request 1 100000"
        "status_show_interval 0 86400"
        "keep_same_country_for_at_least 1 86400"
        "change_country_interval 1 86400"
        "tor_circuit_build_timeout 1 3600"
        "tor_circuits_available_timeout 1 3600"
        "tor_circuit_stream_timeout 1 3600"
        "tor_new_circuit_period 1 86400"
        "tor_max_circuit_dirtiness 1 86400"
        "tor_max_client_circuits_pending 1 100000"
        "external_proxy_validation_attempts 1 100"
        "external_proxy_validation_required_success 1 100"
        "external_proxy_validation_timeout 1 600"
        "external_proxy_validation_workers 1 1000"
        "external_proxy_max_latency_ms 0 600000"
        "external_proxy_max_active 0 65535"
        "external_proxy_max_candidates 0 100000000"
    )
    for spec in "${numeric_specs[@]}"; do
        var="${spec%% *}"
        rest="${spec#* }"
        val="${!var}"
        if [[ -z "${val}" ]]; then
            errors+=("${var} is empty (must be an integer, ${rest// /-})")
            continue
        fi
        if [[ ! "${val}" =~ ^[0-9]+$ ]]; then
            errors+=("${var}=\"${val}\" is not an integer")
            continue
        fi
        num=$((10#${val}))
        if (( num < ${rest%% *} || num > ${rest#* } )); then
            errors+=("${var}=${val} is out of range (${rest// /-})")
        fi
    done

    # CLI-only values: empty at preflight unless set; when present, positive.
    for var in countries instances_per_country; do
        val="${!var}"
        [[ -z "${val}" ]] && continue
        if [[ ! "${val}" =~ ^[0-9]+$ ]] || (( 10#${val} < 1 )); then
            errors+=("${var}=\"${val}\" must be a positive integer")
        fi
    done

    # published endpoints: integer 1-65535 and pairwise distinct
    local port_vars=(haproxy_master_socks_port haproxy_master_proxy_port haproxy_master_proxy_stat_port dns_lb_port dns_lb_host_port)
    for var in "${port_vars[@]}"; do
        val="${!var}"
        if [[ -z "${val}" ]]; then
            errors+=("${var} is empty (must be a port 1-65535)")
            continue
        fi
        if [[ ! "${val}" =~ ^[0-9]+$ ]]; then
            errors+=("${var}=\"${val}\" is not an integer port")
            continue
        fi
        num=$((10#${val}))
        if (( num < 1 || num > 65535 )); then
            errors+=("${var}=${val} is out of port range (1-65535)")
            continue
        fi
        for i in "${!seen_vars[@]}"; do
            if (( num == ${seen_vals[$i]} )); then
                errors+=("port collision: ${var}=${val} equals ${seen_vars[$i]}=${seen_vals[$i]}")
                break
            fi
        done
        seen_vars+=("${var}")
        seen_vals+=("${num}")
    done

    # other configurable ports (range only; no collision requirement)
    local extra_port_vars=(start_socks_port start_control_port start_http_tunnel_port privoxy_start_port start_dns_port external_privoxy_start_port dns_lb_advertise_port)
    for var in "${extra_port_vars[@]}"; do
        val="${!var}"
        [[ -z "${val}" && "${var}" == "dns_lb_advertise_port" ]] && continue
        if [[ -z "${val}" ]]; then
            errors+=("${var} is empty (must be a port 1-65535)")
            continue
        fi
        if [[ ! "${val}" =~ ^[0-9]+$ ]] || (( 10#${val} < 1 || 10#${val} > 65535 )); then
            errors+=("${var}=\"${val}\" is not a valid port (1-65535)")
        fi
    done

    # yes/no booleans
    local bool_vars=(change_country_onthefly dns_lb_enabled haproxy_spoof_tor_browser_headers include_security_headers_in_http_response release_tor_instance_ready_count tor_http_tunnel_enabled tor_country_datadir_cache redact_stats_password external_proxy_reuse_validated tor_use_bridges)
    for var in "${bool_vars[@]}"; do
        val="${!var}"
        if [[ "${val}" != "yes" && "${val}" != "no" ]]; then
            errors+=("${var}=\"${val}\" must be yes or no")
        fi
    done

    # validated-list cache TTL: integer seconds with optional s suffix
    val="${external_proxy_validated_ttl}"
    if [[ -z "${val}" || ! "${val}" =~ ^[0-9]+s?$ ]]; then
        errors+=("external_proxy_validated_ttl=\"${val}\" must be a number of seconds (optional s suffix)")
    fi

    # enums
    case "${proxy_mode}" in
        tor|external|both) ;;
        *) errors+=("proxy_mode=\"${proxy_mode}\" must be tor, external or both") ;;
    esac
    case "${host_proxychains_type:-http}" in
        http|socks5) ;;
        *) errors+=("host_proxychains_type=\"${host_proxychains_type}\" must be http or socks5") ;;
    esac
    if [[ -n "${relay_enforcing_mode}" ]]; then
        case "${relay_enforcing_mode}" in
            entry|exit|speed|none) ;;
            *) errors+=("relay_enforcing_mode=\"${relay_enforcing_mode}\" must be entry, exit, speed or none") ;;
        esac
    fi

    # country lists: comma-separated {CC} tokens (my_country_list also RANDOM)
    local country_lists=(entry_countries exit_countries accepted_countries blacklist_countries my_country_list)
    for var in "${country_lists[@]}"; do
        val="${!var}"
        if [[ "${var}" == "my_country_list" && "${val}" == "RANDOM" ]]; then
            continue
        fi
        if [[ -z "${val}" ]]; then
            errors+=("${var} is empty (expected comma-separated {CC} list)")
            continue
        fi
        rest="${val}"
        while :; do
            token="${rest%%,*}"
            if [[ ! "${token}" =~ ^\{[A-Z][A-Z]\}$ ]]; then
                errors+=("${var}: invalid country entry \"${token}\" (expected {CC})")
                break
            fi
            if [[ "${rest}" == *,* ]]; then
                rest="${rest#*,}"
            else
                break
            fi
        done
    done

    # validation URL: http:// or https://
    val="${external_proxy_validation_url}"
    if [[ -z "${val}" ]]; then
        errors+=("external_proxy_validation_url is empty (expected http:// or https:// URL)")
    elif [[ ! "${val}" =~ ^https?://[^[:space:]]+$ ]]; then
        errors+=("external_proxy_validation_url=\"${val}\" must be an http:// or https:// URL")
    fi
    # HAProxy health check must stay http:// (sent as a plain HTTP request line)
    val="${haproxy_health_check_url}"
    if [[ -z "${val}" ]]; then
        errors+=("haproxy_health_check_url is empty (expected http:// URL)")
    elif [[ ! "${val}" =~ ^http://[^[:space:]]+$ ]]; then
        errors+=("haproxy_health_check_url=\"${val}\" must be an http:// URL")
    fi
    # Optional external-only health check URL (empty = reuse the one above)
    val="${haproxy_health_check_url_external:-}"
    if [[ -n "${val}" && ! "${val}" =~ ^http://[^[:space:]]+$ ]]; then
        errors+=("haproxy_health_check_url_external=\"${val}\" must be empty or an http:// URL")
    fi

    # external proxy sources: [http|socks5|]http(s):// URL or local file path
    if [[ "${#external_proxy_sources[@]}" -gt 0 ]]; then
        for i in "${!external_proxy_sources[@]}"; do
            entry="${external_proxy_sources[$i]}"
            if [[ -z "${entry}" ]]; then
                errors+=("external_proxy_sources[${i}] is empty")
                continue
            fi
            rest="${entry}"
            if [[ "${rest}" == *"|"* ]]; then
                prefix="${rest%%|*}"
                case "${prefix}" in
                    http|socks5) rest="${rest#*|}" ;;
                    *)
                        errors+=("external_proxy_sources[${i}]=\"${entry}\" has invalid prefix \"${prefix}\" (use http| or socks5|)")
                        continue
                        ;;
                esac
            fi
            if [[ "${rest}" =~ ^[A-Za-z][A-Za-z0-9+.-]*:// ]]; then
                if [[ ! "${rest}" =~ ^https?://[^[:space:]]+$ ]]; then
                    errors+=("external_proxy_sources[${i}]=\"${entry}\" must be an http:// or https:// URL (or a local file path)")
                fi
            elif [[ -z "${rest}" || "${rest}" =~ [[:space:]] ]]; then
                errors+=("external_proxy_sources[${i}]=\"${entry}\" is not a valid URL or local file path")
            fi
        done
    fi

    # cross-field sanity
    if [[ "${external_proxy_validation_attempts}" =~ ^[0-9]+$ && "${external_proxy_validation_required_success}" =~ ^[0-9]+$ ]]; then
        if (( 10#${external_proxy_validation_required_success} > 10#${external_proxy_validation_attempts} )); then
            errors+=("external_proxy_validation_required_success (${external_proxy_validation_required_success}) cannot exceed external_proxy_validation_attempts (${external_proxy_validation_attempts})")
        fi
    fi

    if [[ "${#errors[@]}" -gt 0 ]]; then
        echo -e "${yellow_f}$(date +"%d/%m/%Y %H:%M")${reset_f} ${red_f}>>${reset_f} ${red_f}Invalid configuration — g4sp4rz1nh0 cannot run:${reset_f}"
        for var in "${errors[@]}"; do
            echo -e "    - ${yellow_f}${var}${reset_f}"
        done
        echo -e "  Check conf.d/g4sp4rz1nh0_*.conf (templates in support/templates) and rerun.\n"
        return 1
    fi
    return 0
}

# g4sp4rz1nh0_advertise_address — reachable IP:host to print/use in client
# configs for the published proxy endpoints. Explicit
# g4sp4rz1nh0_docker_proxy_address wins; otherwise the bind address, except
# wildcard 0.0.0.0/:: which displays as 127.0.0.1 (host loopback works when
# published on every interface; set the proxy address for containers/LAN).
g4sp4rz1nh0_advertise_address(){
    local addr="${g4sp4rz1nh0_docker_proxy_address:-}"
    if [[ -z "${addr}" ]]; then
        addr="${g4sp4rz1nh0_docker_host_address:-${haproxy_listen_addr}}"
        case "${addr}" in
            0.0.0.0|'::'|'') addr="127.0.0.1" ;;
        esac
    fi
    printf '%s' "${addr}"
}

# apply_env_overrides — env > conf.d precedence for a small whitelist of
# variables the host wrapper needs to change for containerized runs
# (g4sp4rz1nh0-docker passes HAPROXY_LISTEN_ADDR=0.0.0.0 so the published
# ports reach HAProxy; tor/privoxy keep listening on 127.0.0.1 inside the
# container). Bash 3.2-safe indirect expansion.
apply_env_overrides(){
    local _var _upper _value
    for _var in haproxy_listen_addr dns_lb_listen_addr dns_lb_advertise_port remote_upstream_socks remote_upstream_http g4sp4rz1nh0_docker_proxy_address; do
        _upper="$(printf '%s' "${_var}" | tr '[:lower:]' '[:upper:]')"
        _value="${!_upper}"
        if [[ -n "${_value}" ]]; then
            printf -v "${_var}" '%s' "${_value}"
        fi
    done
    # G4SP4RZ1NH0_SHOW_SECRETS=yes reveals the stats password, =no forces
    # redaction (overrides redact_stats_password from conf.d/g4sp4rz1nh0_core.conf).
    case "${G4SP4RZ1NH0_SHOW_SECRETS:-}" in
        yes) redact_stats_password="no" ;;
        no) redact_stats_password="yes" ;;
    esac
}

# random_shuffle — shuffle stdin lines in random order. Portable across
# macOS/BSD and Linux (no GNU shuf): awk tags each line with a random key and
# sort -n orders by it. Seeded with $$ + $RANDOM so back-to-back calls inside
# the same second still differ.
random_shuffle(){
    awk -v seed="$$${RANDOM}" 'BEGIN { srand(seed) } { printf "%.9f\t%d\t%s\n", rand(), NR, $0 }' \
        | sort -n | cut -f3-
}

# random_line — print one random line from stdin (nothing when empty).
random_line(){
    random_shuffle | head -n 1
}

# random_int <min> <max> — print an integer in [min, max] (inclusive).
random_int(){
    local min="$1" max="$2"
    if [[ ! "${min}" =~ ^-?[0-9]+$ || ! "${max}" =~ ^-?[0-9]+$ || "${max}" -lt "${min}" ]]; then
        return 1
    fi
    awk -v min="${min}" -v max="${max}" -v seed="$$${RANDOM}" \
        'BEGIN { srand(seed); print min + int(rand() * (max - min + 1)) }'
}

# port_is_in_use — true when the port already has a listening socket.
# Uses ss (iproute2, present on modern Linux) and falls back to netstat
# (macOS / older images). Avoids piping netstat into `grep -q` inside
# `[[ $(...) ]]` — grep -q prints nothing, so the old check was always false.
port_is_in_use(){
    local port="$1"
    if command -v ss > /dev/null 2>&1; then
        ss -H -ltn 2>/dev/null | awk '{print $4}' | grep -qE "[:.]${port}$"
    elif command -v lsof > /dev/null 2>&1; then
        # macOS: netstat -an no longer lists LISTEN sockets on newer releases;
        # lsof is the reliable listener check there.
        lsof -nP -iTCP:"${port}" -sTCP:LISTEN > /dev/null 2>&1
    else
        netstat -an 2>/dev/null | grep -E 'LISTEN' | awk '{print $4}' | grep -qE "[:.]${port}$"
    fi
}

# check_port_available <port> — walks up from <port> until it finds one with
# no listening socket and stores it in next_port_available.
check_port_available(){
    local request_port="$1"
    while port_is_in_use "${request_port}"; do
        request_port=$((request_port + 1))
    done
    next_port_available="${request_port}"
}

# stats_password_redacted — true while the stats password is hidden
# (redact_stats_password="yes" default; unset also redacts).
stats_password_redacted(){
    [[ "${redact_stats_password:-yes}" != "no" ]]
}

# stats_password_display <real> — value to print in summaries/status/logs.
stats_password_display(){
    if stats_password_redacted; then
        printf '%s' "********"
    else
        printf '%s' "$1"
    fi
}

# stats_password_redacted_hint — how to reveal / read the real password.
stats_password_redacted_hint(){
    printf '%s' "set redact_stats_password=\"no\" in conf.d/g4sp4rz1nh0_core.conf or G4SP4RZ1NH0_SHOW_SECRETS=yes to reveal (real value: ${g4sp4rz1nh0_control_password_file})"
}

# load_control_password — loads the plaintext TOR control password created by
# the parent run. The --country-rotation helper needs it to regenerate a
# tor_expect.exp that authenticates against the HashedControlPassword already
# present in the torrc.
load_control_password(){
    if [[ -s "${g4sp4rz1nh0_control_password_file}" ]]; then
        rand_pass="$(cat "${g4sp4rz1nh0_control_password_file}")"
    else
        message_error "Control password file ${g4sp4rz1nh0_control_password_file} not found — cannot write TOR expect scripts."
        exit 1
    fi
}

# prepare_runtime_secrets — creates (once per execution) the random control
# password, persists it 600 next to the runtime tree and hashes it for the
# torrc HashedControlPassword lines.
prepare_runtime_secrets(){
    if [[ ! -s "${g4sp4rz1nh0_control_password_file}" ]]; then
        ( umask 077 ; dd if=/dev/urandom bs=40 count=1 2>/dev/null | base64 | tr -d '\n' > "${g4sp4rz1nh0_control_password_file}" )
        chmod 600 "${g4sp4rz1nh0_control_password_file}"
    fi
    rand_pass="$(cat "${g4sp4rz1nh0_control_password_file}")"
    if [[ "${proxy_mode}" == "external" ]]; then
        tor_pass=""
        return 0
    fi
    tor_pass="$("${tor_path}" --hash-password "${rand_pass}" 2>/dev/null | grep '^16:')"
    if [[ -z "${tor_pass}" ]]; then
        message_error "Could not generate the TOR hashed control password (${tor_path} --hash-password failed)."
        exit 1
    fi
}

# create_proxychains_config — writes the proxychains-ng config pointing at the
# master HTTP proxy (strict_chain + proxy_dns so DNS is resolved through TOR).
# Always writes the runtime copy; also updates proxychains_file when HOME is
# writable (skipped silently in the read-only container).
create_proxychains_config(){
    local runtime_file="${g4sp4rz1nh0_dir_temp_files}/proxychains.conf"
    local target_dir
    if ! cat > "${runtime_file}" <<EOF
strict_chain
proxy_dns
tcp_read_time_out ${minimum_timeout}
tcp_connect_time_out ${minimum_timeout}
[ProxyList]
http 127.0.0.1 ${haproxy_master_proxy_port}
EOF
    then
        message_error "Could not create the proxychains config ${runtime_file}."
        return 1
    fi
    chmod 600 "${runtime_file}" 2>/dev/null
    if [[ -n "${proxychains_file}" ]]; then
        target_dir="$(dirname "${proxychains_file}")"
        if mkdir -p "${target_dir}" 2>/dev/null && cp "${runtime_file}" "${proxychains_file}" 2>/dev/null; then
            chmod 600 "${proxychains_file}" 2>/dev/null
            message_info "Proxychains config: ${proxychains_file}"
        else
            message_info "Proxychains config: ${runtime_file} (home copy not writable)"
        fi
    fi
}

# configure_shell_proxy — exports the master proxy env vars in ~/.bashrc
# (http/https/ftp/rsync -> master HTTP proxy, all_proxy -> master SOCKSv5h
# with remote DNS, no_proxy -> full RFC1918/reserved CIDR list). Skips when
# ~/.bashrc is not writable (read-only container).
configure_shell_proxy(){
    local bashrc_file="${HOME}/.bashrc"
    local tmp_bashrc="${bashrc_file}.g4sp4rz1nh0.tmp"
    if ! ( : > "${tmp_bashrc}" ) 2>/dev/null; then
        return 0
    fi
    if [[ -f "${bashrc_file}" ]]; then
        grep -Ev "Proxies.*TOR|no_proxy|all_proxy|http_proxy|https_proxy|ftp_proxy|rsync_proxy" "${bashrc_file}" > "${tmp_bashrc}" 2>/dev/null || true
    fi
    {
        echo "# Proxies TOR"
        echo "export no_proxy=${tor_do_not_proxy}"
        if [[ "${haproxy_enable_socks_frontend:-yes}" == "yes" ]]; then
            echo "export all_proxy=socks5h://127.0.0.1:${haproxy_master_socks_port}"
        else
            echo "unset all_proxy"
        fi
        echo "export http_proxy=http://127.0.0.1:${haproxy_master_proxy_port}"
        echo "export https_proxy=http://127.0.0.1:${haproxy_master_proxy_port}"
        echo "export ftp_proxy=http://127.0.0.1:${haproxy_master_proxy_port}"
        echo "export rsync_proxy=http://127.0.0.1:${haproxy_master_proxy_port}"
    } >> "${tmp_bashrc}"
    mv -f "${tmp_bashrc}" "${bashrc_file}"
    message_info "Shell proxy env: ${bashrc_file} (source it or open a new shell)"
}
