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

# 10. default mode continues to subsequent cookbooks on error and prints failure summary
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

  local tmp_err err_out
  tmp_err="$(mktemp)"
  : > "${EXEC_LOG}"
  unset ZSHEF_FAIL_FAST
  zshef::core::interface::install "${err_dir}" >/dev/null 2>"${tmp_err}"
  assert_eq "default continue install status" "1" "$?"
  assert_eq "default continue skips failed hook after and runs next" $'01:install\n02:install' "$(cat "${EXEC_LOG}")"
  err_out="$(cat "${tmp_err}")"
  rm -f "${tmp_err}"
  [[ "${err_out}" == *"Failed cookbooks (1):"* && "${err_out}" == *"[install] ./cookbooks/01_fail.zshef"* ]] || {
    echo "FAIL [default continue summary]: got '${err_out}'"
    failed=1
  }
  exit ${failed}
) || failed=1

# 11. failing source returns non-zero, continues to next cookbook, and reports summary
(
  local src_err_dir="${TEST_TMPDIR}/src_err_work"
  mkdir -p "${src_err_dir}/cookbooks"
  cat <<'EOF' > "${src_err_dir}/cookbooks/01_bad_source.zshef"
return 1
EOF
  cat <<'EOF' > "${src_err_dir}/cookbooks/02_good.zshef"
function zshef::install() {
  echo "02:good" >> "${EXEC_LOG}"
}
EOF

  local tmp_err err_out
  tmp_err="$(mktemp)"
  : > "${EXEC_LOG}"
  unset ZSHEF_FAIL_FAST
  zshef::core::interface::install "${src_err_dir}" >/dev/null 2>"${tmp_err}"
  assert_eq "failing source status" "1" "$?"
  assert_eq "failing source continues" "02:good" "$(cat "${EXEC_LOG}")"
  err_out="$(cat "${tmp_err}")"
  rm -f "${tmp_err}"
  [[ "${err_out}" == *"[install] ./cookbooks/01_bad_source.zshef"* ]] || {
    echo "FAIL [failing source summary]: got '${err_out}'"
    failed=1
  }
  exit ${failed}
) || failed=1

