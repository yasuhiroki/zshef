#!/usr/bin/env zsh

function _zshef::util::os::mac::install::cmd() {
  echo "${ZSHEF_MAC_INSTALL_CMD:-brew}"
}

function zshef::util::os::mac::install() {
  [[ $# -gt 0 ]] || return 1
  local -a cmd=(${=$(_zshef::util::os::mac::install::cmd)})
  "${cmd[@]}" install "$@"
}

function zshef::util::os::mac::update() {
  [[ $# -gt 0 ]] || return 1
  local -a cmd=(${=$(_zshef::util::os::mac::install::cmd)})
  local pkg outdated

  for pkg in "$@"; do
    outdated="$("${cmd[@]}" outdated --quiet "${pkg}")"
    if print -r -- "${outdated}" | grep -Fxq -e "${pkg}" -e "${pkg:t}"; then
      "${cmd[@]}" upgrade "${pkg}" || return 1
    else
      zshef::util::log::echo "${pkg} is already updated"
    fi
  done
}

function zshef::util::os::mac::is_installed() {
  [[ -n "${1:-}" ]] || return 1
  local -a cmd=(${=$(_zshef::util::os::mac::install::cmd)})
  "${cmd[@]}" list "$1" >/dev/null 2>&1
}
