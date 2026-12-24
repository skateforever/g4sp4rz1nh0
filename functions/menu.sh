#!/bin/bash
#############################################################
# Menu options file for g4sp4rz1nh0 script                  #
#                                                           #
# This file is an essential part of g4sp4rz1nh0's execution!#
# And is responsible to get the functions:                  #
#                                                           #
#   * g4sp4rz1nh0_option_in                                 #
#   * g4sp4rz1nh0_option_takes_value                        #
#   * check_argument                                        #
#   * menu                                                  #
#                                                           #
#############################################################

# CLI option registry — single source of truth for g4sp4rz1nh0's options.
# Flat indexed arrays only (host may be bash 3.2: no associative arrays).
g4sp4rz1nh0_options=()
g4sp4rz1nh0_options+=(-c --countries -h --help -i --instances -k --kill -l --local -p --paranoid -r --remote -re --relay-enforcing)
g4sp4rz1nh0_options+=(-sd --shutdown)
g4sp4rz1nh0_options+=(-pm --proxy-mode -pl --proxy-list --validate-proxies --hold --remote-master --country-rotation --renew-circuits --status --status-loop)
g4sp4rz1nh0_relay_enforcing_modes=(entry exit speed none)
g4sp4rz1nh0_proxy_modes=(tor external both)
g4sp4rz1nh0_infra_types=(local remote)

g4sp4rz1nh0_option_in(){
    local needle="$1" _option
    shift
    for _option in "$@"; do
        [[ "${_option}" == "${needle}" ]] && return 0
    done
    return 1
}

g4sp4rz1nh0_option_takes_value(){
    case "$1" in
        -c|--countries|-i|--instances|-re|--relay-enforcing|-pm|--proxy-mode|-pl|--proxy-list)
            return 0 ;;
    esac
    return 1
}

check_argument(){
    local argument="$2"
    if [[ -z "${argument}" ]]; then
        echo -e "The argument of ${yellow}\"$1\"${reset} it can not be ${red}\"empty\"${reset} or you forgot to inform it, please, ${yellow}specify a valid one${reset}.\n"
        usage
    elif g4sp4rz1nh0_option_in "${argument}" "${g4sp4rz1nh0_options[@]}"; then
        echo -e "The argument of ${yellow}\"$1\"${reset} it can not be ${red}\"$2\"${reset}, please, ${yellow}specify a valid one${reset}.\n"
        usage
    fi
}

set_infra_type(){
    local candidate="$1"
    if [[ "${infra_type}" != "none" && "${infra_type}" != "${candidate}" ]]; then
        echo -e "You can't use -l|--local with -r|--remote to define the infrastructure."
        echo -e "Choice only one and rerun the $0.\n"
        usage
    fi
    infra_type="${candidate}"
    infra_check="yes"
}

menu(){
    args_count="$#"   # GLOBAL — read by the --shutdown "must be used alone" check
    while [ $# -ne 0 ]; do
        # The option registry is authoritative for what exists.
        if ! g4sp4rz1nh0_option_in "$1" "${g4sp4rz1nh0_options[@]}"; then
            echo -e "You are specifying the parameter ${yellow}$1${reset}, which is invalid.\n"
            usage
        fi
        case $1 in
            -h|--help)
                g4sp4rz1nh0_usage_body
                exit 0
                ;;
            -c|--countries)
                check_argument "$1" "$2"
                if [[ "$2" =~ ^[0-9]+$ ]] && [[ "$2" -gt 0 ]]; then
                    countries="$2"
                    countries_check="yes"
                    shift 2
                else
                    echo -e "You need to specify a positive number to \"-c|--countries\" option!\n"
                    usage
                fi
                ;;
            -i|--instances)
                check_argument "$1" "$2"
                if [[ "$2" =~ ^[0-9]+$ ]] && [[ "$2" -gt 0 ]]; then
                    instances_per_country="$2"
                    instances_check="yes"
                    shift 2
                else
                    echo -e "You need to specify a positive number to \"-i|--instances\" option!\n"
                    usage
                fi
                ;;
            -k|--kill)
                kill_check="yes"
                shift
                break
                ;;
            -sd|--shutdown)
                # Tears everything this run launched down. Must be used alone
                # (enforced in the entry script) — mirrors collector's
                # -sd|--shutdown. Host wrapper uses docker stop, which lands
                # on the --hold SIGTERM trap and calls the same stop function.
                shutdown_check="yes"
                shift
                ;;
            --hold)
                # Internal mode used by g4sp4rz1nh0-docker: after the stack is
                # up, stay in the foreground (holding the container alive)
                # until SIGTERM/SIGINT and then stop cleanly. Not in usage().
                hold_check="yes"
                shift
                ;;
            --remote-master)
                # Internal mode used by g4sp4rz1nh0-docker -r on the operator
                # side: HAProxy master only (no tor/privoxy), backends are the
                # SSH-tunneled remote nodes from remote_upstream_socks /
                # remote_upstream_http (injected by env). Not in usage().
                remote_master_check="yes"
                shift
                ;;
            -l|--local)
                set_infra_type "local"
                shift
                ;;
            -r|--remote)
                set_infra_type "remote"
                shift
                ;;
            -p|--paranoid)
                change_country_onthefly="yes"
                shift
                ;;
            -re|--relay-enforcing)
                check_argument "$1" "$2"
                if g4sp4rz1nh0_option_in "$2" "${g4sp4rz1nh0_relay_enforcing_modes[@]}"; then
                    relay_enforcing_mode="$2"
                    relay_enforcing_check="yes"
                    # Define the load-balance algorithm
                    if [ "${relay_enforcing_mode}" != "speed" ]; then
                        load_balancing_algorithm="roundrobin"
                        haproxy_http_reuse="never"
                    else
                        load_balancing_algorithm="leastconn"
                        haproxy_http_reuse="safe"
                    fi
                    shift 2
                else
                    echo -e "You need to specify a valid relay enforcing mode (${yellow}entry${reset}, ${yellow}exit${reset}, ${yellow}speed${reset} or ${yellow}none${reset}) to \"-re|--relay-enforcing\" option!\n"
                    usage
                fi
                ;;
            --country-rotation)
                watchdog_check="yes"
                shift
                ;;
            --renew-circuits)
                renew_circuits_check="yes"
                shift
                ;;
            --status)
                status_check="yes"
                shift
                ;;
            --status-loop)
                status_loop_check="yes"
                shift
                ;;
            -pm|--proxy-mode)
                check_argument "$1" "$2"
                if g4sp4rz1nh0_option_in "$2" "${g4sp4rz1nh0_proxy_modes[@]}"; then
                    proxy_mode="$2"
                    proxy_mode_check="yes"
                    shift 2
                else
                    echo -e "You need to specify a valid proxy mode (${yellow}tor${reset}, ${yellow}external${reset} or ${yellow}both${reset}) to \"-pm|--proxy-mode\" option!\n"
                    usage
                fi
                ;;
            -pl|--proxy-list)
                check_argument "$1" "$2"
                external_proxies_file="$2"
                proxy_list_check="yes"
                shift 2
                ;;
            --validate-proxies)
                validate_proxies_check="yes"
                shift
                ;;
            *)
                echo -e "You are specifying the parameter ${yellow}$1${reset}, which is invalid.\n"
                usage
                ;;
        esac
    done
}
