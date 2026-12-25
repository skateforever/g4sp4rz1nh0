#!/bin/bash
#############################################################
# Main orchestration for g4sp4rz1nh0                        #
#                                                           #
# This file is an essential part of g4sp4rz1nh0's execution!#
# And is responsible to get the functions:                  #
#                                                           #
#   * stop_g4sp4rz1nh0                                      #
#   * start_country_rotation_watchdog                      #
#   * show_g4sp4rz1nh0_summary                              #
#   * run_g4sp4rz1nh0                                       #
#                                                           #
#############################################################

# show_runtime_status — status snapshot (on demand via --status and from the
# periodic --status-loop helper): endpoints, stats credentials and the current
# TOR instances/countries from the runtime state files.
show_runtime_status(){
    local advertise_addr proxy_mode_active
    advertise_addr="$(g4sp4rz1nh0_advertise_address)"
    local enforce_mode="${relay_enforcing_mode}"
    [[ -z "${enforce_mode}" && -s "${tor_relay_enforcing_mode_file}" ]] && enforce_mode="$(cat "${tor_relay_enforcing_mode_file}" 2>/dev/null)"
    proxy_mode_active="${proxy_mode}"
    [[ -s "${g4sp4rz1nh0_proxy_mode_file}" ]] && proxy_mode_active="$(cat "${g4sp4rz1nh0_proxy_mode_file}" 2>/dev/null)"
    if [[ "${proxy_mode_active}" != "external" && ! -s "${tor_instances_running_list}" ]]; then
        message_error "No running g4sp4rz1nh0 state found under ${g4sp4rz1nh0_dir_temp_files}."
        return 1
    fi
    echo "------------------------------------------------------------------------------"
    echo " g4sp4rz1nh0 status"
    echo " $(date)"
    echo "------------------------------------------------------------------------------"
    echo "  Proxy mode      : ${proxy_mode_active}"
    echo "  HTTP proxy      : http://${advertise_addr}:${haproxy_master_proxy_port}"
    if [[ "${proxy_mode_active}" == "external" && -f "${g4sp4rz1nh0_dir_temp_files}/.socks_frontend_disabled" ]]; then
        echo "  SOCKS5 proxy    : disabled (no no-auth SOCKS5 external proxy; use HTTP)"
    else
        echo "  SOCKS5 proxy    : socks5://${advertise_addr}:${haproxy_master_socks_port}"
    fi
    echo "  Stats URL       : http://${advertise_addr}:${haproxy_master_proxy_stat_port}${haproxy_master_proxy_stat_uri}"
    if [[ -s "${g4sp4rz1nh0_control_password_file}" ]]; then
        echo "  Stats user      : ${user_id}"
        echo "  Stats password  : $(stats_password_display "$(cat "${g4sp4rz1nh0_control_password_file}" 2>/dev/null)")"
        if stats_password_redacted; then
            echo "  (stats password redacted; $(stats_password_redacted_hint))"
        fi
    fi
    if [[ "${dns_lb_enabled}" == "yes" && "${proxy_mode_active}" != "external" ]]; then
        echo "  DNS LB          : ${advertise_addr}:${dns_lb_advertise_port:-${dns_lb_port}} (udp/tcp)"
    fi
    if [[ "${proxy_mode_active}" == "external" ]]; then
        echo "  TOR relay       : disabled (proxy_mode=external)"
        echo "  External        : $(grep -c . "${external_proxies_validated_file}" 2>/dev/null) validated, $(count_validated_external_proxies) active"
        echo "  Validated list  : ${external_proxies_validated_file}"
    else
        echo "  TOR relay       : ${enforce_mode:-unknown}"
        if [[ "${proxy_mode_active}" == "both" ]]; then
            echo "  External        : $(grep -c . "${external_proxies_validated_file}" 2>/dev/null) validated, $(count_validated_external_proxies) active"
            echo "  Validated list  : ${external_proxies_validated_file}"
        fi
    fi
    echo "------------------------------------------------------------------------------"
    if [[ -s "${tor_instances_running_list}" ]]; then
        echo "  TOR instances (instance,country,pid,config):"
        sed 's/^/    /' "${tor_instances_running_list}" 2>/dev/null
        echo "  Current countries: $(grep -v '^$' "${tor_current_country_list}" 2>/dev/null | tr '\n' ' ')"
    else
        echo "  No TOR instances (proxy_mode=external)."
    fi
    echo "------------------------------------------------------------------------------"
}

