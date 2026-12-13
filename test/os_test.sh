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

TEST_TMPDIR="$(mktemp -d)"
MOCK_BIN="${TEST_TMPDIR}/bin"
mkdir -p "${MOCK_BIN}"

cleanup() {
  [[ -n "${TEST_TMPDIR:-}" && -d "${TEST_TMPDIR}" ]] && rm -rf "${TEST_TMPDIR}"
}
trap cleanup EXIT

cat <<'EOF' > "${MOCK_BIN}/uname"
#!/bin/sh
echo "${MOCK_UNAME:-Darwin}"
EOF
chmod +x "${MOCK_BIN}/uname"

export PATH="${MOCK_BIN}:${PATH}"

# 1. Darwin detection
(
  export MOCK_UNAME="Darwin"
  zshef::util::os::is_macos; assert_eq "darwin is_macos" "0" "$?"
  zshef::util::os::is_osx; assert_eq "darwin is_osx" "0" "$?"
  zshef::util::os::is_linux; assert_eq "darwin is_linux" "1" "$?"
  zshef::util::os::is_debian; assert_eq "darwin is_debian" "1" "$?"
  exit ${failed}
) || failed=1

# 2. Linux with /etc/debian_version
(
  export MOCK_UNAME="Linux"
  export ZSHEF_DEBIAN_VERSION_FILE="${TEST_TMPDIR}/debian_version"
  export ZSHEF_OS_RELEASE_FILE="${TEST_TMPDIR}/missing_os_release"
  echo "12.0" > "${ZSHEF_DEBIAN_VERSION_FILE}"

  zshef::util::os::is_macos; assert_eq "debian_version is_macos" "1" "$?"
  zshef::util::os::is_osx; assert_eq "debian_version is_osx" "1" "$?"
  zshef::util::os::is_linux; assert_eq "debian_version is_linux" "0" "$?"
  zshef::util::os::is_debian; assert_eq "debian_version is_debian" "0" "$?"
  exit ${failed}
) || failed=1

# 3. Linux with os-release (ubuntu, ID_LIKE=debian, quoted debian) and non-debian (arch)
(
  export MOCK_UNAME="Linux"
  export ZSHEF_DEBIAN_VERSION_FILE="${TEST_TMPDIR}/missing_debian_version"
  export ZSHEF_OS_RELEASE_FILE="${TEST_TMPDIR}/os-release"

  cat <<'EOF' > "${ZSHEF_OS_RELEASE_FILE}"
NAME="Ubuntu"
ID=ubuntu
ID_LIKE=debian
EOF
  zshef::util::os::is_debian; assert_eq "os-release ubuntu" "0" "$?"

  cat <<'EOF' > "${ZSHEF_OS_RELEASE_FILE}"
ID="debian"
EOF
  zshef::util::os::is_debian; assert_eq "os-release quoted debian" "0" "$?"

  cat <<'EOF' > "${ZSHEF_OS_RELEASE_FILE}"
ID=linuxmint
ID_LIKE="ubuntu debian"
EOF
  zshef::util::os::is_debian; assert_eq "os-release ID_LIKE debian" "0" "$?"

  cat <<'EOF' > "${ZSHEF_OS_RELEASE_FILE}"
NAME="Arch Linux"
ID=arch
EOF
  zshef::util::os::is_debian; assert_eq "os-release arch" "1" "$?"
  exit ${failed}
) || failed=1

# 4. Unsupported OS returns non-zero and logs error to stderr
(
  export MOCK_UNAME="FreeBSD"
  zshef::util::os::is_macos; assert_eq "freebsd is_macos" "1" "$?"
  zshef::util::os::is_osx; assert_eq "freebsd is_osx" "1" "$?"
  zshef::util::os::is_linux; assert_eq "freebsd is_linux" "1" "$?"
  zshef::util::os::is_debian; assert_eq "freebsd is_debian" "1" "$?"

  local tmp_err err_out
  tmp_err="$(mktemp)"
  zshef::util::os::install "git" 2>"${tmp_err}"
  assert_eq "freebsd install status" "1" "$?"
  err_out="$(cat "${tmp_err}")"
  [[ "${err_out}" == *"Not supported"* ]] || {
    echo "FAIL [freebsd install stderr]: got '${err_out}'"
    failed=1
  }

  : > "${tmp_err}"
  zshef::util::os::update "git" 2>"${tmp_err}"
  assert_eq "freebsd update status" "1" "$?"
  err_out="$(cat "${tmp_err}")"
  rm -f "${tmp_err}"
  [[ "${err_out}" == *"Not supported"* ]] || {
    echo "FAIL [freebsd update stderr]: got '${err_out}'"
    failed=1
  }
  exit ${failed}
) || failed=1

# 5. install and update forward all package args to OS-specific helpers
(
  local dispatch_log="${TEST_TMPDIR}/dispatch.log"
  function zshef::util::os::macos::install() { echo "macos_install:$*" >> "${dispatch_log}"; }
  function zshef::util::os::macos::update() { echo "macos_update:$*" >> "${dispatch_log}"; }
  function zshef::util::os::debian::install() { echo "deb_install:$*" >> "${dispatch_log}"; }
  function zshef::util::os::debian::update() { echo "deb_update:$*" >> "${dispatch_log}"; }

  export MOCK_UNAME="Darwin"
  zshef::util::os::install "git" "jq"
  zshef::util::os::update "git" "jq"

  export MOCK_UNAME="Linux"
  export ZSHEF_DEBIAN_VERSION_FILE="${TEST_TMPDIR}/debian_version_dispatch"
  echo "12.0" > "${ZSHEF_DEBIAN_VERSION_FILE}"
  zshef::util::os::install "git" "jq"
  zshef::util::os::update "git" "jq"

  expected=$'macos_install:git jq\nmacos_update:git jq\ndeb_install:git jq\ndeb_update:git jq'
  assert_eq "dispatch multi-args" "${expected}" "$(cat "${dispatch_log}")"
  exit ${failed}
) || failed=1

exit ${failed}
