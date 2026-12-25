#!/bin/bash
#############################################################
# External proxy parsing / candidate extraction tests       #
#############################################################

load_external_proxies(){
    g4sp4rz1nh0_path="${REPO_ROOT}"
    # shellcheck source=/dev/null
    source "${REPO_ROOT}/functions/external_proxies.sh"
}

test_normalize_bare_host_port_defaults_to_http(){
    load_external_proxies
    assert_eq "http://1.2.3.4:8080" "$(normalize_external_proxy_line "1.2.3.4:8080")" "bare host:port"
    assert_eq "http://proxy.example.com:3128" "$(normalize_external_proxy_line "proxy.example.com:3128")" "bare hostname"
}

test_normalize_accepts_http_socks5_and_socks5h(){
    load_external_proxies
    assert_eq "http://1.2.3.4:8080" "$(normalize_external_proxy_line "HTTP://1.2.3.4:8080")" "uppercase http"
    assert_eq "socks5://1.2.3.4:1080" "$(normalize_external_proxy_line "socks5://1.2.3.4:1080")" "socks5"
    assert_eq "socks5://1.2.3.4:1080" "$(normalize_external_proxy_line "SOCKS5H://1.2.3.4:1080")" "socks5h normalized to socks5"
    assert_eq "http://1.2.3.4:8080" "$(normalize_external_proxy_line "http://1.2.3.4:8080/some/path")" "path stripped"
}

test_normalize_keeps_credentials(){
    load_external_proxies
    assert_eq "socks5://user:pass@1.2.3.4:1080" \
        "$(normalize_external_proxy_line "socks5://user:pass@1.2.3.4:1080")" "socks5 creds"
    assert_eq "http://user:pass@1.2.3.4:8080" \
        "$(normalize_external_proxy_line "user:pass@1.2.3.4:8080")" "bare creds default to http"
}

test_normalize_trims_whitespace_and_cr(){
    load_external_proxies
    local line out
    line="$(printf '  HTTP://1.2.3.4:8080\r')"
    out="$(normalize_external_proxy_line "${line}")" || t_fail "trimmed line must normalize"
    assert_eq "http://1.2.3.4:8080" "${out}" "trimmed/CR line"
}

test_normalize_rejects_invalid_lines(){
    load_external_proxies
    local sample out rc
    for sample in "" "# comment" "ftp://1.2.3.4:21" "1.2.3.4" "1.2.3.4:0" "1.2.3.4:65536" \
        "1.2.3.4:abc" "bad host:80" "1.2.3.4:80 5.6.7.8:90" "http://:8080"; do
        out="$(normalize_external_proxy_line "${sample}")"
        rc=$?
        assert_rc 1 "${rc}" "must reject '${sample}'"
        assert_eq "" "${out}" "must not output for '${sample}'"
    done
}

test_parse_external_proxy_sets_globals(){
    load_external_proxies
    parse_external_proxy "http://user:pass@1.2.3.4:8080"
    assert_eq "http" "${ep_scheme}" "scheme"
    assert_eq "user:pass" "${ep_creds}" "creds"
    assert_eq "1.2.3.4" "${ep_host}" "host"
    assert_eq "8080" "${ep_port}" "port"
    assert_eq "1.2.3.4:8080" "${ep_hostport}" "hostport"

    parse_external_proxy "socks5://proxy.example.com:1080"
    assert_eq "socks5" "${ep_scheme}" "socks5 scheme"
    assert_eq "" "${ep_creds}" "no creds"
    assert_eq "proxy.example.com" "${ep_host}" "hostname"
    assert_eq "1080" "${ep_port}" "port"
}

test_parse_external_proxy_source_handles_hint_prefix(){
    load_external_proxies
    parse_external_proxy_source "socks5|https://example.com/list.txt"
    assert_eq "socks5" "${ep_source_scheme}" "socks5 hint"
    assert_eq "https://example.com/list.txt" "${ep_source_target}" "url target"
    parse_external_proxy_source "http|/tmp/local-list.txt"
    assert_eq "http" "${ep_source_scheme}" "http hint"
    assert_eq "/tmp/local-list.txt" "${ep_source_target}" "local target"
    parse_external_proxy_source "https://example.com/list.txt"
    assert_eq "" "${ep_source_scheme}" "no hint"
    assert_eq "https://example.com/list.txt" "${ep_source_target}" "plain url"
    parse_external_proxy_source "ftp|https://example.com/list.txt"
    assert_eq "" "${ep_source_scheme}" "unknown prefix ignored"
    assert_eq "ftp|https://example.com/list.txt" "${ep_source_target}" "unknown prefix kept in target"
}

