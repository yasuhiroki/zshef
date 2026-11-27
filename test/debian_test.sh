#!/usr/bin/env zsh

source ${${(%):-%N}:A:h}/../init.sh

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

setup_mocks() {
  TEST_TMPDIR="$(mktemp -d)"
  MOCK_BIN="${TEST_TMPDIR}/bin"
  MOCK_LOG="${TEST_TMPDIR}/cmd.log"
  mkdir -p "${MOCK_BIN}"
  : > "${MOCK_LOG}"

  cat <<'EOF' > "${MOCK_BIN}/sudo"
#!/usr/bin/env zsh
echo "sudo:$*" >> "${MOCK_LOG}"
"$@"
EOF

  cat <<'EOF' > "${MOCK_BIN}/apt"
#!/usr/bin/env zsh
echo "apt:$*" >> "${MOCK_LOG}"
EOF

  cat <<'EOF' > "${MOCK_BIN}/apt-get"
#!/usr/bin/env zsh
echo "apt-get:$*" >> "${MOCK_LOG}"
EOF

  chmod +x "${MOCK_BIN}/sudo" "${MOCK_BIN}/apt" "${MOCK_BIN}/apt-get"
  export MOCK_LOG
  export PATH="${MOCK_BIN}:${PATH}"
}

cleanup_mocks() {
  [[ -n "${TEST_TMPDIR:-}" && -d "${TEST_TMPDIR}" ]] && rm -rf "${TEST_TMPDIR}"
}

trap cleanup_mocks EXIT
setup_mocks

(
  unset ZSHEF_DEBIAN_USE_SUDO
  assert_eq "sudo unset" "sudo" "$(_zshef::util::os::debian::install::cmd::sudo)"
  exit ${failed}
) || failed=1

for val in "" "0" "false" "FALSE" "no" "NO"; do
  (
    export ZSHEF_DEBIAN_USE_SUDO="${val}"
    assert_eq "sudo disabled (${val})" "" "$(_zshef::util::os::debian::install::cmd::sudo)"
    exit ${failed}
  ) || failed=1
done

for val in "1" "true" "TRUE" "yes" "YES" "sudo"; do
  (
    export ZSHEF_DEBIAN_USE_SUDO="${val}"
    assert_eq "sudo enabled (${val})" "sudo" "$(_zshef::util::os::debian::install::cmd::sudo)"
    exit ${failed}
  ) || failed=1
done

(
  export ZSHEF_DEBIAN_USE_SUDO="doas"
  assert_eq "sudo custom doas" "doas" "$(_zshef::util::os::debian::install::cmd::sudo)"
  export ZSHEF_DEBIAN_USE_SUDO="sudo -n"
  assert_eq "sudo custom flags" "sudo -n" "$(_zshef::util::os::debian::install::cmd::sudo)"
  exit ${failed}
) || failed=1

(
  unset ZSHEF_DEBIAN_USE_SUDO ZSHEF_DEBIAN_INSTALL_CMD
  : > "${MOCK_LOG}"
  zshef::util::os::debian::install "gh"
  zshef::util::os::debian::update "gh"
  expected=$'sudo:apt install gh\napt:install gh\nsudo:apt upgrade gh\napt:upgrade gh'
  assert_eq "install/update default sudo" "${expected}" "$(cat "${MOCK_LOG}")"
  exit ${failed}
) || failed=1

(
  export ZSHEF_DEBIAN_USE_SUDO=""
  unset ZSHEF_DEBIAN_INSTALL_CMD
  : > "${MOCK_LOG}"
  zshef::util::os::debian::install "gh"
  zshef::util::os::debian::update "gh"
  expected=$'apt:install gh\napt:upgrade gh'
  assert_eq "install/update sudo empty" "${expected}" "$(cat "${MOCK_LOG}")"
  exit ${failed}
) || failed=1

(
  export ZSHEF_DEBIAN_USE_SUDO="false"
  export ZSHEF_DEBIAN_INSTALL_CMD="apt-get"
  : > "${MOCK_LOG}"
  zshef::util::os::debian::install "gh"
  zshef::util::os::debian::update "gh"
  expected=$'apt-get:install gh\napt-get:upgrade gh'
  assert_eq "install/update sudo false and apt-get" "${expected}" "$(cat "${MOCK_LOG}")"
  exit ${failed}
) || failed=1

exit ${failed}
