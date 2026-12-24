#!/bin/bash
#############################################################
# dnsdist config bodies rendered into the DNS LB config     #
#                                                           #
# This file is an essential part of g4sp4rz1nh0's execution!#
# And is responsible to get the functions:                  #
#                                                           #
#   * dnsdist_config_header                                 #
#   * dnsdist_server_block                                  #
#                                                           #
#############################################################

# dnsdist_config_header — global dnsdist policy. One newServer() block per
# TOR instance is appended by dnsdist_server_block() (sources/functions).
dnsdist_config_header(){
cat <<EOF
-- g4sp4rz1nh0 DNS load balancer (dnsdist)
-- Load-balances DNS queries over every TOR instance DNSPort.
setServerPolicy(${dns_lb_policy})
EOF
}

# dnsdist_server_block <dns_port> <instance> — backend entry for one TOR
# DNSPort with TOR-DNS health checks (checkName derived from the HAProxy
# health-check host).
dnsdist_server_block(){
    local dns_port="$1" instance="$2" check_name
    check_name="$(haproxy_health_check_host)"
cat <<EOF
-- TOR instance ${instance}
newServer({
  address="${tor_listen_addr}:${dns_port}",
  qps=$((max_concurrent_request + dns_lb_qps_extra)),
  retries=${retries},
  tcpConnectTimeout=${dns_lb_timeout},
  tcpSendTimeout=${dns_lb_timeout},
  tcpRecvTimeout=${dns_lb_timeout},
  maxCheckFailures=${haproxy_health_check_max_fail},
  checkInterval=${dns_lb_check_interval},
  checkName="${check_name}.",
  mustResolve=true,
  useClientSubnet=true,
  rise=${haproxy_health_check_min_success_socks}
})
EOF
}