# 12. command "run" continues across install/update/config by default and prints consolidated summary
(
  local run_err_dir="${TEST_TMPDIR}/run_err_work"
  mkdir -p "${run_err_dir}/cookbooks"
  cat <<'EOF' > "${run_err_dir}/cookbooks/a.zshef"
function zshef::install() {
  echo "a:install" >> "${EXEC_LOG}"
  return 1
}
function zshef::update() {
  echo "a:update" >> "${EXEC_LOG}"
}
function zshef::config() {
  echo "a:config" >> "${EXEC_LOG}"
  return 1
}
EOF
  cat <<'EOF' > "${run_err_dir}/cookbooks/b.zshef"
function zshef::install() {
  echo "b:install" >> "${EXEC_LOG}"
}
function zshef::update() {
  echo "b:update" >> "${EXEC_LOG}"
  return 1
}
function zshef::config() {
  echo "b:config" >> "${EXEC_LOG}"
}
EOF

  local tmp_err err_out
  tmp_err="$(mktemp)"
  : > "${EXEC_LOG}"
  unset ZSHEF_FAIL_FAST
  (
    cd "${run_err_dir}" || exit 1
    zshef::core::interface::command "run" >/dev/null 2>"${tmp_err}"
  )
  assert_eq "run default continue status" "1" "$?"
  expected=$'a:install\nb:install\na:update\nb:update\na:config\nb:config'
  assert_eq "run default continue runs all phases" "${expected}" "$(cat "${EXEC_LOG}")"
  err_out="$(cat "${tmp_err}")"
  rm -f "${tmp_err}"
  [[ "${err_out}" == *"Failed cookbooks (3):"* \
    && "${err_out}" == *"[install] ./cookbooks/a.zshef"* \
    && "${err_out}" == *"[update] ./cookbooks/b.zshef"* \
    && "${err_out}" == *"[config] ./cookbooks/a.zshef"* ]] || {
    echo "FAIL [run consolidated summary]: got '${err_out}'"
    failed=1
  }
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

# 14. fail-fast via ZSHEF_FAIL_FAST=1 and CLI flags (--fail-fast, --stop-on-error, --continue-on-error)
(
  local ff_dir="${TEST_TMPDIR}/ff_work"
  mkdir -p "${ff_dir}/cookbooks"
  cat <<'EOF' > "${ff_dir}/cookbooks/01_fail.zshef"
function zshef::install() {
  echo "01:install" >> "${EXEC_LOG}"
  return 1
}
function zshef::update() {
  echo "01:update" >> "${EXEC_LOG}"
}
function zshef::config() {
  echo "01:config" >> "${EXEC_LOG}"
}
EOF
  cat <<'EOF' > "${ff_dir}/cookbooks/02_next.zshef"
function zshef::install() {
  echo "02:install" >> "${EXEC_LOG}"
}
function zshef::update() {
  echo "02:update" >> "${EXEC_LOG}"
}
function zshef::config() {
  echo "02:config" >> "${EXEC_LOG}"
}
EOF

  # 14a. ZSHEF_FAIL_FAST=1 stops install immediately
  : > "${EXEC_LOG}"
  (
    export ZSHEF_FAIL_FAST=1
    zshef::core::interface::install "${ff_dir}" >/dev/null 2>&1
  )
  assert_eq "ZSHEF_FAIL_FAST=1 status" "1" "$?"
  assert_eq "ZSHEF_FAIL_FAST=1 stops" "01:install" "$(cat "${EXEC_LOG}")"

  # 14b. command "run" --fail-fast stops after install failure
  : > "${EXEC_LOG}"
  (
    cd "${ff_dir}" || exit 1
    zshef::core::interface::command "run" --fail-fast >/dev/null 2>&1
  )
  assert_eq "command run --fail-fast status" "1" "$?"
  assert_eq "command run --fail-fast stops" "01:install" "$(cat "${EXEC_LOG}")"

  # 14c. bin/zshef --fail-fast run and --stop-on-error install
  : > "${EXEC_LOG}"
  (
    cd "${ff_dir}" || exit 1
    "${ZSHEF_ROOT_DIR}/bin/zshef" --fail-fast run >/dev/null 2>&1
  )
  assert_eq "bin/zshef --fail-fast run status" "1" "$?"
  assert_eq "bin/zshef --fail-fast run stops" "01:install" "$(cat "${EXEC_LOG}")"

  : > "${EXEC_LOG}"
  (
    cd "${ff_dir}" || exit 1
    "${ZSHEF_ROOT_DIR}/bin/zshef" --stop-on-error install >/dev/null 2>&1
  )
  assert_eq "bin/zshef --stop-on-error status" "1" "$?"
  assert_eq "bin/zshef --stop-on-error stops" "01:install" "$(cat "${EXEC_LOG}")"

  # 14d. --continue-on-error overrides ZSHEF_FAIL_FAST=1
  local tmp_err err_out
  tmp_err="$(mktemp)"
  : > "${EXEC_LOG}"
  (
    cd "${ff_dir}" || exit 1
    ZSHEF_FAIL_FAST=1 "${ZSHEF_ROOT_DIR}/bin/zshef" --continue-on-error run >/dev/null 2>"${tmp_err}"
  )
  assert_eq "bin/zshef --continue-on-error status" "1" "$?"
  assert_eq "bin/zshef --continue-on-error runs all" $'01:install\n02:install\n01:update\n02:update\n01:config\n02:config' "$(cat "${EXEC_LOG}")"
  err_out="$(cat "${tmp_err}")"
  rm -f "${tmp_err}"
  [[ "${err_out}" == *"Failed cookbooks (1):"* && "${err_out}" == *"[install] ./cookbooks/01_fail.zshef"* ]] || {
    echo "FAIL [bin/zshef --continue-on-error summary]: got '${err_out}'"
    failed=1
  }

  # 14e. unknown options fail cleanly
  "${ZSHEF_ROOT_DIR}/bin/zshef" --unknown-opt run >/dev/null 2>&1
  assert_eq "bin/zshef unknown option status" "1" "$?"
  (
    cd "${ff_dir}" || exit 1
    zshef::core::interface::command "run" --unknown-opt >/dev/null 2>&1
  )
  assert_eq "command unknown option status" "1" "$?"
  exit ${failed}
) || failed=1

# 15. fatal target error in command "run" stops immediately without repeating across phases
(
  local tmp_err err_out count
  tmp_err="$(mktemp)"
  (
    cd "${WORK_DIR}" || exit 1
    zshef::core::interface::command "run" "does-not-exist" >/dev/null 2>"${tmp_err}"
  )
  assert_eq "run nonexistent target status" "1" "$?"
  err_out="$(cat "${tmp_err}")"
  rm -f "${tmp_err}"
  count="$(print -r -- "${err_out}" | grep -c "Cookbook not found: does-not-exist")"
  assert_eq "run nonexistent target logged once" "1" "${count}"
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

# 18. lifecycle hook execution order: before -> os::before -> main -> os -> after -> os::after
(
  local hooks_dir="${TEST_TMPDIR}/hooks_work"
  mkdir -p "${hooks_dir}/cookbooks"
  cat <<'EOF' > "${hooks_dir}/cookbooks/sample.zshef"
function zshef::install::before() { echo "before" >> "${EXEC_LOG}"; }
function zshef::install::macos::before() { echo "macos::before" >> "${EXEC_LOG}"; }
function zshef::install::macos() { echo "macos" >> "${EXEC_LOG}"; }
function zshef::install::macos::after() { echo "macos::after" >> "${EXEC_LOG}"; }
function zshef::install::debian::before() { echo "debian::before" >> "${EXEC_LOG}"; }
function zshef::install::debian() { echo "debian" >> "${EXEC_LOG}"; }
function zshef::install::debian::after() { echo "debian::after" >> "${EXEC_LOG}"; }
function zshef::install() { echo "main" >> "${EXEC_LOG}"; }
function zshef::install::after() { echo "after" >> "${EXEC_LOG}"; }
EOF

  # 18a. macos order
  (
    function zshef::util::os::is_macos() { return 0; }
    function zshef::util::os::is_debian() { return 1; }
    : > "${EXEC_LOG}"
    zshef::core::interface::install "${hooks_dir}" >/dev/null
    assert_eq "hook order macos status" "0" "$?"
    assert_eq "hook order macos" $'before\nmacos::before\nmain\nmacos\nafter\nmacos::after' "$(cat "${EXEC_LOG}")"
    exit ${failed}
  ) || failed=1

  # 18b. backward-compatible osx hooks still run on macOS
  (
    local legacy_hooks_dir="${TEST_TMPDIR}/legacy_hooks_work"
    mkdir -p "${legacy_hooks_dir}/cookbooks"
    cat <<'EOF' > "${legacy_hooks_dir}/cookbooks/sample.zshef"
function zshef::install::before() { echo "before" >> "${EXEC_LOG}"; }
function zshef::install::osx::before() { echo "osx::before" >> "${EXEC_LOG}"; }
function zshef::install::osx() { echo "osx" >> "${EXEC_LOG}"; }
function zshef::install::osx::after() { echo "osx::after" >> "${EXEC_LOG}"; }
function zshef::install() { echo "main" >> "${EXEC_LOG}"; }
function zshef::install::after() { echo "after" >> "${EXEC_LOG}"; }
EOF
    function zshef::util::os::is_macos() { return 0; }
    function zshef::util::os::is_debian() { return 1; }
    : > "${EXEC_LOG}"
    zshef::core::interface::install "${legacy_hooks_dir}" >/dev/null
    assert_eq "hook order legacy osx status" "0" "$?"
    assert_eq "hook order legacy osx" $'before\nosx::before\nmain\nosx\nafter\nosx::after' "$(cat "${EXEC_LOG}")"
    exit ${failed}
  ) || failed=1

  # 18c. debian order
  (
    function zshef::util::os::is_macos() { return 1; }
    function zshef::util::os::is_debian() { return 0; }
    : > "${EXEC_LOG}"
    zshef::core::interface::install "${hooks_dir}" >/dev/null
    assert_eq "hook order debian status" "0" "$?"
    assert_eq "hook order debian" $'before\ndebian::before\nmain\ndebian\nafter\ndebian::after' "$(cat "${EXEC_LOG}")"
    exit ${failed}
  ) || failed=1

  # 18d. unsupported/other OS order
  (
    function zshef::util::os::is_macos() { return 1; }
    function zshef::util::os::is_debian() { return 1; }
    : > "${EXEC_LOG}"
    zshef::core::interface::install "${hooks_dir}" >/dev/null
    assert_eq "hook order other status" "0" "$?"
    assert_eq "hook order other" $'before\nmain\nafter' "$(cat "${EXEC_LOG}")"
    exit ${failed}
  ) || failed=1
  exit ${failed}
) || failed=1

exit ${failed}
