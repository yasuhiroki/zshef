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

# 10. failing cookbook function stops hooks and subsequent cookbooks, returning non-zero
(
  local err_dir="${TEST_TMPDIR}/err_work"
  mkdir -p "${err_dir}/cookbooks"
  cat <<'EOF' > "${err_dir}/cookbooks/01_fail.zshef"
function zshef::install() {
  echo "01:install" >> "${EXEC_LOG}"
  return 1
}
function zshef::install::after() {
  echo "01:after" >> "${EXEC_LOG}"
}
EOF
  cat <<'EOF' > "${err_dir}/cookbooks/02_next.zshef"
function zshef::install() {
  echo "02:install" >> "${EXEC_LOG}"
}
EOF

  : > "${EXEC_LOG}"
  zshef::core::interface::install "${err_dir}" >/dev/null 2>&1
  assert_eq "failing install status" "1" "$?"
  assert_eq "failing install stops execution" "01:install" "$(cat "${EXEC_LOG}")"
  exit ${failed}
) || failed=1

# 11. failing source in cookbook returns non-zero
(
  local src_err_dir="${TEST_TMPDIR}/src_err_work"
  mkdir -p "${src_err_dir}/cookbooks"
  cat <<'EOF' > "${src_err_dir}/cookbooks/bad_source.zshef"
return 1
EOF

  zshef::core::interface::install "${src_err_dir}" >/dev/null 2>&1
  assert_eq "failing source status" "1" "$?"
  exit ${failed}
) || failed=1

# 12. command "run" stops after install failure and skips update/config
(
  local run_err_dir="${TEST_TMPDIR}/run_err_work"
  mkdir -p "${run_err_dir}/cookbooks"
  cat <<'EOF' > "${run_err_dir}/cookbooks/sample.zshef"
function zshef::install() {
  echo "run:install" >> "${EXEC_LOG}"
  return 1
}
function zshef::update() {
  echo "run:update" >> "${EXEC_LOG}"
}
function zshef::config() {
  echo "run:config" >> "${EXEC_LOG}"
}
EOF

  : > "${EXEC_LOG}"
  (
    cd "${run_err_dir}" || exit 1
    zshef::core::interface::command "run" >/dev/null 2>&1
  )
  assert_eq "run failure status" "1" "$?"
  assert_eq "run stops after install failure" "run:install" "$(cat "${EXEC_LOG}")"
  exit ${failed}
) || failed=1

# 13. work_dir containing spaces and bin/zshef CLI invocation
(
  local space_dir="${TEST_TMPDIR}/work dir"
  mkdir -p "${space_dir}/cookbooks"
  cat <<'EOF' > "${space_dir}/cookbooks/ok.zshef"
function zshef::install() {
  echo "ok" >> "${EXEC_LOG}"
}
EOF
  cat <<'EOF' > "${space_dir}/cookbooks/fail.zshef"
function zshef::install() {
  return 1
}
EOF

  : > "${EXEC_LOG}"
  (
    cd "${space_dir}" || exit 1
    "${ZSHEF_ROOT_DIR}/bin/zshef" install "ok" >/dev/null
    assert_eq "bin/zshef install ok status" "0" "$?"
    "${ZSHEF_ROOT_DIR}/bin/zshef" install "fail" >/dev/null 2>&1
    assert_eq "bin/zshef install fail status" "1" "$?"
    exit ${failed}
  ) || failed=1
  assert_eq "space dir execution" "ok" "$(cat "${EXEC_LOG}")"
  exit ${failed}
) || failed=1

# 14. exact target matching avoids prefix/substring false positives (mygit, git-lfs)
(
  local match_dir="${TEST_TMPDIR}/match_work"
  for cb in "git" "git/gh" "mygit" "git-lfs"; do
    mkdir -p "${match_dir}/cookbooks/${cb:h}"
    cat <<EOF > "${match_dir}/cookbooks/${cb}.zshef"
function zshef::install() {
  echo "${cb}" >> "\${EXEC_LOG}"
}
EOF
  done

  : > "${EXEC_LOG}"
  zshef::core::interface::install "${match_dir}" "git" >/dev/null
  assert_eq "exact match git status" "0" "$?"
  assert_eq "exact match git order" $'git\ngit/gh' "$(cat "${EXEC_LOG}")"
  exit ${failed}
) || failed=1

