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
    local advertise_addr
    advertise_addr="$(g4sp4rz1nh0_advertise_address)"
    local enforce_mode="${relay_enforcing_mode}"
    [[ -z "${enforce_mode}" && -s "${tor_relay_enforcing_mode_file}" ]] && enforce_mode="$(cat "${tor_relay_enforcing_mode_file}" 2>/dev/null)"
    if [[ ! -s "${tor_instances_running_list}" ]]; then
        message_error "No running g4sp4rz1nh0 state found under ${g4sp4rz1nh0_dir_temp_files}."
        return 1
    fi
    echo "------------------------------------------------------------"
    echo "------------------ g4sp4rz1nh0 status ----------------------"
    date
    echo "HTTP proxy     : http://${advertise_addr}:${haproxy_master_proxy_port}"
    echo "SOCKS proxy    : socks5://${advertise_addr}:${haproxy_master_socks_port}"
    echo "Stats URL      : http://${advertise_addr}:${haproxy_master_proxy_stat_port}${haproxy_master_proxy_stat_uri}"
    if [[ -s "${g4sp4rz1nh0_control_password_file}" ]]; then
        echo "User ID        : ${user_id}"
        echo "Random Password: $(cat "${g4sp4rz1nh0_control_password_file}" 2>/dev/null)"
    fi
    if [[ "${dns_lb_enabled}" == "yes" ]]; then
        echo "DNS LB         : ${advertise_addr}:${dns_lb_advertise_port:-${dns_lb_port}} (udp/tcp)"
    fi
    echo "TOR enforce    : ${enforce_mode:-unknown}"
    echo "------------------------------------------------------------"
    echo "Instance,country,pid,config (state file lines):"
    cat "${tor_instances_running_list}" 2>/dev/null
    echo "Current countries: $(grep -v '^$' "${tor_current_country_list}" 2>/dev/null | tr '\n' ' ')"
    echo "------------------------------------------------------------"
}

# run_status_loop — internal mode (--status-loop) started by the run when
# status_show_interval > 0; prints the runtime status snapshot periodically
# (the container wrapper merges it into docker logs).
run_status_loop(){
    local interval="${status_show_interval:-0}"
    [[ "${interval}" =~ ^[0-9]+$ && "${interval}" -gt 0 ]] || return 0
    while :; do
        sleep "${interval}"
        show_runtime_status
    done
}

# stop_g4sp4rz1nh0 — kills only what THIS runtime tree launched: every
# component runs with a config/pidfile path under g4sp4rz1nh0_dir_temp_files
# (tor -f, privoxy --pidfile, haproxy -f/-p) and the two background helper
# modes are re-invocations of this same entry script. The old version pgrepped
# for the generic binary names (haproxy/tor/privoxy), killing any such process
# on the machine.
stop_g4sp4rz1nh0(){
    local helper_pid
    if [[ -n "${g4sp4rz1nh0_dir_temp_files}" ]]; then
        pkill -9 -f "${g4sp4rz1nh0_dir_temp_files}" 2>/dev/null
    fi
    for helper_pid in $(pgrep -f "${g4sp4rz1nh0_path}/g4sp4rz1nh0 --country-rotation" 2>/dev/null) \
                       $(pgrep -f "${g4sp4rz1nh0_path}/g4sp4rz1nh0 --renew-circuits" 2>/dev/null) \
                       $(pgrep -f "${g4sp4rz1nh0_path}/g4sp4rz1nh0 --status-loop" 2>/dev/null); do
        [[ -n "${helper_pid}" ]] && kill -9 "${helper_pid}" 2>/dev/null
    done
    rm -rf "${g4sp4rz1nh0_dir_temp_files}" > /dev/null 2>&1
    return 0
}

