#!/bin/bash
#############################################################
# HAProxy lifecycle for g4sp4rz1nh0                         #
#                                                           #
# This file is an essential part of g4sp4rz1nh0's execution!#
# And is responsible to get the functions:                  #
#                                                           #
#   * create_haproxy_config                                 #
#   * add_haproxy_tor_backend / add_haproxy_tor_server      #
#   * add_haproxy_privoxy_backend                           #
#   * add_haproxy_privoxy_server                            #
#   * add_haproxy_external_privoxy_backend                  #
#   * add_haproxy_external_privoxy_server                   #
#   * start_haproxy                                         #
#                                                           #
#############################################################

create_haproxy_config(){
    if ! haproxy_config_body > "${haproxy_master_proxy_cfg}"; then
        message_error "Could not create the HAProxy configuration file ${haproxy_master_proxy_cfg}."
        exit 1
    fi
}

add_haproxy_tor_backend(){
    haproxy_tor_backend_body >> "${haproxy_master_proxy_cfg}"
}

add_haproxy_tor_server(){
    haproxy_tor_server_line "$1" "$2" >> "${haproxy_master_proxy_cfg}"
}

add_haproxy_privoxy_backend(){
    haproxy_privoxy_backend_body >> "${haproxy_master_proxy_cfg}"
}

add_haproxy_privoxy_server(){
    haproxy_privoxy_server_line "$1" "$2" >> "${haproxy_master_proxy_cfg}"
}

# add_haproxy_external_privoxy_server <index> <port> — external-proxy Privoxy
# instance added to the HTTP backend (server name EXT_PRIVOXY_INSTANCE_<n>).
# When TOR + external proxies need different health-check URLs the dedicated
# EXT_PRIVOXY_INSTANCES backend is emitted once, right before its first server.
add_haproxy_external_privoxy_server(){
    if haproxy_external_privoxy_split_enabled && [[ "${external_privoxy_backend_created:-no}" != "yes" ]]; then
        add_haproxy_external_privoxy_backend
        external_privoxy_backend_created="yes"
    fi
    haproxy_privoxy_server_line "$1" "$2" "EXT_PRIVOXY_INSTANCE" >> "${haproxy_master_proxy_cfg}"
}

add_haproxy_external_privoxy_backend(){
    haproxy_external_privoxy_backend_body >> "${haproxy_master_proxy_cfg}"
}

# add_haproxy_external_socks_server <index> <host> <port> — external SOCKS5
# proxy added directly to the SOCKS backend (no-auth SOCKS5 only).
add_haproxy_external_socks_server(){
    haproxy_tor_external_server_line "$1" "$2" "$3" >> "${haproxy_master_proxy_cfg}"
}

start_haproxy(){
    if [ ! -s "${haproxy_master_proxy_cfg}" ]; then
        echo "The ${haproxy_master_proxy_cfg} file does not exist!"
        echo "Please check what happened!"
        exit 1
    fi
    # HAProxy writes its PID to haproxy_pidfile (-p), inside the runtime tree;
    # stop_g4sp4rz1nh0 uses that pidfile to TERM/KILL it.
    "${haproxy_path}" -f "${haproxy_master_proxy_cfg}" -p "${haproxy_pidfile}" >> "${g4sp4rz1nh0_startup_log}" 2>&1 &
    disown 2>/dev/null
    sleep 1
    if [ ! -s "${haproxy_pidfile}" ]; then
        message_error "HAProxy failed to start — check ${g4sp4rz1nh0_startup_log}."
        exit 1
    fi
}
