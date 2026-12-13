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
MOCK_LOG="${TEST_TMPDIR}/go.log"
mkdir -p "${MOCK_BIN}"

cleanup() {
  [[ -n "${TEST_TMPDIR:-}" && -d "${TEST_TMPDIR}" ]] && rm -rf "${TEST_TMPDIR}"
}
trap cleanup EXIT

cat <<'EOF' > "${MOCK_BIN}/go"
#!/bin/sh
echo "go:$*" >> "${MOCK_LOG}"
EOF

cat <<'EOF' > "${MOCK_BIN}/customgo"
#!/bin/sh
echo "customgo:$*" >> "${MOCK_LOG}"
EOF

chmod +x "${MOCK_BIN}/go" "${MOCK_BIN}/customgo"
export MOCK_LOG
export PATH="${MOCK_BIN}:${PATH}"

# 1. go::install and go::update forward multiple packages with versions
(
  unset ZSHEF_GO_INSTALL_CMD
  : > "${MOCK_LOG}"
  zshef::util::lang::go::install "example.com/cmd/a@latest" "example.com/cmd/b@v1.2.3"
  assert_eq "go install multi status" "0" "$?"
  zshef::util::lang::go::update "example.com/cmd/a@latest" "example.com/cmd/b@v1.2.3"
  assert_eq "go update multi status" "0" "$?"
  expected=$'go:install example.com/cmd/a@latest example.com/cmd/b@v1.2.3\ngo:install example.com/cmd/a@latest example.com/cmd/b@v1.2.3'
  assert_eq "go install/update log" "${expected}" "$(cat "${MOCK_LOG}")"

  zshef::util::lang::go::install
  assert_eq "go install empty args" "1" "$?"
  exit ${failed}
) || failed=1

# 2. custom ZSHEF_GO_INSTALL_CMD is honored
(
  export ZSHEF_GO_INSTALL_CMD="customgo get -u"
  : > "${MOCK_LOG}"
  zshef::util::lang::go::install "example.com/cmd/tool@latest"
  assert_eq "customgo status" "0" "$?"
  assert_eq "customgo log" "customgo:get -u example.com/cmd/tool@latest" "$(cat "${MOCK_LOG}")"
  exit ${failed}
) || failed=1

# 3. missing go returns non-zero and logs error to stderr
(
  function zshef::util::mng::is_installed() { return 1; }
  local tmp_err err_out
  tmp_err="$(mktemp)"
  : > "${MOCK_LOG}"
  zshef::util::lang::go::install "example.com/cmd/a@latest" 2>"${tmp_err}"
  assert_eq "missing go status" "1" "$?"
  err_out="$(cat "${tmp_err}")"
  rm -f "${tmp_err}"
  [[ "${err_out}" == *"required golang"* ]] || {
    echo "FAIL [missing go stderr]: got '${err_out}'"
    failed=1
  }
  assert_eq "missing go not invoked" "" "$(cat "${MOCK_LOG}")"
  exit ${failed}
) || failed=1

exit ${failed}