start_country_rotation_watchdog(){
    message_info "Starting the COUNTRY ROTATION watchdog (-p|--paranoid)."
    /bin/bash "${g4sp4rz1nh0_path}/g4sp4rz1nh0" --country-rotation -re "${relay_enforcing_mode}" &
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
    local country_list_joined
    country_list_joined="$(printf '%s\n' "${my_country_list}" | paste -sd, -)"
    # Address printed to the operator for the proxy endpoints: inside the
    # container HAProxy must bind 0.0.0.0, but the user reaches it through the
    # host-published address (g4sp4rz1nh0_docker_host_address in conf).
    local advertise_addr
    advertise_addr="$(g4sp4rz1nh0_advertise_address)"

    message_info "Tips:"
    echo "     1) Wait until all yours (${tor_total_instances}) requested TOR instances be ready."
    echo " "
    echo "     2) You can monitor the health of your TOR INSTANCES using the following link:"
    echo "        URL:             http://${advertise_addr}:${haproxy_master_proxy_stat_port}${haproxy_master_proxy_stat_uri}" | tee -a "${g4sp4rz1nh0_access_log}"
    echo "        User ID:         ${user_id}" | tee -a "${g4sp4rz1nh0_access_log}"
    echo "        Random Password: ${rand_pass}" | tee -a "${g4sp4rz1nh0_access_log}"
    echo " "
    echo "        DO NOT OPEN THIS FOR YOUR LOCAL NETWORK!"
    echo " "
    echo "     3) Set the: "
    echo "          3.1) HTTP proxy http://${advertise_addr}:${haproxy_master_proxy_port} in your web browser and enjoy!" | tee -a "${g4sp4rz1nh0_access_log}"
    echo "          3.2) Socks proxy socks5://${advertise_addr}:${haproxy_master_socks_port} in your web browser and enjoy!" | tee -a "${g4sp4rz1nh0_access_log}"
    echo "     4) Proxychains config: ${g4sp4rz1nh0_dir_temp_files}/proxychains.conf"
    if [[ "${dns_lb_enabled}" == "yes" ]]; then
        echo "     5) DNS load balancer (dnsdist): ${advertise_addr}:${dns_lb_advertise_port:-${dns_lb_port}} udp/tcp (point dig: dig @${advertise_addr} -p ${dns_lb_advertise_port:-${dns_lb_port}} example.com)"
    fi
    echo " "
    echo "=============================================================================================================="
    echo "Number of countries        : ${countries}"
    echo "Instances per country      : ${instances_per_country}"
    echo "Total of TOR instances     : ${tor_total_instances}"
    echo "TOR Relay is enforcing the : ${relay_enforcing_mode}"
    echo "-"
    if [[ "${relay_enforcing_mode}" == "none" ]]; then
        echo "No ENTRY/EXIT node country is enforced: TOR chooses relays within accepted_countries."
    else
        echo "The list of selected countries are:"
        echo "${country_list_joined}"
    fi
    echo "=============================================================================================================="
    echo " "
}

run_g4sp4rz1nh0(){
    stop_g4sp4rz1nh0
    create_directory_structure
    prepare_runtime_secrets
    init_tor_runtime_vars
    printf '%s\n' "${relay_enforcing_mode}" > "${tor_relay_enforcing_mode_file}"

    # Creating the initial haproxy + dnsdist service configurations
    create_haproxy_config
    add_haproxy_tor_backend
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
        my_country_list="$(printf '%s\n' "${my_country_list}" | tr ',' '\n' | sort -R)"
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
    disown 2>/dev/null

    # Creating the backend to privoxy instances + starting them
    add_haproxy_privoxy_backend
    start_privoxy_instances

    # HAProxy startup
    start_haproxy

    # Client helper files (proxychains.conf + shell proxy env)
    create_proxychains_config
    configure_shell_proxy

    # Show the status screen while loading the TOR INSTANCES
    show_g4sp4rz1nh0_summary
    wait_tor_instances_ready

    # Periodic runtime status in the background (docker logs / console).
    if [[ "${status_show_interval}" =~ ^[0-9]+$ ]] && [[ "${status_show_interval}" -gt 0 ]]; then
        /bin/bash "${g4sp4rz1nh0_path}/g4sp4rz1nh0" --status-loop &
        disown 2>/dev/null
    fi

    # Start the background mode that changes the COUNTRY on the fly...
    if [[ "${change_country_onthefly}" == "yes" ]]; then
        start_country_rotation_watchdog
    fi
}