# run_status_loop — internal mode (--status-loop) started by the run when
# status_show_interval > 0; prints the runtime status snapshot periodically
# (the container wrapper merges it into docker logs).
run_status_loop(){
    local interval="${status_show_interval:-0}"
    [[ "${interval}" =~ ^[0-9]+$ && "${interval}" -gt 0 ]] || return 0
    while :; do
        sleep "${interval}" &
        wait $! 2>/dev/null
        show_runtime_status
    done
}

# register_runtime_pid <name> <pid> — tracks a PID under the runtime tree
# (pids/<name>.pid) for components without their own pidfile flag (dnsdist and
# the background helper modes). Component pidfiles (haproxy, privoxy, tor)
# already live under the runtime tree and are collected directly.
register_runtime_pid(){
    local name="$1" pid="$2"
    [[ -n "${pid}" && -n "${g4sp4rz1nh0_dir_temp_files}" ]] || return 0
    mkdir -p "${g4sp4rz1nh0_dir_temp_files}/pids" 2>/dev/null
    printf '%s\n' "${pid}" > "${g4sp4rz1nh0_dir_temp_files}/pids/${name}.pid" 2>/dev/null
    return 0
}

# terminate_runtime_pids <pid>... — graceful stop: TERM everyone, wait a short
# grace period and only KILL the PIDs still alive.
terminate_runtime_pids(){
    local pid alive tries=0
    [[ $# -gt 0 ]] || return 0
    for pid in "$@"; do
        kill -TERM "${pid}" 2>/dev/null
    done
    while [[ "${tries}" -lt 20 ]]; do
        alive=0
        for pid in "$@"; do
            if kill -0 "${pid}" 2>/dev/null; then
                alive=1
                break
            fi
        done
        [[ "${alive}" -eq 0 ]] && return 0
        sleep 0.1
        tries=$((tries + 1))
    done
    for pid in "$@"; do
        if kill -0 "${pid}" 2>/dev/null; then
            kill -KILL "${pid}" 2>/dev/null
        fi
    done
    return 0
}

# collect_runtime_pids — prints the PIDs tracked by THIS runtime tree: the
# tracked helper/dnsdist pid files plus the component pidfiles (haproxy,
# privoxy, tor) written under g4sp4rz1nh0_dir_temp_files.
collect_runtime_pids(){
    local pid_file pid pids=() pid_files=()
    [[ -n "${g4sp4rz1nh0_dir_temp_files}" ]] || return 0
    for pid_file in "${g4sp4rz1nh0_dir_temp_files}"/pids/*.pid; do
        [[ -f "${pid_file}" ]] && pid_files+=("${pid_file}")
    done
    if [[ -n "${haproxy_pidfile}" && -f "${haproxy_pidfile}" ]]; then
        pid_files+=("${haproxy_pidfile}")
    fi
    if [[ -n "${privoxy_dir_temp_files}" ]]; then
        for pid_file in "${privoxy_dir_temp_files}"/*.pid; do
            [[ -f "${pid_file}" ]] && pid_files+=("${pid_file}")
        done
    fi
    if [[ -n "${tor_dir_temp_files}" ]]; then
        for pid_file in "${tor_dir_temp_files}"/tor*/tor*.pid; do
            [[ -f "${pid_file}" ]] && pid_files+=("${pid_file}")
        done
    fi
    if [[ "${#pid_files[@]}" -eq 0 ]]; then
        return 0
    fi
    for pid_file in "${pid_files[@]}"; do
        IFS= read -r pid < "${pid_file}" 2>/dev/null || continue
        [[ "${pid}" =~ ^[0-9]+$ ]] || continue
        pids+=("${pid}")
    done
    [[ "${#pids[@]}" -gt 0 ]] || return 0
    printf '%s\n' "${pids[@]}" | sort -u | tr '\n' ' '
}

# stop_g4sp4rz1nh0 — stops only what THIS runtime tree launched, using the
# PIDs recorded under g4sp4rz1nh0_dir_temp_files (no pkill/pgrep on the
# process table): TERM, short wait, KILL survivors, then wipe the runtime tree.
stop_g4sp4rz1nh0(){
    local runtime_pids
    runtime_pids="$(collect_runtime_pids)"
    if [[ -n "${runtime_pids}" ]]; then
        terminate_runtime_pids ${runtime_pids}
    fi
    rm -rf "${g4sp4rz1nh0_dir_temp_files}" > /dev/null 2>&1
    return 0
}

start_country_rotation_watchdog(){
    message_info "Starting the COUNTRY ROTATION watchdog (-p|--paranoid)."
    /bin/bash "${g4sp4rz1nh0_path}/g4sp4rz1nh0" --country-rotation -re "${relay_enforcing_mode}" &
    register_runtime_pid "country_rotation" "$!"
    disown 2>/dev/null
}

# hold_g4sp4rz1nh0 — internal --hold mode used by g4sp4rz1nh0-docker: keeps
# this process (the container main process) in the foreground while HAProxy
# lives. SIGTERM/SIGINT (docker stop / Ctrl-C) are trapped in the entry
# script and call stop_g4sp4rz1nh0; if HAProxy dies on its own, tear the rest
# down too. Uses `sleep 1 & wait $!` (not a blocking sleep) so bash runs the
# trap immediately instead of after the sleep finishes.
hold_g4sp4rz1nh0(){
    local haproxy_pid=""
    [[ -s "${haproxy_pidfile}" ]] && haproxy_pid="$(cat "${haproxy_pidfile}" 2>/dev/null)"
    if [[ -z "${haproxy_pid}" ]]; then
        message_error "No running HAProxy pid (${haproxy_pidfile}) to hold on — exiting."
        return 1
    fi
    message_info "Holding the foreground (--hold): send SIGTERM/Ctrl-C or run --shutdown to stop."
    while kill -0 "${haproxy_pid}" 2>/dev/null; do
        sleep 1 &
        wait $! 2>/dev/null
    done
    message_error "HAProxy (pid ${haproxy_pid}) is no longer running — stopping g4sp4rz1nh0."
    stop_g4sp4rz1nh0
    return 0
}

show_g4sp4rz1nh0_summary(){
    local country_list_joined advertise_addr
    country_list_joined="$(printf '%s\n' "${my_country_list}" | paste -sd, -)"
    # Address printed to the operator for the proxy endpoints: inside the
    # container HAProxy must bind 0.0.0.0, but the user reaches it through the
    # host-published address (g4sp4rz1nh0_docker_host_address in conf).
    advertise_addr="$(g4sp4rz1nh0_advertise_address)"

    message_info "Tips:"
    echo "------------------------------------------------------------------------------"
    if [[ "${tor_enabled}" == "yes" ]]; then
        echo "  1) Wait until all (${tor_total_instances}) requested TOR instances are ready."
    else
        echo "  1) External proxies active (${external_proxy_active_count}); no TOR instances (proxy_mode=external)."
    fi
    echo ""
    if [[ "${tor_enabled}" == "yes" ]]; then
        echo "  2) Health/stats for TOR instances and proxy backends:"
    else
        echo "  2) Health/stats for external proxy backends:"
    fi
    echo "       URL      : http://${advertise_addr}:${haproxy_master_proxy_stat_port}${haproxy_master_proxy_stat_uri}" | tee -a "${g4sp4rz1nh0_access_log}"
    echo "       User     : ${user_id}" | tee -a "${g4sp4rz1nh0_access_log}"
    echo "       Password : $(stats_password_display "${rand_pass}")" | tee -a "${g4sp4rz1nh0_access_log}"
    if stats_password_redacted; then
        echo "       (stats password redacted; $(stats_password_redacted_hint))"
    fi
    echo "       Do not expose this URL outside your host/VPN."
    echo ""
    echo "  3) Proxy endpoints:"
    echo "       HTTP     : http://${advertise_addr}:${haproxy_master_proxy_port}" | tee -a "${g4sp4rz1nh0_access_log}"
    if [[ "${haproxy_enable_socks_frontend}" == "yes" ]]; then
        echo "       SOCKS5   : socks5://${advertise_addr}:${haproxy_master_socks_port}" | tee -a "${g4sp4rz1nh0_access_log}"
    else
        echo "       SOCKS5   : disabled (no no-auth SOCKS5 external proxy; use HTTP)" | tee -a "${g4sp4rz1nh0_access_log}"
    fi
    echo ""
    echo "  4) Proxychains config:"
    echo "       ${g4sp4rz1nh0_dir_temp_files}/proxychains.conf"
    if [[ "${dns_lb_enabled}" == "yes" && "${tor_enabled}" == "yes" ]]; then
        echo "  5) DNS load balancer (dnsdist):"
        echo "       ${advertise_addr}:${dns_lb_advertise_port:-${dns_lb_port}} udp/tcp"
        echo "       dig @${advertise_addr} -p ${dns_lb_advertise_port:-${dns_lb_port}} example.com"
    fi
    echo ""
    echo "=============================================================================="
    echo " RUNTIME SUMMARY"
    echo "------------------------------------------------------------------------------"
    echo "  Proxy mode                 : ${proxy_mode}"
    if [[ "${tor_enabled}" == "yes" ]]; then
        echo "  Number of countries        : ${countries}"
        echo "  Instances per country      : ${instances_per_country}"
        echo "  Total of TOR instances     : ${tor_total_instances}"
        echo "  TOR Relay is enforcing the : ${relay_enforcing_mode}"
    else
        echo "  Total of TOR instances     : 0 (TOR disabled)"
    fi
    if [[ "${external_enabled}" == "yes" ]]; then
        echo "  External proxies active    : ${external_proxy_active_count} (validated ${external_proxy_validated_count}, cap ${external_proxy_max_active})"
        echo "  External SOCKS5 direct     : ${external_proxy_socks_direct_count:-0}"
        echo "  Validated proxy list       : ${external_proxies_validated_file}"
    fi
    echo "------------------------------------------------------------------------------"
    if [[ "${tor_enabled}" != "yes" ]]; then
        echo "  No TOR instances: traffic uses only validated external proxies."
        echo "  WARNING: external proxies can break opsec."
    elif [[ "${relay_enforcing_mode}" == "none" ]]; then
        echo "  TOR relay policy           : none (within accepted_countries)"
    else
        echo "  Selected countries         : ${country_list_joined}"
    fi
    echo "=============================================================================="
    echo ""
}

run_g4sp4rz1nh0(){
    stop_g4sp4rz1nh0
    create_directory_structure
    prepare_runtime_secrets
    init_tor_runtime_vars
    printf '%s\n' "${relay_enforcing_mode}" > "${tor_relay_enforcing_mode_file}"
    printf '%s\n' "${proxy_mode}" > "${g4sp4rz1nh0_proxy_mode_file}"

    tor_enabled="no"
    external_enabled="no"
    case "${proxy_mode}" in
        external) external_enabled="yes" ;;
        both) tor_enabled="yes"; external_enabled="yes" ;;
        *) tor_enabled="yes" ;;
    esac
    haproxy_enable_http_frontend="yes"
    haproxy_enable_socks_frontend="no"

    if [[ "${external_enabled}" == "yes" ]]; then
        if ! run_external_proxy_validation; then
            message_error "External proxy validation failed — aborting before starting services."
            stop_g4sp4rz1nh0
            exit 1
        fi
        external_proxy_validated_count="$(grep -c . "${external_proxies_validated_file}" 2>/dev/null)"
        external_proxy_validated_count="${external_proxy_validated_count:-0}"
        external_proxy_active_count="$(count_validated_external_proxies)"
        [[ "${external_proxy_active_count}" =~ ^[0-9]+$ ]] || external_proxy_active_count=0
        if [[ "${external_proxy_active_count}" -eq 0 ]]; then
            message_error "No validated external proxy available to start (check external_proxy_max_active)."
            stop_g4sp4rz1nh0
            exit 1
        fi
        external_proxy_socks_direct_count="$(count_external_socks_direct_proxies)"
    fi

    if [[ "${tor_enabled}" == "yes" ]]; then
        haproxy_enable_socks_frontend="yes"
    elif [[ "${external_proxy_socks_direct_count:-0}" -gt 0 ]]; then
        haproxy_enable_socks_frontend="yes"
    else
        haproxy_enable_socks_frontend="no"
        : > "${g4sp4rz1nh0_dir_temp_files}/.socks_frontend_disabled"
        message_info "No no-auth SOCKS5 proxy: SOCKS frontend disabled (use HTTP)."
    fi

    # Creating the initial haproxy service configuration + SOCKS backend.
    # HAProxy server lines are appended to the end of the config file, so each
    # backend's servers must be appended before the next backend is emitted:
    #   TOR backend -> tor servers -> external SOCKS5 servers ->
    #   PRIVOXY backend -> tor privoxy servers -> external privoxy servers.
    create_haproxy_config
    if [[ "${haproxy_enable_socks_frontend}" == "yes" ]]; then
        add_haproxy_tor_backend
    fi

    if [[ "${tor_enabled}" == "yes" ]]; then
        create_dnsdist_config

        # Start the TOR instances. -re none keeps TOR free inside accepted_countries
        # (countries groups only define how many instances are started); otherwise
        # pick random countries from the mode's pool or shuffle an explicit list.
        if [[ "${relay_enforcing_mode}" == "none" ]]; then
            my_country_list=""
            local _group
            for ((_group = 0; _group < countries; _group++)); do
                my_country_list="${my_country_list}{TOR_RANDOM_COUNTRY}"$'\n'
            done
        elif [[ "${my_country_list}" != "RANDOM" ]]; then
            my_country_list="$(printf '%s\n' "${my_country_list}" | tr ',' '\n' | random_shuffle)"
        else
            select_random_countries
        fi
        start_tor_per_country
        printf '%s\n' "${my_country_list}" > "${tor_current_country_list}"
        start_dnsdist

        tor_total_instances=$(( countries * instances_per_country ))

        # After booting the TOR instances, start the background mode that forces
        # a new circuit for all running instances (NEWNYM via the expect scripts).
        /bin/bash "${g4sp4rz1nh0_path}/g4sp4rz1nh0" --renew-circuits >> "${g4sp4rz1nh0_startup_log}" 2>&1 &
        register_runtime_pid "renew_circuits" "$!"
        disown 2>/dev/null
    else
        tor_total_instances=0
    fi

    # External no-auth SOCKS5 proxies go directly in the SOCKS backend (must be
    # appended before the PRIVOXY backend is emitted).
    if [[ "${external_enabled}" == "yes" ]]; then
        add_external_socks_backend_servers
    fi

    if [[ "${haproxy_enable_http_frontend}" == "yes" ]]; then
        add_haproxy_privoxy_backend
    fi

    # TOR->Privoxy instances and external->Privoxy instances (HTTP backend)
    if [[ "${tor_enabled}" == "yes" ]]; then
        start_privoxy_instances
    fi
    if [[ "${external_enabled}" == "yes" ]]; then
        start_external_proxies
    fi

    # HAProxy startup
    start_haproxy

    # Client helper files (proxychains.conf + shell proxy env)
    create_proxychains_config
    configure_shell_proxy

    # Show the status screen while loading the TOR INSTANCES
    show_g4sp4rz1nh0_summary
    if [[ "${tor_enabled}" == "yes" ]]; then
        wait_tor_instances_ready
    fi

    # Periodic runtime status in the background (docker logs / console).
    if [[ "${status_show_interval}" =~ ^[0-9]+$ ]] && [[ "${status_show_interval}" -gt 0 ]]; then
        /bin/bash "${g4sp4rz1nh0_path}/g4sp4rz1nh0" --status-loop &
        register_runtime_pid "status_loop" "$!"
        disown 2>/dev/null
    fi

    # Start the background mode that changes the COUNTRY on the fly...
    if [[ "${change_country_onthefly}" == "yes" ]]; then
        if [[ "${tor_enabled}" == "yes" ]]; then
            start_country_rotation_watchdog
        else
            message_info "Country rotation (-p|--paranoid) skipped: no TOR instances in proxy_mode=external."
        fi
    fi
}
