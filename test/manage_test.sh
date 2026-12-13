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

# 1. is_installed checks empty arg without exiting, installed command, and missing command
(
  zshef::util::mng::is_installed ""
  assert_eq "is_installed empty" "1" "$?"

  zshef::util::mng::is_installed "zsh"
  assert_eq "is_installed zsh" "0" "$?"

  zshef::util::mng::is_installed "__nonexistent_zshef_cmd__"
  assert_eq "is_installed missing" "1" "$?"
  exit ${failed}
) || failed=1

# 2. is_defined only matches zsh functions, not external commands or empty arg
(
  zshef::util::mng::is_defined ""
  assert_eq "is_defined empty" "1" "$?"

  zshef::util::mng::is_defined "ls"
  assert_eq "is_defined external cmd ls" "1" "$?"

  function __zshef_test_dummy_fn() { :; }
  zshef::util::mng::is_defined "__zshef_test_dummy_fn"
  assert_eq "is_defined function" "0" "$?"
  exit ${failed}
) || failed=1

# 3. unset removes all lifecycle hooks for cmd while leaving other commands intact
(
  function zshef::install() { :; }
  function zshef::install::before() { :; }
  function zshef::install::macos() { :; }
  function zshef::install::osx() { :; }
  function zshef::install::debian() { :; }
  function zshef::install::linux::after() { :; }
  function zshef::update() { :; }

  zshef::util::mng::unset ""
  assert_eq "unset empty status" "1" "$?"

  zshef::util::mng::unset "install"
  assert_eq "unset install status" "0" "$?"

  for fn in \
    zshef::install \
    zshef::install::before \
    zshef::install::macos \
    zshef::install::osx \
    zshef::install::debian \
    zshef::install::linux::after
  do
    zshef::util::mng::is_defined "${fn}"
    assert_eq "unset removed ${fn}" "1" "$?"
  done

  zshef::util::mng::is_defined "zshef::update"
  assert_eq "unset kept zshef::update" "0" "$?"
  exit ${failed}
) || failed=1

exit ${failed}
