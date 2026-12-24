#!/bin/bash
#############################################################
# Country rotation watchdog (-p|--paranoid)                 #
#                                                           #
# This file is an essential part of g4sp4rz1nh0's execution!#
# And is responsible to get the functions:                  #
#                                                           #
#   * run_country_rotation_watchdog                         #
#   * select_running_country                                #
#   * select_next_country                                   #
#   * rotate_instance_country                               #
#   * restart_tor_instance_with_country                     #
#   * update_instance_country                               #
#                                                           #
# The watchdog runs as an internal mode of this same script #
# (--country-rotation -re <mode>), launched in background   #
# by start_country_rotation_watchdog() in functions/run.sh. #
#                                                           #
#############################################################

run_country_rotation_watchdog(){
    load_control_password
    if [[ ! -s "${tor_current_country_list}" || ! -s "${tor_instances_running_list}" ]]; then
        message_error "It will not be possible to change countries: state files missing under ${tor_dir_temp_files}."
        message_error "Run \"$0 --kill\" to kill this execution."
        exit 1
    fi
    cp "${tor_current_country_list}" "${tor_used_country_list}"
    message_info "Country rotation watchdog started (mode: ${relay_enforcing_mode}, interval: ${change_country_interval}s, ${total_countries_to_change} countries per cycle)."

    local i target
    while :; do
        for ((i = 0; i < total_countries_to_change; i++)); do
            target="$(select_running_country)"
            if [[ -n "${target}" ]]; then
                rotate_instance_country "${target}" || exit 1
            fi
            sleep 5
        done
        sleep "$(shuf -i1-"${change_country_interval}" -n1)"
    done
}

# select_running_country — random country currently in use by any instance.
select_running_country(){
    awk -F',' '{print $3}' "${tor_instances_running_list}" 2>/dev/null | grep -v '^$' | sort -u | shuf -n 1
}

# select_next_country — random accepted country not in the current/used
# countries. When every accepted country has been used, the used list is
# restarted from the current countries. Returns 1 when nothing is available.
select_next_country(){
    local accepted_lines available excluded_file
    accepted_lines="$(printf '%s\n' "${accepted_countries}" | tr ',' '\n')"
    excluded_file="${tor_dir_temp_files}/.excluded_countries.tmp"
    cat "${tor_current_country_list}" "${tor_used_country_list}" > "${excluded_file}"
    available="$(printf '%s\n' "${accepted_lines}" | grep -vxF -f "${excluded_file}" 2>/dev/null)"
    rm -f "${excluded_file}"

    if [[ -z "${available}" ]]; then
        # All countries have been used: restart the list from the current ones.
        cp "${tor_current_country_list}" "${tor_used_country_list}"
        available="$(printf '%s\n' "${accepted_lines}" | grep -vxF -f "${tor_current_country_list}" 2>/dev/null)"
    fi

    [[ -z "${available}" ]] && return 1
    printf '%s\n' "${available}" | shuf -n 1
}

# rotate_instance_country <country> — moves every instance running in
# <country> to a new country, then rewrites the state files.
rotate_instance_country(){
    local target="$1"
    local next_country instance_list instance
    next_country="$(select_next_country)"
    if [[ -z "${next_country}" ]]; then
        message_error "No available country to rotate ${target} to (accepted_countries exhausted?)."
        return 1
    fi
    instance_list="$(awk -F',' -v country="${target}" '$3 == country {print $2}' "${tor_instances_running_list}" 2>/dev/null | shuf)"
    if [[ -z "${instance_list}" ]]; then
        message_error "No running TOR instance found for country ${target}."
        return 1
    fi

    message_info "Rotating TOR instances enforcing (${target}) to (${next_country})"
    for instance in ${instance_list}; do
        if ! restart_tor_instance_with_country "${instance}" "${next_country}"; then
            message_error "Could not restart TOR instance ${instance} with country ${next_country}."
            return 1
        fi
    done

    update_instance_country "${target}" "${next_country}"
    printf '%s\n' "${next_country}" >> "${tor_used_country_list}"
    return 0
}

