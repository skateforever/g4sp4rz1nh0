#!/bin/bash
#############################################################
# HAProxy config bodies rendered into the master proxy cfg  #
#                                                           #
# This file is an essential part of g4sp4rz1nh0's execution!#
# And is responsible to get the functions:                  #
#                                                           #
#   * haproxy_config_body                                   #
#   * haproxy_security_headers_body                         #
#   * haproxy_tor_backend_body                              #
#   * haproxy_tor_server_line                               #
#   * haproxy_privoxy_backend_body                          #
#   * haproxy_external_privoxy_backend_body                 #
#   * haproxy_privoxy_server_line                           #
#                                                           #
#############################################################

# haproxy_external_health_check_url — health-check URL for external proxy
# backends (empty haproxy_health_check_url_external falls back to
# haproxy_health_check_url).
haproxy_external_health_check_url(){
    if [[ -n "${haproxy_health_check_url_external:-}" ]]; then
        printf '%s' "${haproxy_health_check_url_external}"
    else
        printf '%s' "${haproxy_health_check_url}"
    fi
}

# haproxy_privoxy_health_check_url — URL for the main PRIVOXY_INSTANCES
# backend: external-only pools use the external URL when set (no TOR servers
# there); otherwise the TOR URL.
haproxy_privoxy_health_check_url(){
    if [[ "${tor_enabled}" != "yes" && "${external_enabled}" == "yes" ]]; then
        haproxy_external_health_check_url
    else
        printf '%s' "${haproxy_health_check_url}"
    fi
}

# haproxy_external_privoxy_split_enabled — true when TOR and external proxies
# share the HTTP frontend but need different health-check URLs; external
# Privoxy servers then go to their own EXT_PRIVOXY_INSTANCES backend.
haproxy_external_privoxy_split_enabled(){
    [[ "${tor_enabled}" == "yes" && "${external_enabled}" == "yes" ]] || return 1
    [[ -n "${haproxy_health_check_url_external:-}" && "${haproxy_health_check_url_external}" != "${haproxy_health_check_url}" ]]
}

# haproxy_external_privoxy_split_percent — share (1-99) of frontend requests
# routed to EXT_PRIVOXY_INSTANCES, proportional to the external vs TOR Privoxy
# backend counts.
haproxy_external_privoxy_split_percent(){
    local ext="${external_proxy_active_count:-0}" tor pct total
    [[ "${ext}" =~ ^[0-9]+$ ]] || ext=0
    tor=$(( ${countries:-0} * ${instances_per_country:-0} ))
    total=$(( ext + tor ))
    if [[ "${total}" -le 0 ]]; then
        printf '50'
        return 0
    fi
    pct=$(( ext * 100 / total ))
    if [[ "${pct}" -lt 1 ]]; then
        pct=1
    elif [[ "${pct}" -gt 99 ]]; then
        pct=99
    fi
    printf '%s' "${pct}"
}

# haproxy_config_body — global/defaults/stats/frontends. Backends and server
# lines are appended after (functions/haproxy.sh) as TOR and PRIVOXY
# instances come up.
haproxy_config_body(){
    local proxy_frontend_extra=""
    if [[ "${haproxy_enable_http_frontend:-yes}" == "yes" ]] && haproxy_external_privoxy_split_enabled; then
        proxy_frontend_extra="$(printf '\n    use_backend EXT_PRIVOXY_INSTANCES if { rand(100) lt %s }' "$(haproxy_external_privoxy_split_percent)")"
    fi
cat <<EOF
global
    daemon
    maxconn 2000
    maxcompcpuusage 50
    spread-checks 5

defaults
    timeout connect 5s
    timeout server $((tor_circuit_stream_timeout + minimum_timeout))s
    timeout client ${haproxy_master_client_timeout}s
    timeout check ${minimum_timeout}s

listen stats
    bind  ${haproxy_listen_addr}:${haproxy_master_proxy_stat_port}
    mode http
    stats  auth ${user_id}:${rand_pass}
    stats  enable
    stats  hide-version
    stats  realm Ghost\\ Busters
    stats  uri ${haproxy_master_proxy_stat_uri}
    stats refresh 2s
EOF
    if [[ "${haproxy_enable_socks_frontend:-yes}" == "yes" ]]; then
cat <<EOF

frontend MASTER_SOCKS
    bind ${haproxy_listen_addr}:${haproxy_master_socks_port}
    default_backend TOR_INSTANCES
EOF
    fi
    if [[ "${haproxy_enable_http_frontend:-yes}" == "yes" ]]; then
cat <<EOF

frontend MASTER_PROXY
    bind ${haproxy_listen_addr}:${haproxy_master_proxy_port}
    default_backend PRIVOXY_INSTANCES
    mode http${proxy_frontend_extra}
$(haproxy_security_headers_body)
$(haproxy_spoof_tor_browser_headers_body)
EOF
    fi
}

