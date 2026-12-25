#!/bin/bash
#############################################################
# TOR instance config body (torrc) rendered per instance     #
#                                                           #
# This file is an essential part of g4sp4rz1nh0's execution! #
# And is responsible to get the functions:                  #
#                                                           #
#   * torrc_config_body                                     #
#                                                           #
#############################################################

# torrc_config_body — prints the per-instance torrc (everything except the
# EntryNodes/ExitNodes/ExcludeNodes lines, which tor_relay_lines() writes
# first). Relies on the runtime globals prepared by functions/tor.sh:
# tor_current_instance, tor_current_socks_port, tor_current_control_port,
# tor_pass, torrc_strict_nodes, and the parameters from
# conf.d/g4sp4rz1nh0_tor.conf.
torrc_config_body(){
cat <<EOF
SocksPort ${tor_listen_addr}:${tor_current_socks_port}
#This LOG options do not compromise your security.
Log notice file ${tor_logdir}/tor${tor_current_instance}/${tor_logname}${tor_current_instance}.log
#This options INFO and DEBUG can put in the log sensitive data.
#avoid to use it if possible, or just use for debug.
#Log info file ${tor_logdir}/tor${tor_current_instance}/${tor_logname}${tor_current_instance}.log
#Log debug file ${tor_logdir}/tor${tor_current_instance}/${tor_logname}${tor_current_instance}.log
RunAsDaemon 1
CookieAuthentication 0
ControlPort ${tor_listen_addr}:${tor_current_control_port}
HashedControlPassword ${tor_pass}
PidFile ${tor_dir_temp_files}/tor${tor_current_instance}/tor${tor_current_instance}.pid
DataDirectory ${tor_dir_temp_files}/tor${tor_current_instance}
DirCache 1
DataDirectoryGroupReadable 0
CacheDirectory ${tor_dir_temp_files}/tor${tor_current_instance}
CacheDirectoryGroupReadable 0
DisableDebuggerAttachment 1
FetchDirInfoEarly 0
FetchDirInfoExtraEarly 0
FetchHidServDescriptors 1
FetchServerDescriptors 1
FetchUselessDescriptors 0
KeepalivePeriod ${minimum_timeout}
ProtocolWarnings 1
TruncateLogFile 1
SafeLogging 1
KeepBindCapabilities auto
HardwareAccel 0
AvoidDiskWrites 0
ExtendByEd25519ID auto
NoExec 1
EnforceDistinctSubnets 1
TransPort 0
NATDPort 0
ConstrainedSockSize 8192
UseGuardFraction auto
UseMicrodescriptors auto
ClientUseIPv4 1
ClientUseIPv6 0
ClientPreferIPv6ORPort auto
PathsNeededToBuildCircuits -1
# ClientBootstrapConsensus* options: TOR defaults are already aggressive
# (authority initial delay 6s, authority-only/fallback 0s, max tries 3) and the
# old project's schedule lists were removed — the *Schedule variants are
# deprecated in current TOR and the *InitialDelay ones take a single value.
WarnPlaintextPorts ${tor_warn_plaintext_ports}
CircuitBuildTimeout ${tor_circuit_build_timeout}
LearnCircuitBuildTimeout ${tor_learn_circuit_build_timeout}
CircuitsAvailableTimeout ${tor_circuits_available_timeout}
CircuitStreamTimeout ${tor_circuit_stream_timeout}
ClientOnly ${tor_client_only}
ConnectionPadding ${tor_connection_padding}
ReducedConnectionPadding ${tor_reduced_connection_padding}
GeoIPExcludeUnknown ${tor_geoip_exclude_unknown}
StrictNodes ${torrc_strict_nodes}
FascistFirewall ${tor_fascist_firewall}
FirewallPorts ${tor_firewall_ports}
NewCircuitPeriod ${tor_new_circuit_period}
MaxCircuitDirtiness $(random_int $((tor_max_circuit_dirtiness / 2)) "${tor_max_circuit_dirtiness}")
MaxClientCircuitsPending ${tor_max_client_circuits_pending}
SocksTimeout $((tor_circuit_stream_timeout + minimum_timeout))
UseEntryGuards ${tor_use_entry_guards}
NumEntryGuards ${tor_num_entry_guards}
AutomapHostsOnResolve 0
AutomapHostsSuffixes ${tor_automap_hosts_suffixes}
SafeSocks ${tor_safe_socks}
TestSocks ${tor_test_socks}
AllowNonRFC953Hostnames ${tor_allow_nonrfc953_hostnames}
ClientRejectInternalAddresses ${tor_client_reject_internal_addresses}
DownloadExtraInfo ${tor_download_extra_info}
# OptimisticData is obsolete/skipped in TOR >= 0.4.8 (always enabled).
EOF
    # RejectPlaintextPorts is only emitted when explicitly configured: an
    # empty directive value is rejected by TOR.
    if [[ -n "${tor_reject_plaintext_ports}" ]]; then
        echo "RejectPlaintextPorts ${tor_reject_plaintext_ports}"
    fi
    # ConfluxClientUX only exists on TOR >= 0.4.8 (ConfluxEnabled stays at
    # TOR's default "auto", i.e. consensus decides): emit only when set.
    if [[ -n "${tor_conflux_client_ux}" ]]; then
        echo "ConfluxClientUX ${tor_conflux_client_ux}"
    fi
    # Optional DNSPort per instance (dnsdist load balances over them).
    if [[ "${dns_lb_enabled}" == "yes" && -n "${tor_current_dns_port}" ]]; then
        echo "DNSPort ${tor_listen_addr}:${tor_current_dns_port}"
    fi
    # Optional HTTPTunnelPort per instance (direct HTTP proxy to TOR).
    if [[ "${tor_http_tunnel_enabled}" == "yes" && -n "${tor_current_http_tunnel_port}" ]]; then
        echo "HTTPTunnelPort ${tor_listen_addr}:${tor_current_http_tunnel_port}"
    fi
    # Optional upstream proxy for TOR OR connections (layered VPS/proxy chain).
    if [[ -n "${tor_https_proxy}" ]]; then
        echo "HTTPSProxy ${tor_https_proxy}"
        if [[ -n "${tor_https_proxy_auth}" ]]; then
            echo "HTTPSProxyAuthenticator ${tor_https_proxy_auth}"
        fi
    fi
    # Optional bridges (obfs4/meek/snowflake/etc.) for restrictive networks.
    if [[ "${tor_use_bridges}" == "yes" ]]; then
        echo "UseBridges 1"
        local bridge
        for bridge in "${tor_bridges[@]}"; do
            [[ -z "${bridge}" ]] && continue
            echo "Bridge ${bridge}"
        done
    fi
}