test_append_extracts_from_plain_text(){
    load_external_proxies
    t_tmpdir
    local out_file="${T_TMP}/out.txt"
    printf '# comment\n\n1.1.1.1:8080\nhttp://2.2.2.2:3128\nsocks5://3.3.3.3:1080\nuser:pass@4.4.4.4:8888\n' > "${T_TMP}/list.txt"
    : > "${out_file}"
    append_external_proxy_candidates_from_file "${T_TMP}/list.txt" "" "${out_file}" || t_fail "append failed"
    assert_eq "http://1.1.1.1:8080
http://2.2.2.2:3128
socks5://3.3.3.3:1080
http://user:pass@4.4.4.4:8888" "$(cat "${out_file}")" "plain text candidates"
}

test_append_hint_socks5_applies_to_bare_lines_only(){
    load_external_proxies
    t_tmpdir
    local out_file="${T_TMP}/out.txt"
    printf '1.1.1.1:1080\nhttp://2.2.2.2:3128\nsocks5://3.3.3.3:1080\n' > "${T_TMP}/list.txt"
    : > "${out_file}"
    append_external_proxy_candidates_from_file "${T_TMP}/list.txt" "socks5" "${out_file}" || t_fail "append failed"
    assert_eq "socks5://1.1.1.1:1080
http://2.2.2.2:3128
socks5://3.3.3.3:1080" "$(cat "${out_file}")" "hint applies to bare lines, explicit scheme wins"
}

test_append_extracts_from_html_table(){
    load_external_proxies
    t_tmpdir
    local out_file="${T_TMP}/out.txt"
    printf '<table><tr><td>1.2.3.4</td><td>8080</td></tr><tr><td>5.6.7.8</td><td>3128</td></tr></table>\n' > "${T_TMP}/list.html"
    : > "${out_file}"
    append_external_proxy_candidates_from_file "${T_TMP}/list.html" "" "${out_file}" || t_fail "append failed"
    assert_eq "http://1.2.3.4:8080
http://5.6.7.8:3128" "$(cat "${out_file}")" "html table cells"
}

test_append_extracts_from_json_csv_text(){
    load_external_proxies
    t_tmpdir
    local out_file="${T_TMP}/out.txt"
    printf '{"proxy":"socks5://user:pass@9.9.9.9:1080","ip":"8.8.8.8:3128"}\n1.2.3.4:8080,5.6.7.8:3128\n' > "${T_TMP}/list.json"
    : > "${out_file}"
    append_external_proxy_candidates_from_file "${T_TMP}/list.json" "" "${out_file}" || t_fail "append failed"
    assert_eq "socks5://user:pass@9.9.9.9:1080
http://8.8.8.8:3128
http://1.2.3.4:8080
http://5.6.7.8:3128" "$(cat "${out_file}")" "embedded tokens"
}

test_append_hint_applies_to_embedded_tokens(){
    load_external_proxies
    t_tmpdir
    local out_file="${T_TMP}/out.txt"
    printf '<b>5.6.7.8:1080</b>\n' > "${T_TMP}/list.html"
    : > "${out_file}"
    append_external_proxy_candidates_from_file "${T_TMP}/list.html" "socks5" "${out_file}" || t_fail "append failed"
    assert_eq "socks5://5.6.7.8:1080" "$(cat "${out_file}")" "hint on embedded token"
}

test_append_ignores_empty_and_comment_files(){
    load_external_proxies
    t_tmpdir
    local out_file="${T_TMP}/out.txt"
    printf '# only comments\n\n' > "${T_TMP}/list.txt"
    : > "${out_file}"
    append_external_proxy_candidates_from_file "${T_TMP}/list.txt" "" "${out_file}" || t_fail "append failed"
    assert_eq "" "$(cat "${out_file}")" "no candidates"
}

test_count_validated_respects_max_active(){
    load_external_proxies
    t_tmpdir
    external_proxies_validated_file="${T_TMP}/validated.txt"
    printf 'http://1.1.1.1:80\nsocks5://2.2.2.2:1080\nhttp://3.3.3.3:80\n' > "${external_proxies_validated_file}"
    external_proxy_max_active="0"
    assert_eq "3" "$(count_validated_external_proxies)" "uncapped"
    external_proxy_max_active="2"
    assert_eq "2" "$(count_validated_external_proxies)" "capped"
}

test_count_socks_direct_only_no_auth_socks5(){
    load_external_proxies
    t_tmpdir
    external_proxies_validated_file="${T_TMP}/validated.txt"
    printf 'http://1.1.1.1:80\nsocks5://2.2.2.2:1080\nsocks5://u:p@3.3.3.3:1080\nsocks5://4.4.4.4:1080\n' > "${external_proxies_validated_file}"
    external_proxy_max_active="0"
    assert_eq "2" "$(count_external_socks_direct_proxies)" "no-auth socks5 only"
    external_proxy_max_active="3"
    assert_eq "1" "$(count_external_socks_direct_proxies)" "cap counts every active proxy"
}
