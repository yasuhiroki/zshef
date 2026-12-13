#!/usr/bin/env zsh

function _zshef::util::lang::go::install::cmd() {
  echo "${ZSHEF_GO_INSTALL_CMD:-go install}"
}

function zshef::util::lang::go::install() {
  [[ $# -gt 0 ]] || return 1
  zshef::util::mng::is_installed "go" || {
    zshef::util::log::error "required golang"
    return 1
  }

  local -a cmd=(${=$(_zshef::util::lang::go::install::cmd)})
  "${cmd[@]}" "$@"
}

function zshef::util::lang::go::update() {
  zshef::util::lang::go::install "$@"
}
