#!/bin/bash
#############################################################
# TOR lifecycle for g4sp4rz1nh0                             #
#                                                           #
# This file is an essential part of g4sp4rz1nh0's execution!#
# And is responsible to get the functions:                  #
#                                                           #
#   * init_tor_runtime_vars                                 #
#   * countries_excluding / tor_relay_lines                 #
#   * select_random_countries                               #
#   * start_tor_per_country / start_tor_instances           #
#   * create_tor_instance_config / create_tor_expect_script #
#   * run_circuit_renewal_loop                              #
#   * wait_tor_instances_ready                              #
#                                                           #
#############################################################

init_tor_runtime_vars(){
    tor_current_instance=0
    tor_current_socks_port="${start_socks_port}"
    tor_current_control_port="${start_control_port}"
    tor_current_dns_port="${start_dns_port}"
    tor_current_http_tunnel_port="${start_http_tunnel_port}"
    : > "${tor_instances_running_list}"
}

# relay_country_pool — comma-separated country list constraining the enforced
# side of the circuit for the current mode: entry -> entry_countries,
# exit -> exit_countries, speed/none -> accepted_countries.
relay_country_pool(){
    case "${relay_enforcing_mode}" in
        entry) printf '%s\n' "${entry_countries}" ;;
        exit)  printf '%s\n' "${exit_countries}" ;;
        *)     printf '%s\n' "${accepted_countries}" ;;
    esac
}

# countries_excluding <country> [country_list] — country_list (default
# accepted_countries) minus <country>, still comma-separated in the "{CC}"
# form. Built line by line so the last entry in the list (which has no
# trailing comma) is removed as reliably as the others.
countries_excluding(){
    local exclude="$1" country_list="${2:-${accepted_countries}}"
    printf '%s\n' "${country_list}" | tr ',' '\n' | grep -vxF "${exclude}" | paste -sd, -
}

# validate_tor_bridges — checks tor_use_bridges / tor_bridges before starting
# TOR. Disabled ("no") accepts anything; "yes" requires a non-empty list of
# unique "<type> <host:port> ..." lines (no "Bridge " keyword, single line).
validate_tor_bridges(){
    local bridge entry_type entry_addr seen="" count=0
    if [[ "${tor_use_bridges}" != "yes" && "${tor_use_bridges}" != "no" ]]; then
        message_error "tor_use_bridges must be \"yes\" or \"no\" (got \"${tor_use_bridges}\")."
        return 1
    fi
    [[ "${tor_use_bridges}" == "yes" ]] || return 0
    for bridge in "${tor_bridges[@]}"; do
        [[ -z "${bridge}" ]] && continue
        case "${bridge}" in
            *$'\n'*|*$'\r'*)
                message_error "tor_bridges entry must be a single line: \"${bridge}\""
                return 1
                ;;
            Bridge\ *|bridge\ *)
                message_error "tor_bridges entry must omit the \"Bridge \" keyword: \"${bridge}\""
                return 1
                ;;
        esac
        read -r entry_type entry_addr _ <<< "${bridge}"
        case "${entry_type}" in
            obfs2|obfs3|obfs4|scramblesuit|meek|meek_lite|snowflake|webtunnel|conjure|vanilla) ;;
            *)
                message_error "tor_bridges entry has unsupported bridge type \"${entry_type}\": \"${bridge}\""
                return 1
                ;;
        esac
        if [[ ! "${entry_addr}" =~ ^[^[:space:]:]+:[0-9]+$ ]]; then
            message_error "tor_bridges entry must start with \"<type> <host:port>\": \"${bridge}\""
            return 1
        fi
        if printf '%s\n' "${seen}" | grep -qxF "${bridge}"; then
            message_error "duplicate tor_bridges entry: \"${bridge}\""
            return 1
        fi
        seen="${seen}${bridge}"$'\n'
        count=$((count + 1))
    done
    if [[ "${count}" -eq 0 ]]; then
        message_error "tor_use_bridges=\"yes\" requires at least one entry in tor_bridges (conf.d/g4sp4rz1nh0_tor.conf)."
        return 1
    fi
    return 0
}

