#!/usr/bin/env zsh

REPO_ROOT="${${(%):-%N}:A:h}/.."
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
MOCK_LOG="${TEST_TMPDIR}/git.log"
mkdir -p "${MOCK_BIN}"

cleanup() {
  [[ -n "${TEST_TMPDIR:-}" && -d "${TEST_TMPDIR}" ]] && rm -rf "${TEST_TMPDIR}"
}
trap cleanup EXIT

cat <<'EOF' > "${MOCK_BIN}/git"
#!/bin/sh
echo "git:$*" >> "${MOCK_LOG}"
if [ "$1" = "clone" ]; then
  dest="$3"
  mkdir -p "${dest}/.git"
fi
EOF
chmod +x "${MOCK_BIN}/git"
export MOCK_LOG

# 1. init.sh adds ZSHEF_ROOT_DIR/bin once without regex false positives or duplication
(
  local fake_prefix="${REPO_ROOT:A}/bin/extra"
  path=("${fake_prefix}" $path)
  source "${REPO_ROOT}/init.sh"
  source "${REPO_ROOT}/init.sh"

  local bin_dir="${ZSHEF_ROOT_DIR}/bin"
  local count=0
  local p
  for p in "${path[@]}"; do
    [[ "${p}" == "${bin_dir}" ]] && (( count++ ))
  done
  assert_eq "init PATH deduplicated" "1" "${count}"
  assert_eq "init PATH first element" "${bin_dir}" "${path[1]}"
  exit ${failed}
) || failed=1

# 2. install.sh passes POSIX sh syntax check
sh -n "${REPO_ROOT}/install.sh"
assert_eq "install.sh sh -n" "0" "$?"

# 3. install.sh fresh install clones and prints zshrc instruction
(
  export PATH="${MOCK_BIN}:${PATH}"
  export ZSHEF_HOME="${TEST_TMPDIR}/fresh_zshef"
  export ZSHEF_REPO_URL="https://example.com/zshef.git"
  : > "${MOCK_LOG}"

  local out
  out="$(sh "${REPO_ROOT}/install.sh")"
  assert_eq "fresh install status" "0" "$?"
  assert_eq "fresh install git log" "git:clone https://example.com/zshef.git ${ZSHEF_HOME}" "$(cat "${MOCK_LOG}")"
  [[ "${out}" == *"source \"${ZSHEF_HOME}/init.sh\""* ]] || {
    echo "FAIL [fresh install message]: got '${out}'"
    failed=1
  }

  # 4. idempotent re-run pulls with --ff-only
  : > "${MOCK_LOG}"
  sh "${REPO_ROOT}/install.sh" >/dev/null
  assert_eq "rerun install status" "0" "$?"
  assert_eq "rerun install git log" "git:-C ${ZSHEF_HOME} pull --ff-only" "$(cat "${MOCK_LOG}")"
  exit ${failed}
) || failed=1

# 5. existing non-empty non-git directory fails with stderr message
(
  export PATH="${MOCK_BIN}:${PATH}"
  export ZSHEF_HOME="${TEST_TMPDIR}/nonempty_dir"
  mkdir -p "${ZSHEF_HOME}"
  echo "existing" > "${ZSHEF_HOME}/file.txt"
  : > "${MOCK_LOG}"

  local tmp_err err_out
  tmp_err="$(mktemp)"
  sh "${REPO_ROOT}/install.sh" >/dev/null 2>"${tmp_err}"
  assert_eq "nonempty dir status" "1" "$?"
  err_out="$(cat "${tmp_err}")"
  rm -f "${tmp_err}"
  [[ "${err_out}" == *"not a zshef git repository"* ]] || {
    echo "FAIL [nonempty dir stderr]: got '${err_out}'"
    failed=1
  }
  assert_eq "nonempty dir no git invoked" "" "$(cat "${MOCK_LOG}")"
  exit ${failed}
) || failed=1

exit ${failed}
