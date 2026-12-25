#!/bin/bash
#############################################################
# Privoxy lifecycle for g4sp4rz1nh0                         #
#                                                           #
# This file is an essential part of g4sp4rz1nh0's execution!#
# And is responsible to get the functions:                  #
#                                                           #
#   * start_privoxy_instances                               #
#   * create_privoxy_instance_config                        #
#                                                           #
#############################################################

start_privoxy_instances(){
    privoxy_current_instance=0
    privoxy_current_port="${privoxy_start_port}"
    local total_instances=$(( instances_per_country * countries ))
    local i tor_cfg

    for i in $(seq "${total_instances}"); do
        # Setting the current instance
        privoxy_current_instance=$((privoxy_current_instance + 1))

        # Check if the port is available and adjust if another program is
        # already using the current port
        privoxy_current_port=$((privoxy_current_port + 1))
        check_port_available "${privoxy_current_port}"
        privoxy_current_port="${next_port_available}"

        tor_cfg="${tor_dir_temp_files}/tor${privoxy_current_instance}/tor_${privoxy_current_instance}.cfg"
        privoxy_current_tor_socks_port="$(grep '^SocksPort ' "${tor_cfg}" 2>/dev/null | awk -F':' '{print $2}' | awk '{print $1}')"
        if [[ -z "${privoxy_current_tor_socks_port}" ]]; then
            message_error "Could not read the SocksPort from ${tor_cfg}!"
            exit 1
        fi

        create_privoxy_instance_config
    done
}

create_privoxy_instance_config(){
    local cfg_file="${privoxy_file}_${privoxy_current_instance}.cfg"
    if ! privoxy_config_body > "${cfg_file}"; then
        message_error "Could not create the privoxy configuration file ${cfg_file}."
        exit 1
    fi

    # HAProxy backend server line for this privoxy instance
    add_haproxy_privoxy_server "${privoxy_current_instance}" "${privoxy_current_port}"

    # Execute the Privoxy Instance (its --pidfile stays under the runtime tree
    # and is collected by stop_g4sp4rz1nh0 for the TERM/KILL stop).
    "${privoxy_path}" --pidfile "${privoxy_dir_temp_files}/privoxy_${privoxy_current_instance}.pid" "${cfg_file}" >> "${g4sp4rz1nh0_startup_log}" 2>&1 &
    disown 2>/dev/null
}
