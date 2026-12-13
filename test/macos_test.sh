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
MOCK_LOG="${TEST_TMPDIR}/brew.log"
mkdir -p "${MOCK_BIN}"

cleanup() {
  [[ -n "${TEST_TMPDIR:-}" && -d "${TEST_TMPDIR}" ]] && rm -rf "${TEST_TMPDIR}"
}
trap cleanup EXIT

cat <<'EOF' > "${MOCK_BIN}/brew"
#!/bin/sh
echo "brew:$*" >> "${MOCK_LOG}"
case "$1" in
  outdated)
    if [ -n "${MOCK_OUTDATED:-}" ]; then
      printf '%s\n' "${MOCK_OUTDATED}"
    fi
    ;;
  upgrade)
    exit "${MOCK_UPGRADE_EXIT:-0}"
    ;;
  list)
    shift
    case " ${MOCK_INSTALLED:-} " in
      *" $1 "*) exit 0 ;;
      *) exit 1 ;;
    esac
    ;;
esac
EOF

cat <<'EOF' > "${MOCK_BIN}/custombrew"
#!/bin/sh
echo "custombrew:$*" >> "${MOCK_LOG}"
if [ "$1" = "outdated" ] && [ -n "${MOCK_OUTDATED:-}" ]; then
  printf '%s\n' "${MOCK_OUTDATED}"
fi
EOF

cat <<'EOF' > "${MOCK_BIN}/legacybrew"
#!/bin/sh
echo "legacybrew:$*" >> "${MOCK_LOG}"
EOF

chmod +x "${MOCK_BIN}/brew" "${MOCK_BIN}/custombrew" "${MOCK_BIN}/legacybrew"
export MOCK_LOG
export PATH="${MOCK_BIN}:${PATH}"

# 1. macos::install supports single, multiple packages, and custom ZSHEF_MACOS_INSTALL_CMD
(
  unset ZSHEF_MACOS_INSTALL_CMD ZSHEF_MAC_INSTALL_CMD
  : > "${MOCK_LOG}"
  zshef::util::os::macos::install "git"
  zshef::util::os::macos::install "jq" "ripgrep"
  assert_eq "install brew log" $'brew:install git\nbrew:install jq ripgrep' "$(cat "${MOCK_LOG}")"

  export ZSHEF_MACOS_INSTALL_CMD="custombrew"
  : > "${MOCK_LOG}"
  zshef::util::os::macos::install "fd"
  assert_eq "install custombrew log" "custombrew:install fd" "$(cat "${MOCK_LOG}")"

  zshef::util::os::macos::install
  assert_eq "install empty args" "1" "$?"
  exit ${failed}
) || failed=1

# 2. macos::update exact-matches formula and skips prefix-only matches (git vs git-lfs)
(
  unset ZSHEF_MACOS_INSTALL_CMD ZSHEF_MAC_INSTALL_CMD MOCK_UPGRADE_EXIT
  export MOCK_OUTDATED=$'git-lfs\njq'
  : > "${MOCK_LOG}"
  local out
  out="$(zshef::util::os::macos::update "git")"
  assert_eq "update git-lfs only status" "0" "$?"
  assert_eq "update git-lfs only brew log" "brew:outdated --quiet git" "$(cat "${MOCK_LOG}")"
  [[ "${out}" == *"git is already updated"* ]] || {
    echo "FAIL [update already updated msg]: got '${out}'"
    failed=1
  }

  : > "${MOCK_LOG}"
  zshef::util::os::macos::update "jq" >/dev/null
  assert_eq "update exact match" $'brew:outdated --quiet jq\nbrew:upgrade jq' "$(cat "${MOCK_LOG}")"
  exit ${failed}
) || failed=1

# 3. macos::update supports tap-qualified formulas and multiple package args
(
  unset ZSHEF_MACOS_INSTALL_CMD ZSHEF_MAC_INSTALL_CMD MOCK_UPGRADE_EXIT
  export MOCK_OUTDATED=$'tool\ngit'
  : > "${MOCK_LOG}"
  zshef::util::os::macos::update "user/tap/tool" "ripgrep" "git" >/dev/null
  expected=$'brew:outdated --quiet user/tap/tool\nbrew:upgrade user/tap/tool\nbrew:outdated --quiet ripgrep\nbrew:outdated --quiet git\nbrew:upgrade git'
  assert_eq "update tap and multi" "${expected}" "$(cat "${MOCK_LOG}")"
  exit ${failed}
) || failed=1

# 4. macos::update propagates brew upgrade failure and rejects empty args
(
  unset ZSHEF_MACOS_INSTALL_CMD ZSHEF_MAC_INSTALL_CMD
  zshef::util::os::macos::update
  assert_eq "update empty args" "1" "$?"

  export MOCK_OUTDATED="git"
  export MOCK_UPGRADE_EXIT=1
  zshef::util::os::macos::update "git" >/dev/null
  assert_eq "update upgrade failure" "1" "$?"
  exit ${failed}
) || failed=1

# 5. macos::is_installed checks package presence and empty arg
(
  unset ZSHEF_MACOS_INSTALL_CMD ZSHEF_MAC_INSTALL_CMD
  export MOCK_INSTALLED="git jq"
  zshef::util::os::macos::is_installed "git"
  assert_eq "is_installed git" "0" "$?"

  zshef::util::os::macos::is_installed "missing"
  assert_eq "is_installed missing" "1" "$?"

  zshef::util::os::macos::is_installed ""
  assert_eq "is_installed empty" "1" "$?"
  exit ${failed}
) || failed=1

# 6. backward-compatible mac::* aliases and ZSHEF_MAC_INSTALL_CMD fallback
(
  unset ZSHEF_MACOS_INSTALL_CMD MOCK_UPGRADE_EXIT
  export ZSHEF_MAC_INSTALL_CMD="legacybrew"
  export MOCK_OUTDATED="git"
  export MOCK_INSTALLED="git"
  : > "${MOCK_LOG}"

  zshef::util::os::mac::install "git"
  zshef::util::os::mac::is_installed "git"
  assert_eq "legacy is_installed" "0" "$?"

  export ZSHEF_MACOS_INSTALL_CMD="custombrew"
  zshef::util::os::mac::update "git" >/dev/null
  assert_eq "legacy fallback and precedence" "legacybrew:install git" "$(head -n 1 "${MOCK_LOG}")"
  [[ "$(cat "${MOCK_LOG}")" == *"custombrew:upgrade git"* ]] || {
    echo "FAIL [ZSHEF_MACOS_INSTALL_CMD precedence]: got '$(cat "${MOCK_LOG}")'"
    failed=1
  }
  exit ${failed}
) || failed=1

exit ${failed}
