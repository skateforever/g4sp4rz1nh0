#!/bin/bash
#############################################################
# Create the structure                                      #
#                                                           #
# This file is an essential part of g4sp4rz1nh0's execution! #
# And is responsible to get the functions:                  #
#                                                           #
#   * create_directory_structure                            #
#                                                           #
#############################################################

create_directory_structure(){
    local directories=("${g4sp4rz1nh0_dir_temp_files}" "${tor_dir_temp_files}" "${hidden_services_dir_temp_files}" "${privoxy_dir_temp_files}" "${haproxy_dir_temp_files}")
    local dir

    if [[ -z "${g4sp4rz1nh0_dir_temp_files}" || -z "${tor_dir_temp_files}" || -z "${hidden_services_dir_temp_files}" || -z "${privoxy_dir_temp_files}" || -z "${haproxy_dir_temp_files}" ]]; then
        echo "Look at the configuration files, as there is no structure configured to be created!"
        exit 1
    fi

    for dir in "${directories[@]}"; do
        if ! mkdir -p "${dir}"; then
            echo "The directory ${dir} is necessary and has not been created, check what is happening that $0 is failing to create the directory."
            rm -rf "${g4sp4rz1nh0_dir_temp_files}"
            exit 1
        fi
    done

    # Adjusting the permissions of the temp tree: only the current user.
    [[ -n "${user_id}" ]] && chown -R "${user_id}" "${g4sp4rz1nh0_dir_temp_files}" 2>/dev/null
    chmod -R 700 "${g4sp4rz1nh0_dir_temp_files}"
}
