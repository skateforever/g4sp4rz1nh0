#!/bin/bash
#############################################################
# Config split: loading order, preflight and template parity #
#############################################################

load_utils(){
    g4sp4rz1nh0_path="${REPO_ROOT}"
    # shellcheck source=/dev/null
    source "${REPO_ROOT}/functions/utils.sh"
}

test_source_config_loads_every_file(){
    load_utils
    source_g4sp4rz1nh0_config "${REPO_ROOT}" || t_fail "source_g4sp4rz1nh0_config failed"

    # one representative variable per conf.d file
    assert_eq '\033[32m' "${green}" "core colours"
    assert_eq "/tmp/g4sp4rz1nh0" "${g4sp4rz1nh0_dir_temp_files}" "core runtime root"
    assert_eq "/tmp/g4sp4rz1nh0-remote" "${remote_state_dir}" "remote"
    assert_eq "127.0.0.1" "${haproxy_listen_addr}" "haproxy"
    assert_eq "63536" "${haproxy_master_proxy_port}" "haproxy port"
    assert_eq "6999" "${privoxy_start_port}" "privoxy"
    assert_eq "5353" "${dns_lb_port}" "dns"
    assert_eq "4999" "${start_socks_port}" "tor"
    assert_eq "tor" "${proxy_mode}" "external_proxies"
    assert_eq "${REPO_ROOT}/support/proxies/proxies.txt" "${external_proxies_file}" "external_proxies_file"
}

test_source_config_follows_declared_order(){
    load_utils
    t_tmpdir
    mkdir -p "${T_TMP}/conf.d"
    local name
    for name in g4sp4rz1nh0_core.conf g4sp4rz1nh0_remote.conf g4sp4rz1nh0_haproxy.conf \
        g4sp4rz1nh0_privoxy.conf g4sp4rz1nh0_dns.conf g4sp4rz1nh0_tor.conf \
        g4sp4rz1nh0_external_proxies.conf; do
        printf 'order_log="${order_log}%s "\n' "${name#g4sp4rz1nh0_}" > "${T_TMP}/conf.d/${name}"
    done
    order_log=""
    source_g4sp4rz1nh0_config "${T_TMP}" || t_fail "source_g4sp4rz1nh0_config failed"
    assert_eq "core.conf remote.conf haproxy.conf privoxy.conf dns.conf tor.conf external_proxies.conf " \
        "${order_log}" "config load order"
}

test_source_config_fails_on_missing_or_empty_file(){
    load_utils
    t_tmpdir
    mkdir -p "${T_TMP}/conf.d"
    cp "${REPO_ROOT}/conf.d/g4sp4rz1nh0_core.conf" "${T_TMP}/conf.d/"
    : > "${T_TMP}/conf.d/g4sp4rz1nh0_remote.conf"
    local out rc
    out="$(source_g4sp4rz1nh0_config "${T_TMP}" 2>&1)"
    rc=$?
    assert_rc 1 "${rc}" "missing conf file must fail"
    assert_contains "${out}" "Missing configuration file" "missing conf message"
    assert_contains "${out}" "g4sp4rz1nh0_remote.conf" "empty conf file counted as missing"
}

test_check_config_files_ok(){
    load_utils
    local out rc
    out="$(check_config_files "${REPO_ROOT}" 2>&1)"
    rc=$?
    assert_rc 0 "${rc}" "complete conf.d must pass preflight"
    assert_eq "" "${out}" "preflight prints nothing when complete"
}

test_check_config_files_missing_lists_template_and_cp(){
    load_utils
    t_tmpdir
    mkdir -p "${T_TMP}/conf.d" "${T_TMP}/support/templates"
    local name
    for name in g4sp4rz1nh0_core.conf g4sp4rz1nh0_remote.conf g4sp4rz1nh0_haproxy.conf \
        g4sp4rz1nh0_privoxy.conf g4sp4rz1nh0_tor.conf g4sp4rz1nh0_external_proxies.conf; do
        cp "${REPO_ROOT}/conf.d/${name}" "${T_TMP}/conf.d/"
    done
    cp "${REPO_ROOT}/support/templates/g4sp4rz1nh0_dns.conf.example" "${T_TMP}/support/templates/"
    cp "${REPO_ROOT}/support/templates/proxies.txt.example" "${T_TMP}/support/templates/"

    local out rc
    out="$(check_config_files "${T_TMP}" 2>&1)"
    rc=$?
    assert_rc 1 "${rc}" "missing conf file must fail preflight"
    assert_contains "${out}" "conf.d/g4sp4rz1nh0_dns.conf" "missing file listed"
    assert_contains "${out}" "template: support/templates/g4sp4rz1nh0_dns.conf.example" "template listed"
    assert_contains "${out}" "cp \"${T_TMP}/support/templates/g4sp4rz1nh0_dns.conf.example\" \"${T_TMP}/conf.d/g4sp4rz1nh0_dns.conf\"" "cp hint"
    assert_contains "${out}" "support/templates/proxies.txt.example" "reference templates listed"
}

test_check_config_files_missing_template_warns(){
    load_utils
    t_tmpdir
    mkdir -p "${T_TMP}/conf.d" "${T_TMP}/support/templates"
    local out rc
    out="$(check_config_files "${T_TMP}" 2>&1)"
    rc=$?
    assert_rc 1 "${rc}" "empty conf.d must fail preflight"
    assert_contains "${out}" "template support/templates/g4sp4rz1nh0_core.conf.example also missing" "missing template warning"
}

test_conf_files_match_templates(){
    load_utils
    local name
    for name in "${g4sp4rz1nh0_config_files[@]}"; do
        [[ -s "${REPO_ROOT}/conf.d/${name}" ]] || t_fail "conf.d/${name} missing or empty"
        [[ -s "${REPO_ROOT}/support/templates/${name}.example" ]] || t_fail "support/templates/${name}.example missing or empty"
        diff -q "${REPO_ROOT}/conf.d/${name}" "${REPO_ROOT}/support/templates/${name}.example" > /dev/null \
            || t_fail "conf.d/${name} differs from support/templates/${name}.example"
    done
}

test_scripts_pass_bash_n(){
    local f out
    for f in "${REPO_ROOT}/g4sp4rz1nh0" "${REPO_ROOT}/g4sp4rz1nh0-docker" \
        "${REPO_ROOT}"/functions/*.sh "${REPO_ROOT}"/sources/*.sh \
        "${REPO_ROOT}"/conf.d/*.conf "${REPO_ROOT}"/tests/*.sh; do
        [[ -f "${f}" ]] || continue
        out="$("${BASH_BIN}" -n "${f}" 2>&1)" || t_fail "bash -n failed for ${f}: ${out}"
    done
}
