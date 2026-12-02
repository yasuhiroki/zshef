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

TEST_TMPDIR="$(mktemp -d)"
cleanup() {
  [[ -n "${TEST_TMPDIR:-}" && -d "${TEST_TMPDIR}" ]] && rm -rf "${TEST_TMPDIR}"
}
trap cleanup EXIT

WORK_DIR="${TEST_TMPDIR}/work"
EXEC_LOG="${TEST_TMPDIR}/exec.log"
export EXEC_LOG

create_cookbook() {
  local rel="$1"
  local file="${WORK_DIR}/cookbooks/${rel}.zshef"
  mkdir -p "${file:h}"
  cat <<EOF > "${file}"
function zshef::install() {
  echo "${rel}" >> "\${EXEC_LOG}"
}

function zshef::update() {
  echo "update:${rel}" >> "\${EXEC_LOG}"
}
EOF
}

for cb in \
  "asdf" \
  "asdf/empty" \
  "asdf/nodejs" \
  "asdf/nodejs/eslint" \
  "asdf/nodejs/textlint" \
  "asdf/nodejs/textlint/preset" \
  "asdf/python" \
  "asdf/python/ruff" \
  "asdf/orphan/ignored" \
  "git" \
  "git/gh"
do
  create_cookbook "${cb}"
done

mkdir -p "${WORK_DIR}/cookbooks/asdf/empty"
mkdir -p "${WORK_DIR}/cookbooks/asdf/docs"
echo "docs" > "${WORK_DIR}/cookbooks/asdf/docs/README.md"

# 1. selector::subdir "asdf" returns depth-first pre-order paths
(
  cd "${WORK_DIR}" || exit 1
  expected=$'./cookbooks/asdf/empty.zshef\n./cookbooks/asdf/nodejs.zshef\n./cookbooks/asdf/nodejs/eslint.zshef\n./cookbooks/asdf/nodejs/textlint.zshef\n./cookbooks/asdf/nodejs/textlint/preset.zshef\n./cookbooks/asdf/python.zshef\n./cookbooks/asdf/python/ruff.zshef'
  actual="$(__zshef::core::interface::selector::subdir "asdf")"
  assert_eq "subdir asdf" "${expected}" "${actual}"
  exit ${failed}
) || failed=1

# 2. selector::subdir "asdf/nodejs" returns nested subtree
(
  cd "${WORK_DIR}" || exit 1
  expected=$'./cookbooks/asdf/nodejs/eslint.zshef\n./cookbooks/asdf/nodejs/textlint.zshef\n./cookbooks/asdf/nodejs/textlint/preset.zshef'
  actual="$(__zshef::core::interface::selector::subdir "asdf/nodejs")"
  assert_eq "subdir asdf/nodejs" "${expected}" "${actual}"
  exit ${failed}
) || failed=1

# 3. selector::subdir "asdf/" strips trailing slash
(
  cd "${WORK_DIR}" || exit 1
  expected="$(__zshef::core::interface::selector::subdir "asdf")"
  actual="$(__zshef::core::interface::selector::subdir "asdf/")"
  assert_eq "subdir trailing slash" "${expected}" "${actual}"
  exit ${failed}
) || failed=1

# 4. selector::subdir edge cases return empty with status 0
(
  cd "${WORK_DIR}" || exit 1
  for input in "" "/" "nonexistent" "asdf/empty"; do
    actual="$(__zshef::core::interface::selector::subdir "${input}")"
    assert_eq "subdir edge status (${input})" "0" "$?"
    assert_eq "subdir edge output (${input})" "" "${actual}"
  done
  exit ${failed}
) || failed=1

# 5. install with no args runs all cookbooks in depth-first pre-order
(
  : > "${EXEC_LOG}"
  zshef::core::interface::install "${WORK_DIR}" >/dev/null
  assert_eq "install all status" "0" "$?"
  expected=$'asdf\nasdf/empty\nasdf/nodejs\nasdf/nodejs/eslint\nasdf/nodejs/textlint\nasdf/nodejs/textlint/preset\nasdf/python\nasdf/python/ruff\ngit\ngit/gh'
  assert_eq "install all order" "${expected}" "$(cat "${EXEC_LOG}")"
  exit ${failed}
) || failed=1

# 6. install "asdf" runs only asdf subtree
(
  : > "${EXEC_LOG}"
  zshef::core::interface::install "${WORK_DIR}" "asdf" >/dev/null
  assert_eq "install asdf status" "0" "$?"
  expected=$'asdf\nasdf/empty\nasdf/nodejs\nasdf/nodejs/eslint\nasdf/nodejs/textlint\nasdf/nodejs/textlint/preset\nasdf/python\nasdf/python/ruff'
  assert_eq "install asdf order" "${expected}" "$(cat "${EXEC_LOG}")"
  exit ${failed}
) || failed=1

# 7. install "asdf/nodejs" runs nested target and its descendants
(
  : > "${EXEC_LOG}"
  zshef::core::interface::install "${WORK_DIR}" "asdf/nodejs" >/dev/null
  assert_eq "install asdf/nodejs status" "0" "$?"
  expected=$'asdf/nodejs\nasdf/nodejs/eslint\nasdf/nodejs/textlint\nasdf/nodejs/textlint/preset'
  assert_eq "install asdf/nodejs order" "${expected}" "$(cat "${EXEC_LOG}")"
  exit ${failed}
) || failed=1

# 8. install "textlint" runs matched nested cookbook and its descendant
(
  : > "${EXEC_LOG}"
  zshef::core::interface::install "${WORK_DIR}" "textlint" >/dev/null
  assert_eq "install textlint status" "0" "$?"
  expected=$'asdf/nodejs/textlint\nasdf/nodejs/textlint/preset'
  assert_eq "install textlint order" "${expected}" "$(cat "${EXEC_LOG}")"
  exit ${failed}
) || failed=1

# 9. update "asdf/nodejs" runs non-install commands recursively
(
  : > "${EXEC_LOG}"
  zshef::core::interface::update "${WORK_DIR}" "asdf/nodejs" >/dev/null
  assert_eq "update asdf/nodejs status" "0" "$?"
  expected=$'update:asdf/nodejs\nupdate:asdf/nodejs/eslint\nupdate:asdf/nodejs/textlint\nupdate:asdf/nodejs/textlint/preset'
  assert_eq "update asdf/nodejs order" "${expected}" "$(cat "${EXEC_LOG}")"
  exit ${failed}
) || failed=1

exit ${failed}
