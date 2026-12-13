#!/usr/bin/env zsh

function zshef::util::os::is_macos() {
  [[ "$(uname)" == "Darwin" ]]
}

function zshef::util::os::is_osx() {
  zshef::util::os::is_macos "$@"
}

function zshef::util::os::is_linux() {
  [[ "$(uname)" == "Linux" ]]
}

function zshef::util::os::is_debian() {
  zshef::util::os::is_linux || return 1

  local debian_version_file="${ZSHEF_DEBIAN_VERSION_FILE:-/etc/debian_version}"
  local os_release_file="${ZSHEF_OS_RELEASE_FILE:-/etc/os-release}"

  [[ -e "${debian_version_file}" ]] && return 0

  if [[ -r "${os_release_file}" ]]; then
    local line id="" id_like=""
    while IFS= read -r line; do
      case "${line}" in
        ID=*)
          id="${${line#ID=}#[\"\']}"
          id="${id%[\"\']}"
          ;;
        ID_LIKE=*)
          id_like="${${line#ID_LIKE=}#[\"\']}"
          id_like="${id_like%[\"\']}"
          ;;
      esac
    done < "${os_release_file}"

    [[ "${id}" == (debian|ubuntu) ]] && return 0
    [[ " ${id_like} " == *" debian "* ]] && return 0
  fi

  return 1
}

function zshef::util::os::install() {
  if zshef::util::os::is_macos; then
    zshef::util::os::macos::install "$@"
  elif zshef::util::os::is_debian; then
    zshef::util::os::debian::install "$@"
  else
    zshef::util::log::error 'Not supported'
    return 1
  fi
}

function zshef::util::os::update() {
  if zshef::util::os::is_macos; then
    zshef::util::os::macos::update "$@"
  elif zshef::util::os::is_debian; then
    zshef::util::os::debian::update "$@"
  else
    zshef::util::log::error 'Not supported'
    return 1
  fi
}
