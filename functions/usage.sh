#!/bin/bash
##################################################################
# Usage / help output                                            #
#                                                                #
# This file is an essential part of g4sp4rz1nh0's execution!     #
# And is responsible to get the functions:                       #
#                                                                #
#   * g4sp4rz1nh0_usage_body                                     #
#   * usage                                                      #
#                                                                #
##################################################################

g4sp4rz1nh0_usage_body(){
    (
    echo "Usage:"
    echo -e "Sintax sample: ${yellow}$0${reset} ${green}-i 2 -c 15 -re exit -l${reset}"
    echo ""
    echo "Options:"
    echo -e "\t-c |--countries         : Defines the number of (C)OUNTRIES. [${red}needed${reset}]"
    echo -e "\t-i |--instances         : Defines the number of (I)NSTANCES per country. [${red}needed${reset}]"
    echo -e "\t-k |--kill              : Will terminate previous execution of $0, ignoring all other options."
    echo -e "\t-l |--local             : Configure a local infrastructure for g4sp4rz1nh0 [${red}needed if your infra is local${reset}]"
    echo -e "\t\t\t  the local infrastructure containing HAProxy, Privoxy and TOR."
    echo -e "\t-p |--paranoid          : Force change country from time to time to make identification more difficult."
    echo -e "\t\t\t  Each instance gets a random lifetime (keep_same_country_for_at_least..change_country_interval,"
    echo -e "\t\t\t  170-200s by default) and only one instance is rotated at a time. Disabled when"
    echo -e "\t\t\t  my_country_list is fixed, with 5 or fewer countries, or with -re none."
    echo -e "\t-r |--remote            : Configure a remote infrastructure for g4sp4rz1nh0 [${red}needed if your infra is remote${reset}]"
    echo -e "\t\t\t  Orchestrated from the host by g4sp4rz1nh0-docker -r: remote_nodes from"
    echo -e "\t\t\t  conf.d/g4sp4rz1nh0.conf each run local mode in Docker behind their"
    echo -e "\t\t\t  HOST-side VPN; a local HAProxy master fronts them over SSH."
    echo -e "\t-re|--relay-enforcing   : Defines the (R)ELAY (E)NFORCING approach. [${red}needed${reset}]"
    echo -e "\t-sd|--shutdown          : Tears down everything this execution launched (TOR, Privoxy, HAProxy,"
    echo -e "\t\t\t  helper modes) and removes ${g4sp4rz1nh0_dir_temp_files}. ${red}Must be used alone${reset}."
    echo -e "\t--status                : Print a runtime status snapshot (endpoints, stats credentials, instances/countries)."
    echo ""
    echo "                           Ps: To setup the list of countries you must edit the configuration"
    echo "                           file. This options will control how the script will manipulate the"
    echo "                           TOR ENTRY NODE and the TOR EXIT NODE."
    echo ""
    echo "                           The options for the (R)elay (E)nforcing are:"
    echo "                           1) entry: Sets a specific country as ENTRY relay"
    echo "                                     and will use a different country as EXIT relay."
    echo "                                     The load balancing algorithm is: Round Robin."
    echo ""
    echo "                           2) exit:  Sets a specific country as EXIT relay"
    echo "                                     and will use a different country as ENTRY relay."
    echo "                                     This option give you the control of the EXIT relays and"
    echo "                                     could be used to bypass GeoIP protections."
    echo "                                     Whoever reduces the number of EXIT realys available."
    echo "                                     The load balancing algorithm is: Round Robin."
    echo ""
    echo "                           3) speed: This option is the fastest option because reduces the"
    echo "                                     delay between the hops of relays inside TOR network by"
    echo "                                     setting the same country as ENTRY and EXIT node."
    echo "                                     All other countries will be set as EXCLUDE NODES, so the"
    echo "                                     middle relay will hopefully also be selected inside the"
    echo "                                     same country."
    echo ""
    echo "                                     The load balancing algorithm for this option is:"
    echo "                                     Least Connections Round Robin."
    echo ""
    echo "                                     This algorithm sends the next request for the instances"
    echo "                                     with least number of request in the queue but still"
    echo "                                     performing the load balancing between all other instances."
    echo ""
    echo "                                     Do not use this option for sensitive activities because"
    echo "                                     it could reduce the security if you consider that your"
    echo "                                     adversary could easily compromise a TOR ENTRY-NODE and"
    echo "                                     a TOR EXIT-NODE in the same country."
    echo ""
    echo "                                     Some countries doesn't have ENTRY GUARDS and EXIT NODES"
    echo "                                     enough to create a valid circuits."
    echo ""
    echo "                                     Keep your eyes on the health check URL to identify"
    echo "                                     countries with this issue. By default the health check is:"
    echo "                                     http://127.0.0.1:63537/g4sp4rz1nh0_tor_status"
    echo ""
    echo "                           4) none:  Does not enforce a specific country for ENTRY or EXIT."
    echo "                                     TOR chooses relays freely within accepted_countries and"
    echo "                                     ExcludeNodes still removes blacklist_countries."
    echo "                                     The load balancing algorithm is: Round Robin."
    echo ""
    echo "Notes:"
    echo -e "\t- Configuration lives in ${yellow}conf.d/g4sp4rz1nh0.conf${reset} (docker, haproxy, tor, privoxy, countries, paths)."
    echo -e "\t- ${yellow}-p|--paranoid${reset} is driven by a helper mode (${yellow}--country-rotation${reset}) of this same script."
    echo -e "\t- Container (VPN stays on the host): ${yellow}./g4sp4rz1nh0-docker -i 2 -c 5 -re exit -l${reset}."
    echo -e "\t- DNS load balancer (dnsdist, dns_lb_enabled=\"yes\"): ${yellow}127.0.0.1:5353${reset} (udp/tcp) load-balanced over every TOR instance DNSPort."
    echo -e "\t- Client helpers: proxychains config under ${yellow}/tmp/g4sp4rz1nh0/proxychains.conf${reset} (and ~/.proxychains when writable); shell proxy env in ~/.bashrc."
    echo -e "\t- Remote fleet: ${yellow}./g4sp4rz1nh0-docker -r -i 2 -c 5 -re exit${reset}; VPS + VPN via ${yellow}--provision${reset} (support/terraform + support/ansible)."
    echo -e "\t- VPN and the host firewall/kill switch are managed on the host, ${red}outside g4sp4rz1nh0${reset}."
    echo -e "\t- Stop everything with ${yellow}$0 --kill${reset}."
    ) 1>&2
}

usage(){
    g4sp4rz1nh0_usage_body
    exit 1
}
