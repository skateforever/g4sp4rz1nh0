#!/bin/bash
#############################################################
# CLI help / usage tests (no root, no services, no writes)  #
#############################################################

run_cli(){
    G4SP4RZ1NH0_NO_BANNER=yes "${BASH_BIN}" "${REPO_ROOT}/g4sp4rz1nh0" "$@" 2>&1
}

# with_stub_binaries — no-arg / option-error paths call check_binaries, so put
# harmless stubs first in PATH (only command -v is used before usage exits).
with_stub_binaries(){
    local binary
    t_tmpdir
    mkdir -p "${T_TMP}/bin"
    for binary in haproxy tor expect privoxy curl dnsdist; do
        printf '#!/bin/sh\nexit 0\n' > "${T_TMP}/bin/${binary}"
        chmod +x "${T_TMP}/bin/${binary}"
    done
    PATH="${T_TMP}/bin:${PATH}"
}

test_help_short_exits_zero(){
    local out rc
    out="$(run_cli -h)"
    rc=$?
    assert_rc 0 "${rc}" "-h must exit 0"
    assert_contains "${out}" "Basic usage:" "usage header"
    assert_contains "${out}" "-h  |--help" "help option line"
    assert_contains "${out}" "--validate-proxies" "validate-proxies option"
    assert_contains "${out}" "Notes:" "usage notes"
    assert_not_contains "${out}" "without parameters" "usage must not print no-arg notice"
}

test_help_long_exits_zero(){
    local out rc
    out="$(run_cli --help)"
    rc=$?
    assert_rc 0 "${rc}" "--help must exit 0"
    assert_contains "${out}" "Basic usage:" "usage header"
    assert_contains "${out}" "-pm |--proxy-mode" "proxy-mode option"
}

test_help_hides_banner_when_disabled(){
    local out
    out="$(run_cli -h)"
    assert_not_contains "${out}" "by skate4ever" "banner suppressed by G4SP4RZ1NH0_NO_BANNER=yes"
}

test_no_arguments_prints_usage_and_fails(){
    with_stub_binaries
    local out rc
    out="$(run_cli)"
    rc=$?
    assert_rc 1 "${rc}" "no arguments must exit 1"
    assert_contains "${out}" "without parameters" "no-arg notice"
    assert_contains "${out}" "Basic usage:" "usage printed"
}

test_invalid_option_fails_with_usage(){
    with_stub_binaries
    local out rc
    out="$(run_cli --definitely-not-an-option)"
    rc=$?
    assert_rc 1 "${rc}" "invalid option must exit 1"
    assert_contains "${out}" "invalid" "invalid option message"
    assert_contains "${out}" "Basic usage:" "usage printed"
}

test_invalid_proxy_mode_fails_with_usage(){
    with_stub_binaries
    local out rc
    out="$(run_cli -pm bogus)"
    rc=$?
    assert_rc 1 "${rc}" "invalid proxy mode must exit 1"
    assert_contains "${out}" "valid proxy mode" "proxy mode message"
    assert_contains "${out}" "Basic usage:" "usage printed"
}