# tor_relay_lines <country> — prints the EntryNodes/ExitNodes/ExcludeNodes
# directives for the configured relay_enforcing_mode. Shared by the initial
# instance config and the --country-rotation watchdog, so both paths always
# produce the same relay selection.
tor_relay_lines(){
    local country="$1"
    local pool_others
    case "${relay_enforcing_mode}" in
        entry)
            pool_others="$(countries_excluding "${country}" "${exit_countries}")"
            echo "EntryNodes ${country}"
            echo "ExitNodes ${pool_others}"
            echo "ExcludeNodes ${blacklist_countries}"
            ;;
        exit)
            pool_others="$(countries_excluding "${country}" "${entry_countries}")"
            echo "EntryNodes ${pool_others}"
            echo "ExitNodes ${country}"
            echo "ExcludeNodes ${blacklist_countries}"
            ;;
        speed)
            pool_others="$(countries_excluding "${country}" "${accepted_countries}")"
            echo "EntryNodes ${country}"
            echo "ExitNodes ${country}"
            echo "ExcludeNodes ${blacklist_countries},${pool_others}"
            ;;
        none)
            echo "EntryNodes ${accepted_countries}"
            echo "ExitNodes ${accepted_countries}"
            echo "ExcludeNodes ${blacklist_countries}"
            ;;
        *)
            message_error "Invalid relay enforcing mode: ${relay_enforcing_mode}"
            return 1
            ;;
    esac
}

# select_random_countries — picks countries_count distinct random countries
# from the current mode's country pool (relay_country_pool) and stores them
# (one per line) in my_country_list.
select_random_countries(){
    local pool selected selected_count
    pool="$(relay_country_pool)"
    selected="$(printf '%s\n' "${pool}" | tr ',' '\n' | random_shuffle | head -n "${countries}")"
    selected_count="$(printf '%s\n' "${selected}" | grep -c .)"
    if [[ "${selected_count}" -lt "${countries}" ]]; then
        message_error "It is not possible to select ${countries} different countries from the ${relay_enforcing_mode} country list (${selected_count} available)."
        exit 1
    fi
    my_country_list="${selected}"
}

start_tor_per_country(){
    if [[ -z "${my_country_list}" ]]; then
        message_error "Your my_country_list is empty! You should define the list of country codes to be used."
        exit 1
    fi
    local country_code
    for country_code in ${my_country_list}; do
        current_country="${country_code}"
        if [[ "${relay_enforcing_mode}" == "none" ]]; then
            message_info "Starting (${instances_per_country}) TOR instances with no ENTRY/EXIT country enforcement (accepted_countries pool)."
        else
            message_info "Starting (${instances_per_country}) TOR instances enforcing the (${relay_enforcing_mode}) in the COUNTRY: ${current_country}"
        fi
        start_tor_instances
    done
}

create_tor_instance_config(){
    local cfg_path="$1" country="$2"
    # speed mode relaxes StrictNodes so TOR can fall back when a country lacks
    # enough relays; the directive is written per instance instead of
    # rewriting conf.d/functions.conf (the old script mutated its own config
    # file with sed on every run).
    torrc_strict_nodes="1"
    [[ "${relay_enforcing_mode}" == "speed" ]] && torrc_strict_nodes="0"
    tor_relay_lines "${country}" > "${cfg_path}" || return 1
    torrc_config_body >> "${cfg_path}" || return 1
}

# create_tor_expect_script <instance> <control_port>
create_tor_expect_script(){
    local instance="$1" control_port="$2"
    local expect_path="${tor_dir_temp_files}/tor${instance}/tor_expect.exp"
    tor_expect_control_port="${control_port}"
    mkdir -p "${tor_dir_temp_files}/tor${instance}" 2>/dev/null
    tor_expect_body > "${expect_path}" || return 1
    chmod 700 "${expect_path}"
}

