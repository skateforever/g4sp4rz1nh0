#!/bin/bash
#############################################################
# Privoxy instance config body rendered per instance        #
#                                                           #
# This file is an essential part of g4sp4rz1nh0's execution!#
# And is responsible to get the functions:                  #
#                                                           #
#   * privoxy_config_body                                   #
#                                                           #
#############################################################

# privoxy_config_head [toggle] — common Privoxy settings shared by TOR and
# external proxy instances (relies on privoxy_dir_temp_files). toggle defaults
# to 0 (action processing off, fine for TOR); external HTTP-auth configs pass 1
# so the actionsfile that injects Proxy-Authorization is actually applied.
privoxy_config_head(){
    local toggle_value="${1:-0}"
cat <<EOF
user-manual /usr/share/doc/PRIVOXY/user-manual
confdir ${privoxy_dir_temp_files}
# Disabled by default. Only enable it, if you need debug someting.
#logdir ${privoxy_dir_temp_files}
# Disabled by default. Only enable it, if you need debug someting.
#logfile privoxy_${privoxy_current_instance}.log
#debug 512
#debug 16
#debug 32768
toggle ${toggle_value}
enable-remote-toggle  0
enable-remote-http-toggle  0
enable-edit-actions 0
enforce-blocks 0
buffer-limit 4096
forwarded-connect-retries ${retries}
keep-alive-timeout $((tor_circuit_stream_timeout + minimum_timeout))
default-server-timeout $((tor_circuit_stream_timeout + minimum_timeout))
socket-timeout $((tor_circuit_stream_timeout + minimum_timeout))
connection-sharing 1
EOF
}

# privoxy_config_body — TOR instance Privoxy: HTTP -> same instance TOR SOCKS5.
privoxy_config_body(){
    privoxy_config_head
    echo "listen-address  ${privoxy_listen_addr}:${privoxy_current_port}"
    echo "forward-socks5t / ${privoxy_listen_addr}:${privoxy_current_tor_socks_port} ."
}

# privoxy_external_config_body — external proxy Privoxy: HTTP -> external
# HTTP proxy (forward) or external SOCKS5 proxy (forward-socks5, optional
# user:pass@ credentials). Relies on external_privoxy_current_port,
# external_privoxy_forward_line and optional external_privoxy_actionsfile.
privoxy_external_config_body(){
    local toggle_value="0"
    if [[ -n "${external_privoxy_actionsfile}" ]]; then
        toggle_value="1"
    fi
    privoxy_config_head "${toggle_value}"
    if [[ -n "${external_privoxy_actionsfile}" ]]; then
        echo "actionsfile ${external_privoxy_actionsfile}"
    fi
    echo "listen-address  ${privoxy_listen_addr}:${external_privoxy_current_port}"
    echo "${external_privoxy_forward_line}"
}
