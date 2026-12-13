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

  cat <<'EOF' > "${MOCK_BIN}/dpkg"
#!/usr/bin/env zsh
echo "dpkg:$*" >> "${MOCK_LOG}"
if [[ "$1" == "--print-architecture" ]]; then
  echo "${MOCK_ARCH:-amd64}"
fi
EOF

  cat <<'EOF' > "${MOCK_BIN}/dpkg-query"
#!/bin/sh
echo "dpkg-query:$*" >> "${MOCK_LOG}"
if [ -n "${MOCK_DPKG_STATUS:-}" ]; then
  printf '%s' "${MOCK_DPKG_STATUS}"
  exit 0
fi
exit 1
EOF

  cat <<'EOF' > "${MOCK_BIN}/curl"
#!/usr/bin/env zsh
echo "curl:$*" >> "${MOCK_LOG}"
if [[ "${MOCK_CURL_EXIT:-0}" -ne 0 ]]; then
  exit "${MOCK_CURL_EXIT}"
fi
local out_file=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -o)
      out_file="$2"
      shift 2
      ;;
    *)
      shift
      ;;
  esac
done
if [[ -n "${out_file}" ]]; then
  if [[ "${MOCK_CURL_MODE:-gpg}" == "asc" ]]; then
    cat <<'KEY' > "${out_file}"
-----BEGIN PGP PUBLIC KEY BLOCK-----
mock-ascii-armored-key
-----END PGP PUBLIC KEY BLOCK-----
KEY
  else
    printf '\x99\x01binary-gpg-key' > "${out_file}"
  fi
fi
EOF

  chmod +x "${MOCK_BIN}/sudo" "${MOCK_BIN}/apt" "${MOCK_BIN}/apt-get" "${MOCK_BIN}/dpkg" "${MOCK_BIN}/dpkg-query" "${MOCK_BIN}/curl"
  export MOCK_LOG
  export PATH="${MOCK_BIN}:${PATH}"
}

