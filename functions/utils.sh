#!/bin/bash
#############################################################
# This file is an essential part of g4sp4rz1nh0's execution! #
# And is responsible to get the functions:                  #
#                                                           #
#   * banner                                                #
#   * reset_vars                                            #
#   * check_port_available / port_is_in_use                 #
#   * prepare_runtime_secrets / load_control_password       #
#   * configure_shell_proxy                                 #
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