# 15. normalized target formats (.zshef, cookbooks/, ./cookbooks/, trailing /)
(
  for target in \
    "git.zshef" \
    "cookbooks/git.zshef" \
    "./cookbooks/git.zshef" \
    "git/"
  do
    : > "${EXEC_LOG}"
    zshef::core::interface::install "${WORK_DIR}" "${target}" >/dev/null
    assert_eq "normalized ${target} status" "0" "$?"
    assert_eq "normalized ${target} order" $'git\ngit/gh' "$(cat "${EXEC_LOG}")"
  done

  : > "${EXEC_LOG}"
  zshef::core::interface::install "${WORK_DIR}" "./cookbooks/asdf/nodejs.zshef" >/dev/null
  assert_eq "normalized ./cookbooks/asdf/nodejs.zshef status" "0" "$?"
  assert_eq "normalized ./cookbooks/asdf/nodejs.zshef order" \
    $'asdf/nodejs\nasdf/nodejs/eslint\nasdf/nodejs/textlint\nasdf/nodejs/textlint/preset' \
    "$(cat "${EXEC_LOG}")"
  exit ${failed}
) || failed=1

# 16. deduplication and argument order preservation
(
  : > "${EXEC_LOG}"
  zshef::core::interface::install "${WORK_DIR}" "asdf" "asdf/nodejs" >/dev/null
  assert_eq "dedup parent+child status" "0" "$?"
  assert_eq "dedup parent+child order" \
    $'asdf\nasdf/empty\nasdf/nodejs\nasdf/nodejs/eslint\nasdf/nodejs/textlint\nasdf/nodejs/textlint/preset\nasdf/python\nasdf/python/ruff' \
    "$(cat "${EXEC_LOG}")"

  : > "${EXEC_LOG}"
  zshef::core::interface::install "${WORK_DIR}" "asdf/nodejs" "asdf" >/dev/null
  assert_eq "dedup child+parent status" "0" "$?"
  assert_eq "dedup child+parent order" \
    $'asdf/nodejs\nasdf/nodejs/eslint\nasdf/nodejs/textlint\nasdf/nodejs/textlint/preset\nasdf\nasdf/empty\nasdf/python\nasdf/python/ruff' \
    "$(cat "${EXEC_LOG}")"

  : > "${EXEC_LOG}"
  zshef::core::interface::install "${WORK_DIR}" "git" "git" >/dev/null
  assert_eq "dedup duplicate arg status" "0" "$?"
  assert_eq "dedup duplicate arg order" $'git\ngit/gh' "$(cat "${EXEC_LOG}")"

  : > "${EXEC_LOG}"
  zshef::core::interface::install "${WORK_DIR}" "git" "asdf/python" >/dev/null
  assert_eq "preserve arg order status" "0" "$?"
  assert_eq "preserve arg order" $'git\ngit/gh\nasdf/python\nasdf/python/ruff' "$(cat "${EXEC_LOG}")"
  exit ${failed}
) || failed=1

# 17. nonexistent target fails with error on stderr
(
  local tmp_err err_out
  tmp_err="$(mktemp)"
  : > "${EXEC_LOG}"
  zshef::core::interface::install "${WORK_DIR}" "does-not-exist" >/dev/null 2>"${tmp_err}"
  assert_eq "nonexistent target status" "1" "$?"
  err_out="$(cat "${tmp_err}")"
  rm -f "${tmp_err}"
  [[ "${err_out}" == *"Cookbook not found: does-not-exist"* ]] || {
    echo "FAIL [nonexistent target stderr]: got '${err_out}'"
    failed=1
  }
  assert_eq "nonexistent target exec log empty" "" "$(cat "${EXEC_LOG}")"
  exit ${failed}
) || failed=1

exit ${failed}