assert_file_readable_by_all() {
  local label="$1"
  local target_file="$2"
  zmodload zsh/stat 2>/dev/null || true
  local -A st
  zstat -H st "${target_file}"
  local mode=$(( st[mode] & 8#777 ))
  if (( (mode & 8#044) != 8#044 )); then
    echo "FAIL [${label}]: expected go+r permissions on ${target_file}, got mode $(printf '%o' ${mode})"
    failed=1
  fi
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

# Test add_repo with binary gpg keyring (5-arg form, sudo enabled)
(
  unset ZSHEF_DEBIAN_USE_SUDO ZSHEF_DEBIAN_INSTALL_CMD MOCK_CURL_MODE MOCK_CURL_EXIT MOCK_ARCH
  export ZSHEF_DEBIAN_KEYRINGS_DIR="${TEST_TMPDIR}/case1/keyrings"
  export ZSHEF_DEBIAN_SOURCES_LIST_DIR="${TEST_TMPDIR}/case1/sources.list.d"
  : > "${MOCK_LOG}"

  zshef::util::os::debian::add_repo \
    "github-cli" \
    "https://cli.github.com/packages/githubcli-archive-keyring.gpg" \
    "https://cli.github.com/packages" \
    "stable" \
    "main" || failed=1

  local keyring_file="${ZSHEF_DEBIAN_KEYRINGS_DIR}/github-cli.gpg"
  local list_file="${ZSHEF_DEBIAN_SOURCES_LIST_DIR}/github-cli.list"
  assert_eq "add_repo gpg keyring exists" "0" "$(test -f "${keyring_file}"; echo $?)"
  assert_eq "add_repo gpg keyring content" "$(printf '\x99\x01binary-gpg-key')" "$(cat "${keyring_file}")"
  assert_file_readable_by_all "add_repo gpg keyring perms" "${keyring_file}"
  assert_eq "add_repo list content" \
    "deb [arch=amd64 signed-by=${keyring_file}] https://cli.github.com/packages stable main" \
    "$(cat "${list_file}")"

  local log_content
  log_content="$(cat "${MOCK_LOG}")"
  [[ "${log_content}" == *"sudo:mkdir -p -m 755 ${ZSHEF_DEBIAN_KEYRINGS_DIR}"* ]] || {
    echo "FAIL [add_repo sudo mkdir]: ${log_content}"; failed=1
  }
  [[ "${log_content}" == *"sudo:apt update"* && "${log_content}" == *"apt:update"* ]] || {
    echo "FAIL [add_repo apt update]: ${log_content}"; failed=1
  }
  exit ${failed}
) || failed=1

# Test add_repo with 3-arg combined repo spec
(
  unset ZSHEF_DEBIAN_USE_SUDO ZSHEF_DEBIAN_INSTALL_CMD MOCK_CURL_MODE MOCK_CURL_EXIT MOCK_ARCH
  export ZSHEF_DEBIAN_KEYRINGS_DIR="${TEST_TMPDIR}/case2/keyrings"
  export ZSHEF_DEBIAN_SOURCES_LIST_DIR="${TEST_TMPDIR}/case2/sources.list.d"
  : > "${MOCK_LOG}"

  zshef::util::os::debian::add_repo \
    "github-cli" \
    "https://cli.github.com/packages/githubcli-archive-keyring.gpg" \
    "https://cli.github.com/packages stable main" || failed=1

  local keyring_file="${ZSHEF_DEBIAN_KEYRINGS_DIR}/github-cli.gpg"
  local list_file="${ZSHEF_DEBIAN_SOURCES_LIST_DIR}/github-cli.list"
  assert_eq "add_repo 3-arg list content" \
    "deb [arch=amd64 signed-by=${keyring_file}] https://cli.github.com/packages stable main" \
    "$(cat "${list_file}")"
  exit ${failed}
) || failed=1

# Test add_repo with ASCII-armored key (.asc)
(
  unset ZSHEF_DEBIAN_USE_SUDO ZSHEF_DEBIAN_INSTALL_CMD MOCK_CURL_EXIT MOCK_ARCH
  export MOCK_CURL_MODE="asc"
  export ZSHEF_DEBIAN_KEYRINGS_DIR="${TEST_TMPDIR}/case3/keyrings"
  export ZSHEF_DEBIAN_SOURCES_LIST_DIR="${TEST_TMPDIR}/case3/sources.list.d"
  : > "${MOCK_LOG}"

  zshef::util::os::debian::add_repo \
    "example-asc" \
    "https://example.com/key.asc" \
    "https://example.com/apt" "stable" "main" || failed=1

  local keyring_file="${ZSHEF_DEBIAN_KEYRINGS_DIR}/example-asc.asc"
  local list_file="${ZSHEF_DEBIAN_SOURCES_LIST_DIR}/example-asc.list"
  assert_eq "add_repo asc keyring exists" "0" "$(test -f "${keyring_file}"; echo $?)"
  assert_eq "add_repo asc list content" \
    "deb [arch=amd64 signed-by=${keyring_file}] https://example.com/apt stable main" \
    "$(cat "${list_file}")"
  exit ${failed}
) || failed=1

# Test add_repo with ZSHEF_DEBIAN_USE_SUDO="" (no sudo)
(
  export ZSHEF_DEBIAN_USE_SUDO=""
  unset ZSHEF_DEBIAN_INSTALL_CMD MOCK_CURL_MODE MOCK_CURL_EXIT MOCK_ARCH
  export ZSHEF_DEBIAN_KEYRINGS_DIR="${TEST_TMPDIR}/case4/keyrings"
  export ZSHEF_DEBIAN_SOURCES_LIST_DIR="${TEST_TMPDIR}/case4/sources.list.d"
  : > "${MOCK_LOG}"

  zshef::util::os::debian::add_repo \
    "no-sudo-repo" \
    "https://example.com/key.gpg" \
    "https://example.com/apt" "stable" "main" || failed=1

  local keyring_file="${ZSHEF_DEBIAN_KEYRINGS_DIR}/no-sudo-repo.gpg"
  local list_file="${ZSHEF_DEBIAN_SOURCES_LIST_DIR}/no-sudo-repo.list"
  assert_eq "add_repo no-sudo keyring exists" "0" "$(test -f "${keyring_file}"; echo $?)"
  assert_eq "add_repo no-sudo list exists" "0" "$(test -f "${list_file}"; echo $?)"

  local log_content
  log_content="$(cat "${MOCK_LOG}")"
  if [[ "${log_content}" == *"sudo:"* ]]; then
    echo "FAIL [add_repo no-sudo]: unexpected sudo call in ${log_content}"
    failed=1
  fi
  [[ "${log_content}" == *"apt:update"* ]] || {
    echo "FAIL [add_repo no-sudo apt update]: ${log_content}"; failed=1
  }
  exit ${failed}
) || failed=1

# Test add_repo with --arch and --no-update
(
  unset ZSHEF_DEBIAN_USE_SUDO ZSHEF_DEBIAN_INSTALL_CMD MOCK_CURL_MODE MOCK_CURL_EXIT MOCK_ARCH
  export ZSHEF_DEBIAN_KEYRINGS_DIR="${TEST_TMPDIR}/case5/keyrings"
  export ZSHEF_DEBIAN_SOURCES_LIST_DIR="${TEST_TMPDIR}/case5/sources.list.d"
  : > "${MOCK_LOG}"

  zshef::util::os::debian::add_repo \
    --arch arm64 \
    --no-update \
    "arm-repo" \
    "https://example.com/key.gpg" \
    "https://example.com/apt" "bookworm" "main" "contrib" || failed=1

  local keyring_file="${ZSHEF_DEBIAN_KEYRINGS_DIR}/arm-repo.gpg"
  local list_file="${ZSHEF_DEBIAN_SOURCES_LIST_DIR}/arm-repo.list"
  assert_eq "add_repo --arch list content" \
    "deb [arch=arm64 signed-by=${keyring_file}] https://example.com/apt bookworm main contrib" \
    "$(cat "${list_file}")"

  local log_content
  log_content="$(cat "${MOCK_LOG}")"
  if [[ "${log_content}" == *"apt:update"* || "${log_content}" == *"dpkg:"* ]]; then
    echo "FAIL [add_repo --arch --no-update]: unexpected apt update or dpkg call in ${log_content}"
    failed=1
  fi
  exit ${failed}
) || failed=1

# Test add_repo error cases
(
  export ZSHEF_DEBIAN_KEYRINGS_DIR="${TEST_TMPDIR}/case_err/keyrings"
  export ZSHEF_DEBIAN_SOURCES_LIST_DIR="${TEST_TMPDIR}/case_err/sources.list.d"

  zshef::util::os::debian::add_repo "only" "two" >/dev/null 2>&1 && {
    echo "FAIL [add_repo missing args]: expected non-zero"; failed=1
  }
  for bad_name in "../bad" "bad name" "." "a..b"; do
    zshef::util::os::debian::add_repo "${bad_name}" "https://example.com/k.gpg" "https://example.com/apt" "stable" "main" >/dev/null 2>&1 && {
      echo "FAIL [add_repo invalid name ${bad_name}]: expected non-zero"; failed=1
    }
  done
  zshef::util::os::debian::add_repo --unknown "repo" "https://example.com/k.gpg" "https://example.com/apt" "stable" "main" >/dev/null 2>&1 && {
    echo "FAIL [add_repo unknown option]: expected non-zero"; failed=1
  }
  zshef::util::os::debian::add_repo --arch >/dev/null 2>&1 && {
    echo "FAIL [add_repo --arch missing value]: expected non-zero"; failed=1
  }

  export MOCK_CURL_EXIT=1
  zshef::util::os::debian::add_repo "fail-curl" "https://example.com/k.gpg" "https://example.com/apt" "stable" "main" >/dev/null 2>&1 && {
    echo "FAIL [add_repo curl fail]: expected non-zero"; failed=1
  }
  unset MOCK_CURL_EXIT

  if [[ -e "${ZSHEF_DEBIAN_KEYRINGS_DIR}" || -e "${ZSHEF_DEBIAN_SOURCES_LIST_DIR}" ]]; then
    echo "FAIL [add_repo error cleanup]: unexpected files created on error"
    failed=1
  fi
  exit ${failed}
) || failed=1

# Test is_installed with dpkg-query statuses
(
  export MOCK_DPKG_STATUS="install ok installed"
  zshef::util::os::debian::is_installed "git"
  assert_eq "is_installed ok" "0" "$?"

  export MOCK_DPKG_STATUS="deinstall ok config-files"
  zshef::util::os::debian::is_installed "git"
  assert_eq "is_installed deinstall" "1" "$?"

  unset MOCK_DPKG_STATUS
  zshef::util::os::debian::is_installed "unknown-pkg"
  assert_eq "is_installed unknown" "1" "$?"

  zshef::util::os::debian::is_installed ""
  assert_eq "is_installed empty" "1" "$?"
  exit ${failed}
) || failed=1

# Test ZSHEF_DEBIAN_APT_OPTS forwarding
(
  export ZSHEF_DEBIAN_USE_SUDO="false"
  unset ZSHEF_DEBIAN_INSTALL_CMD

  export ZSHEF_DEBIAN_APT_OPTS="-y"
  : > "${MOCK_LOG}"
  zshef::util::os::debian::install "gh"
  zshef::util::os::debian::update "gh"
  assert_eq "apt opts -y" $'apt:install -y gh\napt:upgrade -y gh' "$(cat "${MOCK_LOG}")"

  export ZSHEF_DEBIAN_APT_OPTS="-y --no-install-recommends"
  : > "${MOCK_LOG}"
  zshef::util::os::debian::install "gh" "jq"
  assert_eq "apt opts multi" "apt:install -y --no-install-recommends gh jq" "$(cat "${MOCK_LOG}")"
  exit ${failed}
) || failed=1

exit ${failed}
