#!/bin/bash
#############################################################
# Validate what is needed to run g4sp4rz1nh0                #
#                                                           #
# This file is an essential part of g4sp4rz1nh0's execution!#
# And is responsible to get the functions:                  #
#                                                           #
#   * check_execution                                       #
#   * check_parameter_conflicts                             #
#                                                           #
#############################################################

check_execution(){
    if [[ "${proxy_mode}" == "external" ]]; then
        if [[ "${infra_type}" == "none" ]]; then
            echo -e "Please inform the quantitative of parameters necessary to execute the $0!\n"
            usage
        fi
        countries="${countries:-0}"
        instances_per_country="${instances_per_country:-0}"
        relay_enforcing_mode="${relay_enforcing_mode:-none}"
        return 0
    fi
    if [[ -z "${countries}" || -z "${instances_per_country}" || -z "${relay_enforcing_mode}" || "${infra_type}" == "none" ]]; then
        echo -e "Please inform the quantitative of parameters necessary to execute the $0!\n"
        usage
    fi
}

check_parameter_conflicts(){
    if [[ "${infra_type}" == "remote" ]]; then
        message_error "Remote infrastructure is orchestrated from the host: run ./g4sp4rz1nh0-docker -r ... instead of calling the entry script with -r|--remote directly. This script only runs the local stack."
        exit 1
    fi

    # Bridges only matter when TOR is in use (external mode has no TOR).
    if [[ "${proxy_mode:-tor}" != "external" ]]; then
        validate_tor_bridges || exit 1
    fi

    local total_instances=$((countries * instances_per_country))
    local port
    for port in $((start_socks_port + total_instances)) \
                $((start_control_port + total_instances)) \
                $((privoxy_start_port + total_instances)); do
        if [[ "${port}" -gt 65535 ]]; then
            message_error "The requested ${total_instances} instances (${countries} countries x ${instances_per_country}) need ports above 65535 — reduce -c|--countries or -i|--instances."
            exit 1
        fi
    done
}
