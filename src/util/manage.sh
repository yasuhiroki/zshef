#!/usr/bin/env zsh

function zshef::util::mng::is_installed() {
  [[ -n "${1:-}" ]] || return 1
  type "${1}" >/dev/null 2>&1
}

function zshef::util::mng::is_defined() {
  [[ -n "${1:-}" ]] || return 1
  (( $+functions[$1] ))
}

function zshef::util::mng::unset() {
  local cmd="${1:-}"
  [[ -n "${cmd}" ]] || return 1

  local fn
  for fn in ${(k)functions[(I)zshef::${cmd}]} ${(k)functions[(I)zshef::${cmd}::*]}; do
    unset -f "${fn}"
  done
}
