#!/bin/bash
#############################################################
# Remote master (operator-side HAProxy front for the remote #
# fleet) — internal --remote-master mode                    #
#                                                           #
# g4sp4rz1nh0-docker -r launches this container #
# on the host; it runs HAProxy ONLY (no tor/privoxy) with   #
# backends = SSH-tunneled remote nodes. Endpoints come from #
# remote_upstream_socks / remote_upstream_http (env-injected#
# by g4sp4rz1nh0-docker -r, applied by apply_env_overrides).   #
#                                                           #
# This file is responsible to get the functions:            #
#                                                           #
#   * create_remote_master_config                           #
#   * run_remote_master                                     #
#   * show_remote_master_summary                            #
#                                                           #
#############################################################

create_remote_master_config(){
    if [[ -z "${remote_upstream_socks}" || -z "${remote_upstream_http}" ]]; then
        message_error "Remote master needs REMOTE_UPSTREAM_SOCKS and REMOTE_UPSTREAM_HTTP (host:port,...)."
        exit 1
    fi
    if ! haproxy_remote_master_body > "${haproxy_master_proxy_cfg}"; then
        message_error "Could not create the remote HAProxy master configuration ${haproxy_master_proxy_cfg}."
        exit 1
    fi
}

run_remote_master(){
    create_directory_structure
    prepare_runtime_secrets
    create_remote_master_config
    start_haproxy
    show_remote_master_summary
}

show_remote_master_summary(){
    local advertise_addr="${g4sp4rz1nh0_docker_host_address:-${haproxy_listen_addr}}"
    message_info "Tips:"
    echo "     1) Remote master is up: HAProxy fronting the SSH-tunneled remote nodes."
    echo " "
    echo "     2) You can monitor the health of your remote nodes using the following link:"
    echo "        URL:             http://${advertise_addr}:${haproxy_master_proxy_stat_port}${haproxy_master_proxy_stat_uri}" | tee -a "${g4sp4rz1nh0_access_log}"
    echo "        User ID:         ${user_id}" | tee -a "${g4sp4rz1nh0_access_log}"
    echo "        Random Password: $(stats_password_display "${rand_pass}")" | tee -a "${g4sp4rz1nh0_access_log}"
    if stats_password_redacted; then
        echo "        (stats password redacted; $(stats_password_redacted_hint))"
    fi
    echo " "
    echo "     3) Set the: "
    echo "          3.1) HTTP proxy http://${advertise_addr}:${haproxy_master_proxy_port} in your web browser and enjoy!" | tee -a "${g4sp4rz1nh0_access_log}"
    echo "          3.2) Socks proxy socks5://${advertise_addr}:${haproxy_master_socks_port} in your web browser and enjoy!" | tee -a "${g4sp4rz1nh0_access_log}"
    echo " "
    echo "=============================================================================================================="
    echo "Remote SOCKS upstreams     : ${remote_upstream_socks}"
    echo "Remote HTTP upstreams      : ${remote_upstream_http}"
    echo "=============================================================================================================="
    echo " "
}
