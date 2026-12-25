#!/bin/bash
#############################################################
# Country rotation watchdog (-p|--paranoid)                 #
#                                                           #
# This file is an essential part of g4sp4rz1nh0's execution!#
# And is responsible to get the functions:                  #
#                                                           #
#   * run_country_rotation_watchdog                         #
#   * write_next_country_change                             #
#   * select_next_country                                   #
#   * rotate_instance_country                               #
#   * restart_tor_instance_with_country                     #
#   * rebuild_current_country_list                          #
#                                                           #
# The watchdog runs as an internal mode of this same script #
# (--country-rotation -re <mode>), launched in background   #
# by start_country_rotation_watchdog() in functions/run.sh. #
# Each instance gets its own random lifetime between         #
# keep_same_country_for_at_least and change_country_interval #
# and only ONE instance is rotated at a time (no burst).     #
# Rotation stays off unless my_country_list is RANDOM, there #
# are more than 5 countries in use and mode is not "none".   #
#                                                           #
#############################################################

run_country_rotation_watchdog(){
    load_control_password
    if [[ "${relay_enforcing_mode}" == "none" ]]; then
        message_info "Country rotation disabled in -re none mode (no country is enforced)."
        exit 0
    fi
    if [[ "${my_country_list}" != "RANDOM" ]]; then
        message_info "Country rotation disabled: my_country_list is fixed (only RANDOM enables rotation)."
        exit 0
    fi
    if [[ ! -s "${tor_current_country_list}" || ! -s "${tor_instances_running_list}" ]]; then
        message_error "It will not be possible to change countries: state files missing under ${tor_dir_temp_files}."
        message_error "Run \"$0 --kill\" to kill this execution."
        exit 1
    fi
    local country_count
    country_count="$(grep -c . "${tor_current_country_list}" 2>/dev/null)"
    if [[ "${country_count}" -le 5 ]]; then
        message_info "Country rotation disabled: it needs more than 5 countries (current: ${country_count})."
        exit 0
    fi

    cp "${tor_current_country_list}" "${tor_used_country_list}"
    local instance now due next_country target_country
    now="$(date +%s)"
    for instance in $(awk -F',' '{print $2}' "${tor_instances_running_list}" 2>/dev/null); do
        write_next_country_change "${instance}" "${now}"
    done
    message_info "Country rotation watchdog started (mode: ${relay_enforcing_mode}, each instance kept ${keep_same_country_for_at_least}-${change_country_interval}s, one instance at a time)."

    while :; do
        sleep 1
        now="$(date +%s)"
        for instance in $(awk -F',' '{print $2}' "${tor_instances_running_list}" 2>/dev/null); do
            due="$(cat "${tor_dir_temp_files}/.next_country_change_${instance}" 2>/dev/null)"
            if [[ -z "${due}" ]]; then
                write_next_country_change "${instance}" "${now}"
                continue
            fi
            if [[ "${now}" -ge "${due}" ]]; then
                target_country="$(awk -F',' -v i="${instance}" '$2 == i {print $3}' "${tor_instances_running_list}" 2>/dev/null)"
                next_country="$(select_next_country)"
                if [[ -z "${next_country}" ]]; then
                    message_error "No available country to rotate TOR instance ${instance} (${target_country}) to."
                    echo $((now + 5)) > "${tor_dir_temp_files}/.next_country_change_${instance}"
                elif rotate_instance_country "${instance}" "${target_country}" "${next_country}"; then
                    message_info "TOR instance ${instance} rotated from (${target_country}) to (${next_country})."
                    write_next_country_change "${instance}" "$(date +%s)"
                else
                    message_error "Could not rotate TOR instance ${instance} from (${target_country}) to (${next_country}); retrying in 5s."
                    echo $((now + 5)) > "${tor_dir_temp_files}/.next_country_change_${instance}"
                fi
                break
            fi
        done
    done
}

# write_next_country_change <instance> [epoch_base] — schedules the next
# country change for <instance> base + random(keep_same..interval) seconds.
write_next_country_change(){
    local instance="$1" base="${2:-$(date +%s)}" wait_seconds
    wait_seconds="$(random_int "${keep_same_country_for_at_least}" "${change_country_interval}")"
    echo $((base + wait_seconds)) > "${tor_dir_temp_files}/.next_country_change_${instance}"
}

# select_next_country — random country from the current mode's pool that is
# neither in use nor already used. When every pool country has been used, the
# used list is restarted from the current countries. Returns 1 when nothing
# is available.
select_next_country(){
    local pool_lines available excluded_file
    pool_lines="$(relay_country_pool | tr ',' '\n' | grep -v '^$')"
    excluded_file="${tor_dir_temp_files}/.excluded_countries.tmp"
    cat "${tor_current_country_list}" "${tor_used_country_list}" > "${excluded_file}" 2>/dev/null
    available="$(printf '%s\n' "${pool_lines}" | grep -vxF -f "${excluded_file}" 2>/dev/null)"
    rm -f "${excluded_file}"

    if [[ -z "${available}" ]]; then
        # All countries have been used: restart the list from the current ones.
        cp "${tor_current_country_list}" "${tor_used_country_list}"
        available="$(printf '%s\n' "${pool_lines}" | grep -vxF -f "${tor_current_country_list}" 2>/dev/null)"
    fi

    [[ -z "${available}" ]] && return 1
    printf '%s\n' "${available}" | random_line
}

