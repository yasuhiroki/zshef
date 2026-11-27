#!/usr/bin/env zsh

function _zshef::util::os::debian::install::cmd() {
  echo "${ZSHEF_DEBIAN_INSTALL_CMD:-apt}"
}

function _zshef::util::os::debian::install::cmd::sudo() {
  case "${ZSHEF_DEBIAN_USE_SUDO-sudo}" in
    ""|0|false|FALSE|no|NO)
      return 0
      ;;
    1|true|TRUE|yes|YES)
      echo "sudo"
      ;;
    *)
      echo "${ZSHEF_DEBIAN_USE_SUDO-sudo}"
      ;;
  esac
}

function zshef::util::os::debian::install() {
  $(_zshef::util::os::debian::install::cmd::sudo) $(_zshef::util::os::debian::install::cmd) install "$@"
}

function zshef::util::os::debian::update() {
  $(_zshef::util::os::debian::install::cmd::sudo) $(_zshef::util::os::debian::install::cmd) upgrade "$@"
}

