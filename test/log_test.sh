#!/usr/bin/env zsh

source "${${(%):-%N}:A:h}/../init.sh"

failed=0

assert_eq() {
  local label="$1"
  local expected="$2"
  local actual="$3"
  if [[ "${actual}" != "${expected}" ]]; then
    echo "FAIL [${label}]: expected '${expected}', got '${actual}'"
    failed=1
  fi
}

# 1. debug is suppressed by default
(
  unset ZSHEF_DEBUG ZSHEF_LOG_LEVEL
  local out err
  local tmp_err
  tmp_err="$(mktemp)"
  out="$(zshef::util::log::debug "hidden message" 2>"${tmp_err}")"
  assert_eq "debug default status" "0" "$?"
  err="$(cat "${tmp_err}")"
  rm -f "${tmp_err}"
  assert_eq "debug default stdout empty" "" "${out}"
  assert_eq "debug default stderr empty" "" "${err}"
  exit ${failed}
) || failed=1

# 2. debug prints when ZSHEF_DEBUG=1 or ZSHEF_LOG_LEVEL=debug
(
  export ZSHEF_DEBUG=1
  unset ZSHEF_LOG_LEVEL
  local out
  out="$(zshef::util::log::debug "visible debug")"
  [[ "${out}" == *"[ZSHEF][DEBUG] visible debug" ]] || {
    echo "FAIL [debug ZSHEF_DEBUG=1]: got '${out}'"
    failed=1
  }

  unset ZSHEF_DEBUG
  export ZSHEF_LOG_LEVEL="debug"
  out="$(zshef::util::log::debug "level debug")"
  [[ "${out}" == *"[ZSHEF][DEBUG] level debug" ]] || {
    echo "FAIL [debug ZSHEF_LOG_LEVEL=debug]: got '${out}'"
    failed=1
  }
  exit ${failed}
) || failed=1

# 3. error writes to stderr and nothing to stdout
(
  local out err tmp_err
  tmp_err="$(mktemp)"
  out="$(zshef::util::log::error "boom" 2>"${tmp_err}")"
  err="$(cat "${tmp_err}")"
  rm -f "${tmp_err}"
  assert_eq "error stdout empty" "" "${out}"
  [[ "${err}" == *"[ZSHEF][ERROR] boom" ]] || {
    echo "FAIL [error stderr]: got '${err}'"
    failed=1
  }
  exit ${failed}
) || failed=1

# 4. non-TTY piped output contains no ANSI escape sequences
(
  export ZSHEF_DEBUG=1
  local out err tmp_err
  tmp_err="$(mktemp)"
  out="$({
    zshef::util::log::echo "plain echo"
    zshef::util::log::header "plain header"
    zshef::util::log::debug "plain debug"
    zshef::util::log::error "plain error"
  } 2>"${tmp_err}")"
  err="$(cat "${tmp_err}")"
  rm -f "${tmp_err}"
  if [[ "${out}" == *$'\e['* ]]; then
    echo "FAIL [non-TTY stdout ANSI]: found escape sequence in '${out}'"
    failed=1
  fi
  if [[ "${err}" == *$'\e['* ]]; then
    echo "FAIL [non-TTY stderr ANSI]: found escape sequence in '${err}'"
    failed=1
  fi
  exit ${failed}
) || failed=1

# 5. special flags and backslash sequences are printed literally
(
  local out
  out="$(zshef::util::log::echo '-n literal\nline')"
  [[ "${out}" == *"[ZSHEF] -n literal\\nline" ]] || {
    echo "FAIL [literal echo]: got '${out}'"
    failed=1
  }
  exit ${failed}
) || failed=1

exit ${failed}