start_tor_instances(){
    local i cfg_path pid
    for i in $(seq "${instances_per_country}"); do
        # Setting the current instance
        tor_current_instance=$((tor_current_instance + 1))

        # Check if the port is available and adjust if another program is
        # already using the current port
        tor_current_socks_port=$((tor_current_socks_port + 1))
        check_port_available "${tor_current_socks_port}"
        tor_current_socks_port="${next_port_available}"

        tor_current_control_port=$((tor_current_control_port + 1))
        check_port_available "${tor_current_control_port}"
        tor_current_control_port="${next_port_available}"

        if [[ "${dns_lb_enabled}" == "yes" ]]; then
            tor_current_dns_port=$((tor_current_dns_port + 1))
            check_port_available "${tor_current_dns_port}"
            tor_current_dns_port="${next_port_available}"
            add_dnsdist_server "${tor_current_dns_port}" "${tor_current_instance}" || exit 1
        else
            tor_current_dns_port=""
        fi

        if [[ "${tor_http_tunnel_enabled}" == "yes" ]]; then
            tor_current_http_tunnel_port=$((tor_current_http_tunnel_port + 1))
            check_port_available "${tor_current_http_tunnel_port}"
            tor_current_http_tunnel_port="${next_port_available}"
        else
            tor_current_http_tunnel_port=""
        fi

        mkdir -p "${tor_dir_temp_files}/tor${tor_current_instance}" 2>/dev/null
        chmod 700 "${tor_dir_temp_files}/tor${tor_current_instance}"
        cfg_path="${tor_dir_temp_files}/tor${tor_current_instance}/tor_${tor_current_instance}.cfg"
        if ! create_tor_instance_config "${cfg_path}" "${current_country}"; then
            message_error "Did not possible create the ${cfg_path} file"
            exit 1
        fi
        create_tor_expect_script "${tor_current_instance}" "${tor_current_control_port}"

        # HAProxy backend server line for this instance
        add_haproxy_tor_server "${tor_current_instance}" "${tor_current_socks_port}"

        # Firing up: execute the tor instance and put it in the background.
        # tor writes PidFile under the runtime tree (torrc), which is what
        # stop_g4sp4rz1nh0 reads to TERM/KILL the instance.
        "${tor_path}" -f "${cfg_path}" > /dev/null 2>&1 &
        disown 2>/dev/null
        sleep 2
        pid="$(cat "${tor_dir_temp_files}/tor${tor_current_instance}/tor${tor_current_instance}.pid" 2>/dev/null)"
        printf '_%s,%s,%s,%s\n' "${pid}" "${tor_current_instance}" "${current_country}" "${cfg_path}" >> "${tor_instances_running_list}"
    done
}

# run_circuit_renewal_loop — internal mode (--renew-circuits): infinite loop
# that sends NEWNYM to every instance's ControlPort via its expect script,
# in random order, 10s apart. Replaces the generated force_new_circuit.sh.
run_circuit_renewal_loop(){
    local total_instances=0
    if [[ -s "${tor_instances_running_list}" ]]; then
        total_instances="$(wc -l < "${tor_instances_running_list}" | awk '{print $1}')"
    fi
    sleep "${total_instances}" &
    wait $! 2>/dev/null
    local expect_file expect_files
    while :; do
        expect_files="$(find "${tor_dir_temp_files}" -name 'tor_expect.exp' 2>/dev/null | random_shuffle)"
        for expect_file in ${expect_files}; do
            expect "${expect_file}" > /dev/null 2>&1
            sleep 10 &
            wait $! 2>/dev/null
        done
        # No expect scripts (yet): wait a beat instead of busy-looping.
        if [[ -z "${expect_files}" ]]; then
            sleep 10 &
            wait $! 2>/dev/null
        fi
    done
}

wait_tor_instances_ready(){
    local ready=0
    local timeout="${tor_ready_timeout:-300}"
    local position=$(( countries + 40 ))
    local elapsed=0
    if [[ ! "${timeout}" =~ ^[0-9]+$ || "${timeout}" -lt 3 ]]; then
        timeout=300
    fi
    while [[ "${ready}" -lt "${tor_total_instances}" ]]; do
        ready=$(grep -l 'Bootstrapped 100%' "${tor_dir_temp_files}"/tor*/"${tor_logname}"* 2>/dev/null | wc -l | awk '{print $1}')
        # tput is optional: skip cursor repositioning when absent (no TERM).
        command -v tput > /dev/null 2>&1 && tput cup "${position}" 0 2>/dev/null
        echo -n "TOR instances ready: ${ready}/${tor_total_instances} ... "
        # Check BEFORE sleeping/counting: all ready on this poll means done
        [[ "${ready}" -ge "${tor_total_instances}" ]] && break
        sleep 3
        elapsed=$((elapsed + 3))
        if [[ "${elapsed}" -ge "${timeout}" ]]; then
            if [[ "${release_tor_instance_ready_count}" == "yes" ]]; then
                echo -e "Stopped!\n"
                message_info "TOR ready timeout (${timeout}s): releasing the instance count so other nodes can be used."
                message_info "Incomplete TOR instances keep bootstrapping in the background."
                break
            else
                echo "Fail!"
                message_error "It was not possible to initialize all TOR instances within ${timeout}s — ending g4sp4rz1nh0."
                stop_g4sp4rz1nh0
                exit 1
            fi
        fi
    done
    [[ "${ready}" -ge "${tor_total_instances}" ]] && echo "Done!"
}