# rotate_instance_country <instance> <current_country> <next_country> —
# rotates a single TOR instance and refreshes the state files.
rotate_instance_country(){
    local instance="$1" target_country="$2" next_country="$3"
    message_info "Rotating TOR instance (${instance}) enforcing (${target_country}) to (${next_country})"
    if ! restart_tor_instance_with_country "${instance}" "${next_country}"; then
        return 1
    fi
    rebuild_current_country_list
    printf '%s\n' "${next_country}" >> "${tor_used_country_list}"
    return 0
}

# tor_country_cache_key <country> — "{US}" -> "US" (safe cache dir name).
tor_country_cache_key(){
    printf '%s' "$1" | tr -d '{}' | tr -c 'A-Za-z0-9_' '_'
}

# save_tor_country_datadir_cache <country> <instance_dir> — keeps the TOR
# DataDirectory content (cached consensus/descriptors) for <country> before
# the instance dir is wiped. Instance config/pid/expect/logs and lock/state
# are removed so no old guard/circuit state is reused.
save_tor_country_datadir_cache(){
    [[ "${tor_country_datadir_cache}" == "yes" ]] || return 0
    local country="$1" source_dir="$2" key cache_root cache_dir tmp
    [[ -d "${source_dir}" ]] || return 0
    key="$(tor_country_cache_key "${country}")"
    [[ -n "${key}" ]] || return 0
    cache_root="${tor_dir_temp_files}/.country_cache"
    cache_dir="${cache_root}/${key}"
    tmp="${cache_root}/.${key}.tmp.$$"
    mkdir -p "${cache_root}" 2>/dev/null || return 0
    rm -rf "${tmp}" 2>/dev/null
    if ! cp -R "${source_dir}" "${tmp}" 2>/dev/null; then
        rm -rf "${tmp}" 2>/dev/null
        return 0
    fi
    rm -f "${tmp}/lock" "${tmp}/state" "${tmp}/tor_expect.exp" 2>/dev/null
    rm -f "${tmp}"/tor_*.cfg "${tmp}"/tor*.pid "${tmp}"/tor_log_*.log 2>/dev/null
    rm -rf "${cache_dir}" 2>/dev/null
    mv "${tmp}" "${cache_dir}" 2>/dev/null || { rm -rf "${tmp}" 2>/dev/null; return 0; }
    return 0
}

# restore_tor_country_datadir_cache <country> <instance_dir> — restores a
# cached DataDirectory when rotating back to a previously used country.
restore_tor_country_datadir_cache(){
    [[ "${tor_country_datadir_cache}" == "yes" ]] || return 1
    local country="$1" target_dir="$2" key cache_dir
    key="$(tor_country_cache_key "${country}")"
    cache_dir="${tor_dir_temp_files}/.country_cache/${key}"
    [[ -n "${key}" && -d "${cache_dir}" ]] || return 1
    cp -R "${cache_dir}/." "${target_dir}/" 2>/dev/null || return 1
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
    local pid control_port new_pid tries old_country

    pid="$(cat "${pidfile}" 2>/dev/null)"
    if [[ -z "${pid}" || ! -f "${cfg_file}" ]]; then
        message_error "Missing PID file or configuration for TOR instance ${instance} (${instance_dir})."
        return 1
    fi

    # Rewrite only the relay-selection directives; ports, control password
    # and paths in the torrc stay untouched.
    grep -Ev '^(EntryNodes|ExitNodes|ExcludeNodes) ' "${cfg_file}" > "${tmp_cfg}" || return 1
    tor_relay_lines "${country}" >> "${tmp_cfg}" || return 1

    # Kill the target instance process, cache its DataDirectory under the old
    # country (when enabled), then rebuild the instance directory and restore
    # the cache for the destination country if one exists.
    old_country="$(awk -F',' -v i="${instance}" '$2 == i {print $3}' "${tor_instances_running_list}" 2>/dev/null)"
    terminate_runtime_pids "${pid}"
    save_tor_country_datadir_cache "${old_country}" "${instance_dir}"
    rm -rf "${instance_dir}"
    mkdir -p "${instance_dir}" || return 1
    mv "${tmp_cfg}" "${cfg_file}"
    if restore_tor_country_datadir_cache "${country}" "${instance_dir}"; then
        message_info "Restored cached DataDirectory for (${country}) on TOR instance ${instance}."
    fi
    [[ -n "${user_id}" ]] && chown -R "${user_id}" "${instance_dir}" 2>/dev/null
    chmod -R 700 "${instance_dir}"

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
    # Wait for the PID file instead of a blind fixed sleep.
    tries=0
    new_pid=""
    while [[ "${tries}" -lt 10 ]]; do
        new_pid="$(cat "${pidfile}" 2>/dev/null)"
        [[ -n "${new_pid}" ]] && break
        sleep 1
        tries=$((tries + 1))
    done
    if [[ -z "${new_pid}" ]]; then
        message_error "TOR instance ${instance} did not write its PID file (${pidfile})."
        return 1
    fi

    tmp_cfg="${tor_instances_running_list}.tmp"
    awk -F',' -v OFS=',' -v i="${instance}" -v c="${country}" -v p="_${new_pid}" \
        '$2 == i {$1 = p; $3 = c} {print}' "${tor_instances_running_list}" > "${tmp_cfg}" && mv "${tmp_cfg}" "${tor_instances_running_list}"
    return 0
}

# rebuild_current_country_list — current_country_list reflects only the
# countries actually in use after a single instance rotation.
rebuild_current_country_list(){
    local tmp="${tor_current_country_list}.tmp"
    awk -F',' '{print $3}' "${tor_instances_running_list}" 2>/dev/null | grep -v '^$' | sort -u > "${tmp}" && mv "${tmp}" "${tor_current_country_list}"
}