# haproxy_spoof_tor_browser_headers_body — optional plaintext-HTTP request
# header rewrite to look like a Tor Browser request
# (haproxy_spoof_tor_browser_headers="yes").
haproxy_spoof_tor_browser_headers_body(){
    [[ "${haproxy_spoof_tor_browser_headers}" == "yes" ]] || return 0
cat <<EOF
    ###################### HTTP HEADER TOR BROWNSER SPOOFING FOR HTTP SITES ######################
    #                                                                                            #
    #            Rewrite the http header to looks like a normal TOR BRONSER Header.              #
    #                                                                                            #
    ##############################################################################################
    http-request del-header X-Forwarded-For
    http-request del-header x-forwarded-for
    http-request del-header Proxy-Connection
    http-request del-header Upgrade-Insecure-Requests
    http-request del-header Accept-Language
    http-request del-header Accept-Encoding
    http-request del-header Connection
    http-request del-header Pragma
    http-request del-header Cache-Control
    http-request del-header User-Agent
    http-request del-header Accept
    http-request del-header DNT
    http-request add-header User-Agent "${tor_browser_user_agent}"
    http-request add-header Accept "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8"
    http-request add-header Accept-Language "en-US,en;q=0.5"
    http-request add-header Accept-Encoding "gzip, deflate"
    http-request add-header Connection "keep-alive"
    http-request add-header Upgrade-Insecure-Requests "1"
EOF
}

# haproxy_security_headers_body — optional HTTP response hardening headers
# (include_security_headers_in_http_response="yes"). Values containing ";"
# are quoted, otherwise HAProxy treats the rest of the line as a comment.
haproxy_security_headers_body(){
    [[ "${include_security_headers_in_http_response}" == "yes" ]] || return 0
cat <<EOF
    http-response del-header X-Frame-Options
    http-response del-header X-XSS-Protection
    http-response del-header X-Content-Type-Options
    http-response del-header Strict-Transport-Security
    http-response del-header Referrer-Policy
    http-response set-header X-Frame-Options DENY
    http-response set-header X-XSS-Protection "1; mode=block"
    http-response set-header X-Content-Type-Options nosniff
    http-response set-header Strict-Transport-Security "max-age=31536000; includeSubDomains; preload"
    http-response set-header Referrer-Policy no-referrer-when-downgrade
EOF
}

haproxy_tor_backend_body(){
cat <<EOF

backend TOR_INSTANCES
    mode tcp
    option redispatch 1
    retries $((retries * countries * instances_per_country))
    # TCP payload is never replayed after it was sent: retry only when the
    # connection could not be established (POST/exploit requests must not be
    # duplicated on the target by a retry/redispatch).
    retry-on conn-failure
    balance ${load_balancing_algorithm}
EOF
}

# haproxy_tor_server_line <instance> <socks_port>
haproxy_tor_server_line(){
printf '    server TOR_INSTANCE_%s %s:%s check inter %s fall %s rise %s observe layer4 minconn 1 maxconn %s\n' \
    "$1" "${tor_listen_addr}" "$2" "${haproxy_health_check_interval_socks}" "${haproxy_health_check_max_fail}" "${haproxy_health_check_min_success_socks}" "${max_concurrent_request}"
}

# haproxy_tor_external_server_line <index> <host> <port> — external SOCKS5
# proxy added to the SOCKS backend (only no-auth SOCKS5 proxies are added
# here: HAProxy mode tcp cannot inject a SOCKS5 user:pass handshake).
haproxy_tor_external_server_line(){
printf '    server EXT_SOCKS_INSTANCE_%s %s:%s check inter %s fall %s rise %s observe layer4 minconn 1 maxconn %s\n' \
    "$1" "$2" "$3" "${haproxy_health_check_interval_socks}" "${haproxy_health_check_max_fail}" "${haproxy_health_check_min_success_socks}" "${max_concurrent_request}"
}

# haproxy_health_check_host [url] — host part of a health-check URL (defaults
# to haproxy_health_check_url), used as the Host header of the HTTP checks.
haproxy_health_check_host(){
    local url="${1:-${haproxy_health_check_url}}"
    printf '%s' "${url}" | sed -E 's|^https?://([^/:]+).*|\1|'
}

# haproxy_privoxy_backend_body [backend_name] [health_check_url] — HTTP backend
# with the layer7 Privoxy health check. External-only pools pass/derive the
# external health URL; TOR-only uses haproxy_health_check_url.
haproxy_privoxy_backend_body(){
    local backend_name="${1:-PRIVOXY_INSTANCES}"
    local health_check_url="${2:-}"
    [[ -n "${health_check_url}" ]] || health_check_url="$(haproxy_privoxy_health_check_url)"
    local health_check_host
    health_check_host="$(haproxy_health_check_host "${health_check_url}")"
cat <<EOF

backend ${backend_name}
    retries $((retries * countries * instances_per_country))
    option redispatch 1
    option http-server-close
    mode http
    # L7 retries can replay non-idempotent requests (POST/PUT/DELETE...):
    # disable them for POST and only retry retryable connection errors.
    retry-on all-retryable-errors
    http-request disable-l7-retry if METH_POST
    http-reuse ${haproxy_http_reuse}
    balance ${load_balancing_algorithm}
    option httpchk GET ${health_check_url} HTTP/1.1
    http-check send hdr Host "${health_check_host}" hdr User-Agent "${tor_browser_user_agent}" hdr Accept "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8" hdr Accept-Language "en-US,en;q=0.5" hdr Accept-Encoding "gzip, deflate" hdr Connection keep-alive hdr Upgrade-Insecure-Requests 1
    default-server error-limit 1 on-error mark-down
EOF
}

