#!/bin/bash
#############################################################
# DNS load balancing (dnsdist) for g4sp4rz1nh0              #
#                                                           #
# This file is an essential part of g4sp4rz1nh0's execution!#
# And is responsible to get the functions:                  #
#                                                           #
#   * create_dnsdist_config                                 #
#   * add_dnsdist_server                                    #
#   * start_dnsdist                                         #
#                                                           #
#############################################################

create_dnsdist_config(){
    [[ "${dns_lb_enabled}" == "yes" ]] || return 0
    if ! dnsdist_config_header > "${dns_lb_cfg}"; then
        message_error "Could not create the dnsdist configuration file ${dns_lb_cfg}."
        exit 1
    fi
    chmod 600 "${dns_lb_cfg}" 2>/dev/null
}

# add_dnsdist_server <dns_port> <instance>
add_dnsdist_server(){
    [[ "${dns_lb_enabled}" == "yes" ]] || return 0
    if ! dnsdist_server_block "$1" "$2" >> "${dns_lb_cfg}"; then
        message_error "Could not append the dnsdist backend for TOR instance $2."
        return 1
    fi
}

start_dnsdist(){
    if [[ "${dns_lb_enabled}" != "yes" ]]; then
        return 0
    fi
    if [[ ! -s "${dns_lb_cfg}" ]]; then
        message_error "dnsdist configuration ${dns_lb_cfg} is missing or empty."
        exit 1
    fi
    "${dns_lb_path}" --disable-syslog --supervised -C "${dns_lb_cfg}" --local="${dns_lb_listen_addr}:${dns_lb_port}" >> "${g4sp4rz1nh0_startup_log}" 2>&1 &
    register_runtime_pid "dnsdist" "$!"
    disown 2>/dev/null
    sleep 1
}