# restart_tor_instance_with_country <instance> <country>
restart_tor_instance_with_country(){
    local instance="$1" country="$2"
    local instance_dir="${tor_dir_temp_files}/tor${instance}"
    local cfg_file="${instance_dir}/tor_${instance}.cfg"
    local pidfile="${instance_dir}/tor${instance}.pid"
    # Rendered config lives outside instance_dir: the directory is wiped
    # (kill + rm -rf) before the new torrc is moved into place.
    local tmp_cfg="${tor_dir_temp_files}/.tor_${instance}.cfg.tmp"
    local pid control_port new_pid

    pid="$(cat "${pidfile}" 2>/dev/null)"
    if [[ -z "${pid}" || ! -f "${cfg_file}" ]]; then
        message_error "Missing PID file or configuration for TOR instance ${instance} (${instance_dir})."
        return 1
    fi

    # Rewrite only the relay-selection directives; ports, control password
    # and paths in the torrc stay untouched.
    grep -Ev '^(EntryNodes|ExitNodes|ExcludeNodes) ' "${cfg_file}" > "${tmp_cfg}" || return 1
    tor_relay_lines "${country}" >> "${tmp_cfg}" || return 1

    # Kill the target instance process.
    kill -9 "${pid}" 2>/dev/null
    rm -rf "${instance_dir}"
    mkdir -p "${instance_dir}" || return 1
    mv "${tmp_cfg}" "${cfg_file}"
    [[ -n "${user_id}" ]] && chown -R "${user_id}" "${instance_dir}" 2>/dev/null
    chmod -R 700 "${instance_dir}"

    # Hidden service dir is recreated as well (new onion service per rotation),
    # same as the original watchdog behavior.
    rm -rf "${hidden_service_path}${instance}" 2>/dev/null
    mkdir -p "${hidden_service_path}${instance}" || return 1
    [[ -n "${user_id}" ]] && chown -R "${user_id}" "${hidden_service_path}${instance}" 2>/dev/null
    chmod -R 700 "${hidden_service_path}${instance}"

    control_port="$(grep '^ControlPort ' "${cfg_file}" 2>/dev/null | awk -F':' '{print $2}' | awk '{print $1}')"
    if [[ -z "${control_port}" ]]; then
        message_error "Could not read the ControlPort from ${cfg_file}."
        return 1
    fi
    create_tor_expect_script "${instance}" "${control_port}" || return 1

    if ! "${tor_path}" -f "${cfg_file}" > /dev/null 2>&1; then
        message_error "It was not possible to start the TOR instance ${instance} with the new configuration."
        return 1
    fi
    sleep 2
    new_pid="$(cat "${pidfile}" 2>/dev/null)"
    if [[ -z "${new_pid}" ]]; then
        message_error "TOR instance ${instance} did not write its PID file (${pidfile})."
        return 1
    fi

    tmp_cfg="${tor_instances_running_list}.tmp"
    awk -F',' -v OFS=',' -v i="${instance}" -v c="${country}" -v p="_${new_pid}" \
        '$2 == i {$1 = p; $3 = c} {print}' "${tor_instances_running_list}" > "${tmp_cfg}" && mv "${tmp_cfg}" "${tor_instances_running_list}"
    return 0
}

# update_instance_country <target> <next_country> — replaces the country in
# the current-country list and any remaining instance lines for it.
update_instance_country(){
    local target="$1" next_country="$2" tmp
    tmp="${tor_current_country_list}.tmp"
    awk -v t="${target}" -v n="${next_country}" '$0 == t {print n; next} {print}' \
        "${tor_current_country_list}" > "${tmp}" && mv "${tmp}" "${tor_current_country_list}"
    tmp="${tor_instances_running_list}.tmp"
    awk -F',' -v OFS=',' -v t="${target}" -v n="${next_country}" \
        '{$3 = ($3 == t ? n : $3); print}' "${tor_instances_running_list}" > "${tmp}" && mv "${tmp}" "${tor_instances_running_list}"
}