# haproxy_external_privoxy_backend_body — dedicated backend for external
# Privoxy instances when a distinct haproxy_health_check_url_external splits
# them from the TOR PRIVOXY_INSTANCES backend.
haproxy_external_privoxy_backend_body(){
    haproxy_privoxy_backend_body EXT_PRIVOXY_INSTANCES "$(haproxy_external_health_check_url)"
}

# haproxy_privoxy_server_line <instance> <privoxy_port> [label]
# label defaults to PRIVOXY_INSTANCE (external proxies pass EXT_PRIVOXY_INSTANCE).
haproxy_privoxy_server_line(){
    local label="${3:-PRIVOXY_INSTANCE}"
printf '    server %s_%s %s:%s check inter %s fall %s rise %s observe layer7 minconn 1 maxconn %s\n' \
    "${label}" "$1" "${privoxy_listen_addr}" "$2" "${haproxy_health_check_interval_http}" "${haproxy_health_check_max_fail}" "${haproxy_health_check_min_success_http}" "${max_concurrent_request}"
}

# haproxy_remote_server_lines <endpoints_csv> <label> <layer4|layer7>
#   endpoints_csv: "host:port,host:port,..." (one per remote tunneled node)
#   label: server name prefix (SOCKS / HTTP)
# Prints one `server` line per endpoint for the remote master backends.
haproxy_remote_server_lines(){
    local endpoints_csv="$1" label="$2" check_kind="$3"
    local endpoint index=0 list
    list="$(printf '%s\n' "${endpoints_csv}" | tr ',' '\n')"
    for endpoint in ${list}; do
        index=$((index + 1))
        if [[ "${check_kind}" == "layer7" ]]; then
            printf '    server REMOTE_%s_%s %s check inter %s fall %s rise %s observe layer7\n' \
                "${label}" "${index}" "${endpoint}" "${haproxy_health_check_interval_http}" "${haproxy_health_check_max_fail}" "${haproxy_health_check_min_success_http}"
        else
            printf '    server REMOTE_%s_%s %s check inter %s fall %s rise %s observe layer4\n' \
                "${label}" "${index}" "${endpoint}" "${haproxy_health_check_interval_socks}" "${haproxy_health_check_max_fail}" "${haproxy_health_check_min_success_socks}"
        fi
    done
}

# haproxy_remote_master_body — HAProxy master for the remote fleet
# (--remote-master mode): no tor/privoxy locally, just two frontends whose
# backends are the SSH-tunneled remote nodes (remote_upstream_socks /
# remote_upstream_http, injected by g4sp4rz1nh0-docker -r via env).
haproxy_remote_master_body(){
    local health_check_host
    health_check_host="$(haproxy_health_check_host)"
cat <<EOF
global
    daemon
    maxconn 2000
    maxcompcpuusage 50
    spread-checks 5

defaults
    timeout connect 5s
    timeout server $((tor_circuit_stream_timeout + minimum_timeout))s
    timeout client ${haproxy_master_client_timeout}s
    timeout check ${minimum_timeout}s

listen stats
    bind  ${haproxy_listen_addr}:${haproxy_master_proxy_stat_port}
    mode http
    stats  auth ${user_id}:${rand_pass}
    stats  enable
    stats  hide-version
    stats  realm Ghost\ Busters
    stats  uri ${haproxy_master_proxy_stat_uri}
    stats refresh 2s

frontend MASTER_SOCKS
    bind ${haproxy_listen_addr}:${haproxy_master_socks_port}
    default_backend REMOTE_SOCKS

backend REMOTE_SOCKS
    mode tcp
    option redispatch 1
    retries ${retries}
    retry-on conn-failure
    balance ${remote_load_balancing_algorithm}
$(haproxy_remote_server_lines "${remote_upstream_socks}" "SOCKS" "layer4")

frontend MASTER_PROXY
    bind ${haproxy_listen_addr}:${haproxy_master_proxy_port}
    mode http
    default_backend REMOTE_HTTP

backend REMOTE_HTTP
    mode http
    option redispatch 1
    retries ${retries}
    retry-on all-retryable-errors
    http-request disable-l7-retry if METH_POST
    http-reuse ${haproxy_http_reuse:-never}
    balance ${remote_load_balancing_algorithm}
    option httpchk GET ${haproxy_health_check_url} HTTP/1.1
    http-check send hdr Host "${health_check_host}" hdr User-Agent "${tor_browser_user_agent}" hdr Accept "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8" hdr Accept-Language "en-US,en;q=0.5" hdr Accept-Encoding "gzip, deflate" hdr Connection keep-alive hdr Upgrade-Insecure-Requests 1
$(haproxy_remote_server_lines "${remote_upstream_http}" "HTTP" "layer7")
EOF
}
