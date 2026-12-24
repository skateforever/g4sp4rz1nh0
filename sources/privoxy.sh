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

# privoxy_config_body — prints the privoxy config that forwards HTTP to the
# TOR SOCKS5 port of the same instance number. Relies on the runtime globals
# prepared by functions/privoxy.sh: privoxy_current_instance,
# privoxy_current_port, privoxy_current_tor_socks_port.
privoxy_config_body(){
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
toggle 0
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
listen-address  ${privoxy_listen_addr}:${privoxy_current_port}
forward-socks5t / ${privoxy_listen_addr}:${privoxy_current_tor_socks_port} .
EOF
}
