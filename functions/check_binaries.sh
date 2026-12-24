#!/bin/bash
#############################################################
# Verify if all binaries there are in the system            #
#                                                           #
# This file is an essential part of g4sp4rz1nh0's execution! #
# And is responsible to get the functions:                  #
#                                                           #
#   * check_binaries                                        #
#   * show_dependencies                                     #
#                                                           #
#############################################################

check_binaries(){
    local count=0 binary

    for binary in haproxy tor expect privoxy curl; do
        if ! command -v "${binary}" > /dev/null 2>&1; then
            echo -e "The ${red}${binary} does not exist${reset} on the system!"
            ((count += 1))
        fi
    done
    if [[ "${dns_lb_enabled}" == "yes" ]] && ! command -v dnsdist > /dev/null 2>&1; then
        echo -e "The ${red}dnsdist does not exist${reset} on the system (required while dns_lb_enabled=\"yes\")!"
        ((count += 1))
    fi

    if [ "${count}" -gt 0 ]; then
        echo -e "Please, ${yellow}make sure${reset} you got all tools (binaries and scripts)."
        show_dependencies
    fi
}

show_dependencies(){
echo -e "This script has some dependencies and without it can't be executed.
Please install all dependencies and configure the appropriate configuration
file with the path for the binaries.

  DEPENDENCIES:

  Setup for local infrastructure
    1) haproxy     --> https://www.haproxy.org/
    2) tor         --> https://www.torproject.org/
    3) privoxy     --> https://www.privoxy.org/
    4) expect      --> https://core.tcl-lang.org/expect/index
    5) curl        --> https://curl.se/ (external proxy validation + source fetch)
    6) dnsdist     --> https://dnsdist.org/ (DNS load balancer; needed while dns_lb_enabled=\"yes\")
    7) proxychains-ng (optional, client-side; tool only generates its config)

  Only for setup remote infrastructure (handled by g4sp4rz1nh0-docker -r and
  --provision <subcommand> on the operator host: support/terraform/ + support/ansible/)
    5) terraform   --> https://www.terraform.io/
    6) ansible     --> https://www.ansible.com/

  VPN and host firewall/kill switch are NOT g4sp4rz1nh0 dependencies: they are
  configured on the host, outside this tool (the container just inherits the
  host default route / VPN).
  g4sp4rz1nh0-docker -r (operator host side) additionally uses docker, ssh, tar.

The g4sp4rz1nh0 execution ${red}failed${reset} at ${yellow}$(date +"%Y%m%d %H:%M")${reset} due missing tools!"
exit 1
}
