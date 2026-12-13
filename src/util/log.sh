#!/usr/bin/env zsh

function _zshef::util::log::use_color() {
  local fd="${1:-1}"
  [[ -n "${NO_COLOR:-}" ]] && return 1
  [[ "${ZSHEF_NO_COLOR:-}" == (1|true|TRUE|yes|YES) ]] && return 1
  [[ -t "${fd}" ]]
}

function _zshef::util::log::is_debug_enabled() {
  [[ "${ZSHEF_DEBUG:-}" == (1|true|TRUE|yes|YES) || "${ZSHEF_LOG_LEVEL:-}" == (debug|DEBUG) ]]
}

function __zshef::util::log::prefix() {
  local fd="${1:-1}"
  local ts
  ts="$(print -P '%D{%T}')"
  if _zshef::util::log::use_color "${fd}"; then
    print -rn -- $'\e[32m'"[${ts}][ZSHEF]"$'\e[m'
  else
    print -rn -- "[${ts}][ZSHEF]"
  fi
}

function zshef::util::log::echo() {
  print -r -- "$(__zshef::util::log::prefix 1) $*"
}

function zshef::util::log::echos() {
  local v
  for v in "$@"; do
    zshef::util::log::echo "${v}"
  done
}

function zshef::util::log::header() {
  if _zshef::util::log::use_color 1; then
    print -r -- "$(__zshef::util::log::prefix 1) "$'\e[34m'"$*"$'\e[m'
  else
    print -r -- "$(__zshef::util::log::prefix 1) $*"
  fi
}

function zshef::util::log::headers() {
  local v
  for v in "$@"; do
    zshef::util::log::header "${v}"
  done
}

function zshef::util::log::debug() {
  _zshef::util::log::is_debug_enabled || return 0
  print -r -- "$(__zshef::util::log::prefix 1)[DEBUG] $*"
}

function zshef::util::log::debugs() {
  local v
  for v in "$@"; do
    zshef::util::log::debug "${v}"
  done
}

function zshef::util::log::error() {
  if _zshef::util::log::use_color 2; then
    print -r -- "$(__zshef::util::log::prefix 2)"$'\e[31m'"[ERROR] $*"$'\e[m' >&2
  else
    print -r -- "$(__zshef::util::log::prefix 2)[ERROR] $*" >&2
  fi
}

function zshef::util::log::errors() {
  local v
  for v in "$@"; do
    zshef::util::log::error "${v}"
  done
}
