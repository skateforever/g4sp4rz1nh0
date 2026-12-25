#!/bin/bash
##################################################################
# Usage / help output                                            #
#                                                                #
# This file is an essential part of g4sp4rz1nh0's execution!     #
# And is responsible to get the functions:                       #
#                                                                #
#   * g4sp4rz1nh0_usage_body [with-docker]                      #
#   * usage                                                      #
#                                                                #
##################################################################

g4sp4rz1nh0_usage_body(){
    # Collector usage.sh style: Basic usage / Options / Notes, aligned
    # flag|long-option column and tab-indented continuation lines.
    # usage() adds exit 1; g4sp4rz1nh0-docker calls with-docker.
    local with_docker="${1:-}"
    (
    echo "Basic usage:"
    echo -e "       ${yellow}$0${reset} ${green}-i 2 -c 15 -re exit -l${reset}"
    echo -e "       ${yellow}$0${reset} ${green}-i 2 -c 5 -re exit -l -pm both${reset}"
    echo -e "       ${yellow}$0${reset} ${green}-pm external -l${reset}"
    echo -e "       ${yellow}$0${reset} ${green}--validate-proxies${reset}"
    echo -e "       ${yellow}$0${reset} ${green}-i 2 -c 5 -re speed -l -p${reset}"
    echo ""
    echo "Options: "
    echo -e "\t-c  |--countries <N>           - Number of TOR countries (C)OUNTRIES [${red}needed unless${reset} ${yellow}-pm external${reset}]."
    echo -e "\t-h  |--help                    - Show this help and exit 0."
    echo -e "\t-i  |--instances <N>           - Number of TOR (I)NSTANCES per country [${red}needed unless${reset} ${yellow}-pm external${reset}]."
    echo -e "\t-k  |--kill                    - Terminate previous execution of $0, ignoring all other options."
    echo -e "\t-l  |--local                   - Run the LOCAL stack on this host/container (HAProxy + Privoxy + TOR and/or external proxies) [${red}needed to execute the stack${reset}]."
    echo -e "\t\t\t\t        Not needed for ${yellow}--validate-proxies${reset} (standalone validation only)."
    echo -e "\t-p  |--paranoid                - Force country change from time to time (TOR modes only). Each instance gets a random lifetime"
    echo -e "\t\t\t\t        (keep_same_country_for_at_least..change_country_interval, 170-200s) and one instance rotates at a time."
    echo -e "\t\t\t\t        Disabled when my_country_list is fixed, with 5 or fewer countries, -re none, or -pm external."
    echo -e "\t-pm |--proxy-mode <mode>       - Where proxy traffic comes from:"
    echo -e "\t\t\t\t        ${yellow}tor${reset}      TOR instances only (default)."
    echo -e "\t\t\t\t        ${yellow}external${reset} no TOR processes, no dnsdist, no rotation; ONLY validated external proxies"
    echo -e "\t\t\t\t                 (-i/-c/-re are optional; ${yellow}-l${reset} is still required to start the stack)."
    echo -e "\t\t\t\t        ${yellow}both${reset}     TOR instances + validated external proxies in the same HAProxy master"
    echo -e "\t\t\t\t                 (parallel; TOR flags -i/-c/-re required; DNS LB still covers only TOR)."
    echo -e "\t\t\t\t        ${red}WARNING:${reset} public/free proxies can log, inject or modify traffic and break opsec/anonymity."
    echo -e "\t-pl |--proxy-list <file>       - Local external proxy candidate file (overrides external_proxies_file; remote sources still apply)."
    echo -e "\t\t\t\t        One per line: http://[user:pass@]host:port, socks5://[user:pass@]host:port or host:port (http)."
    echo -e "\t\t\t\t        Blank lines and # comments are ignored. Extra list URLs/local files can be added to"
    echo -e "\t\t\t\t        external_proxy_sources=() in conf.d/g4sp4rz1nh0_external_proxies.conf (remote list URLs;"
    echo -e "\t\t\t\t        optional http|/socks5| prefix tags bare host:port lines; defaults ship with public list sites)."
    echo -e "\t-r  |--remote                  - Configure a remote infrastructure [${red}needed if your infra is remote${reset}], orchestrated from the host"
    echo -e "\t\t\t\t        by ${yellow}g4sp4rz1nh0-docker -r${reset}: remote_nodes from g4sp4rz1nh0_remote.conf run local mode in Docker behind"
    echo -e "\t\t\t\t        their HOST-side VPN; a local HAProxy master fronts them over SSH."
    echo -e "\t-re |--relay-enforcing <mode>  - Defines the (R)ELAY (E)NFORCING TOR approach [${red}needed unless${reset} ${yellow}-pm external${reset}]:"
    echo -e "\t\t\t\t        1) ${yellow}entry${reset}: country as EntryNodes; another country as ExitNodes (Round Robin)."
    echo -e "\t\t\t\t        2) ${yellow}exit${reset}:  country as ExitNodes; another country as EntryNodes (Round Robin); bypasses"
    echo -e "\t\t\t\t                GeoIP restrictions but reduces the number of available exits."
    echo -e "\t\t\t\t        3) ${yellow}speed${reset}: same country for EntryNodes and ExitNodes; other countries excluded"
    echo -e "\t\t\t\t                (Least Connections Round Robin; faster, weaker anonymity in-country)."
    echo -e "\t\t\t\t        4) ${yellow}none${reset}:  no country enforced; Tor chooses relays in accepted_countries;"
    echo -e "\t\t\t\t                blacklist_countries remain excluded (Round Robin)."
    echo -e "\t-sd |--shutdown                - Tears down everything this execution launched (TOR, Privoxy, HAProxy, helper modes) and removes"
    echo -e "\t\t\t\t        ${yellow}${g4sp4rz1nh0_dir_temp_files}${reset}. ${red}Must be used alone${reset}."
    echo -e "\t    |--status                  - Print a runtime status snapshot (endpoints, stats credentials, mode, instances/countries)."
    echo -e "\t    |--validate-proxies        - Standalone validation only (does not start TOR/HAProxy/Privoxy). Loads candidates from"
    echo -e "\t\t\t\t        external_proxies_file/-pl + remote external_proxy_sources (curl), probes every candidate with curl"
    echo -e "\t\t\t\t        against external_proxy_validation_url, and writes ONLY working proxies, sorted by latency:"
    echo -e "\t\t\t\t        ${red}required_success${reset} out of attempts must return HTTP 1xx-3xx and average latency must be"
    echo -e "\t\t\t\t        <= ${yellow}external_proxy_max_latency_ms${reset}."
    echo -e "\t\t\t\t        Output: ${yellow}/tmp/g4sp4rz1nh0/proxies_validated.txt${reset} and host copy"
    echo -e "\t\t\t\t        ${yellow}support/proxies/validated.txt${reset}. Needs only bash/curl/awk/sort. The same validation runs"
    echo -e "\t\t\t\t        automatically at every ${yellow}-pm external${reset} / ${yellow}-pm both${reset} start (unless a fresh cached list is reused via"
    echo -e "\t\t\t\t        ${yellow}external_proxy_reuse_validated${reset}, see conf.d); active backends are capped"
    echo -e "\t\t\t\t        by external_proxy_max_candidates before probing and external_proxy_max_active at activation."
    echo -e "\t\t\t\t        HTTP proxies go through one Privoxy each (Basic auth supported);"
    echo -e "\t\t\t\t        SOCKS5 proxies go through Privoxy (user:pass supported) and no-auth SOCKS5 proxies are also"
    echo -e "\t\t\t\t        added directly to the SOCKS backend. With no TOR and no no-auth SOCKS5 proxy, SOCKS ${haproxy_master_socks_port}"
    echo -e "\t\t\t\t        is omitted and HTTP ${haproxy_master_proxy_port} stays."
    if [[ "${with_docker}" == "with-docker" ]]; then
    echo -e "\t    |--logs                    - Follow the local container logs."
    echo -e "\t    |--provision <subcommand>  - VPS fleet provisioning: plan | apply | output | configure | destroy."
    echo -e "\t    |--proxychains             - Regenerate the HOST-side proxychains.conf for the published endpoints."
    echo -e "\t    |--image-build             - Build the Docker image (${g4sp4rz1nh0_docker_image})."
    echo -e "\t    |--image-rm                - Remove the local Docker image."
    fi
    echo ""
    echo "Notes:"
    echo -e "\t- External proxy workflow: cp support/templates/proxies.txt.example support/proxies/proxies.txt;"
    echo -e "\t  fill it, validate with ${yellow}--validate-proxies${reset}, then run ${yellow}-pm external -l${reset} (isolated, replaces TOR)"
    echo -e "\t  or ${yellow}-i 2 -c 5 -re exit -l -pm both${reset} (parallel with TOR)."
    echo -e "\t- External proxy cache: ${yellow}external_proxy_reuse_validated=\"yes\"${reset} makes -pm external/both reuse the validated"
    echo -e "\t  list while younger than ${yellow}external_proxy_validated_ttl${reset} (default 1800s; 0 = no expiry). ${yellow}--validate-proxies${reset}"
    echo -e "\t  always revalidates from scratch."
    echo -e "\t- External health checks: set ${yellow}haproxy_health_check_url_external${reset} in g4sp4rz1nh0_haproxy.conf"
    echo -e "\t  (empty = haproxy_health_check_url). TOR backends always use haproxy_health_check_url."
    echo -e "\t- Configuration is split by function into ${yellow}conf.d/g4sp4rz1nh0_*.conf${reset} (core, remote, haproxy,"
    echo -e "\t  privoxy, dns, tor, external_proxies)."
    echo -e "\t- TOR bridges (restrictive networks, ${yellow}conf.d/g4sp4rz1nh0_tor.conf${reset}): set ${yellow}tor_use_bridges=\"yes\"${reset} and fill"
    echo -e "\t  ${yellow}tor_bridges=(\"obfs4 ...\" ...)${reset} without the Bridge keyword; each torrc gets UseBridges 1 + one Bridge line per entry."
    echo -e "\t- Config is validated at startup (exit 1): ports 1-65535 without collisions (SOCKS/HTTP/stats/dns),"
    echo -e "\t  numeric timeouts/limits and countries/instances, {CC} country lists, proxy_mode, yes/no flags, http(s) URLs."
    echo -e "\t- Ports are configurable in ${yellow}g4sp4rz1nh0_haproxy.conf${reset} (SOCKS ${haproxy_master_socks_port}, HTTP ${haproxy_master_proxy_port}, stats ${haproxy_master_proxy_stat_port})"
    echo -e "\t  and ${yellow}g4sp4rz1nh0_dns.conf${reset} (container ${dns_lb_port}, host ${dns_lb_host_port:-${dns_lb_port}})."
    echo -e "\t- DNS LB (dnsdist, dns_lb_enabled=\"yes\"): ${yellow}${dns_lb_listen_addr}:${dns_lb_port}${reset} in the runtime (host ${yellow}${dns_lb_host_port:-${dns_lb_port}}${reset})"
    echo -e "\t  UDP/TCP over TOR instances (only -pm tor or -pm both)."
    echo -e "\t- Client helpers: ${yellow}/tmp/g4sp4rz1nh0/proxychains.conf${reset} (+ ~/.proxychains when writable); shell proxy env in ~/.bashrc."
    echo -e "\t- VPN and host firewall/kill switch stay on the host, outside g4sp4rz1nh0."
    echo -e "\t- Stop everything with ${yellow}$0 --kill${reset}."
    echo -e "\t- Stats password is redacted by default (${yellow}********${reset}) in summaries, ${yellow}--status${reset}/${yellow}--status-loop${reset} and logs."
    echo -e "\t  Reveal it with ${yellow}redact_stats_password=\"no\"${reset} in ${yellow}g4sp4rz1nh0_core.conf${reset} or ${yellow}G4SP4RZ1NH0_SHOW_SECRETS=yes${reset} (HAProxy auth is unchanged)."
    echo ""
    ) 1>&2
}

usage(){
    g4sp4rz1nh0_usage_body
    exit 1
}
