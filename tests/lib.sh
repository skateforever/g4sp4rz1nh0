#!/bin/bash
#############################################################
# g4sp4rz1nh0 test helpers                                  #
#                                                           #
# Pure bash, bash 3.2 / Linux compatible. Sourced by        #
# tests/run_tests.sh and by the tests/test_*.sh files.      #
#                                                           #
#   * t_fail / assert_eq / assert_contains ...              #
#   * t_tmpdir                                              #
#                                                           #
#############################################################

TESTS_PASSED=0
TESTS_FAILED=0
FAILED_TESTS=()

BASH_BIN="/bin/bash"
REPO_ROOT="${REPO_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

# t_fail <message> — ends the current test (runs inside a command
# substitution subshell, so exit 1 does not kill the runner).
t_fail(){
    printf '  %s\n' "$*" >&2
    exit 1
}

assert_eq(){
    local expected="$1" actual="$2" msg="${3:-values differ}"
    [[ "${expected}" == "${actual}" ]] || t_fail "${msg} (expected: '${expected}', got: '${actual}')"
}

assert_contains(){
    local haystack="$1" needle="$2" msg="${3:-missing text}"
    case "${haystack}" in
        *"${needle}"*) ;;
        *) t_fail "${msg} (missing: '${needle}')" ;;
    esac
}

assert_not_contains(){
    local haystack="$1" needle="$2" msg="${3:-unexpected text}"
    case "${haystack}" in
        *"${needle}"*) t_fail "${msg} (unexpected: '${needle}')" ;;
    esac
}

assert_rc(){
    local expected="$1" actual="$2" msg="${3:-wrong exit code}"
    [[ "${expected}" -eq "${actual}" ]] || t_fail "${msg} (expected rc ${expected}, got ${actual})"
}

# t_tmpdir — creates a per-test temp dir in T_TMP (never a fixed path).
t_tmpdir(){
    T_TMP="$(mktemp -d "${TMPDIR:-/tmp}/g4sp4rz1nh0_test.XXXXXX")" || t_fail "mktemp failed"
    trap 'rm -rf "${T_TMP}"' EXIT
}
