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
  local -a apt_opts=(${=ZSHEF_DEBIAN_APT_OPTS:-})
  $(_zshef::util::os::debian::install::cmd::sudo) $(_zshef::util::os::debian::install::cmd) install "${apt_opts[@]}" "$@"
}

function zshef::util::os::debian::update() {
  local -a apt_opts=(${=ZSHEF_DEBIAN_APT_OPTS:-})
  $(_zshef::util::os::debian::install::cmd::sudo) $(_zshef::util::os::debian::install::cmd) upgrade "${apt_opts[@]}" "$@"
}

function zshef::util::os::debian::is_installed() {
  [[ -n "${1:-}" ]] || return 1
  local pkg_status
  pkg_status="$(dpkg-query -W -f='${Status}' "$1" 2>/dev/null)" || return 1
  [[ "${pkg_status}" == "install ok installed" ]]
}

function _zshef::util::os::debian::is_ascii_armored_key() {
  LC_ALL=C grep -q -- "-----BEGIN PGP PUBLIC KEY BLOCK-----" "$1"
}

function _zshef::util::os::debian::install_keyring() {
  local tmp_key="$1"
  local keyring_path="$2"
  local keyrings_dir="${keyring_path:h}"

  $(_zshef::util::os::debian::install::cmd::sudo) mkdir -p -m 755 "${keyrings_dir}" \
    && $(_zshef::util::os::debian::install::cmd::sudo) tee "${keyring_path}" < "${tmp_key}" > /dev/null \
    && $(_zshef::util::os::debian::install::cmd::sudo) chmod go+r "${keyring_path}"
}

function _zshef::util::os::debian::write_source_list() {
  local list_path="$1"
  local entry="$2"
  local sources_list_dir="${list_path:h}"

  $(_zshef::util::os::debian::install::cmd::sudo) mkdir -p -m 755 "${sources_list_dir}" \
    && printf '%s\n' "${entry}" | $(_zshef::util::os::debian::install::cmd::sudo) tee "${list_path}" > /dev/null
}

function zshef::util::os::debian::add_repo() {
  local arch=""
  local run_update=1

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --arch)
        if [[ $# -lt 2 || -z "$2" ]]; then
          zshef::util::log::error "--arch requires a value"
          return 1
        fi
        arch="$2"
        shift 2
        ;;
      --no-update)
        run_update=0
        shift
        ;;
      --)
        shift
        break
        ;;
      -*)
        zshef::util::log::error "Unknown option: $1"
        return 1
        ;;
      *)
        break
        ;;
    esac
  done

  if [[ $# -lt 3 ]]; then
    zshef::util::log::error "Usage: zshef::util::os::debian::add_repo [--arch <arch>] [--no-update] <name> <keyring_url> <repo_url> [suite] [components...]"
    return 1
  fi

  local name="$1"
  local keyring_url="$2"
  shift 2
  local repo_spec="${(j: :)@}"

  if [[ ! "${name}" =~ ^[a-zA-Z0-9._-]+$ || "${name}" == "." || "${name}" == *..* ]]; then
    zshef::util::log::error "Invalid repository name: ${name}"
    return 1
  fi

  if [[ -z "${keyring_url}" || -z "${repo_spec}" ]]; then
    zshef::util::log::error "keyring_url and repo_spec must not be empty"
    return 1
  fi

  if [[ -z "${arch}" ]]; then
    arch="$(dpkg --print-architecture)" || return 1
    if [[ -z "${arch}" ]]; then
      zshef::util::log::error "Failed to detect dpkg architecture"
      return 1
    fi
  fi

  local keyrings_dir="${ZSHEF_DEBIAN_KEYRINGS_DIR:-/etc/apt/keyrings}"
  local sources_list_dir="${ZSHEF_DEBIAN_SOURCES_LIST_DIR:-/etc/apt/sources.list.d}"
  local tmp_key
  tmp_key="$(mktemp)" || return 1

  if ! curl -fsSL -o "${tmp_key}" "${keyring_url}"; then
    rm -f "${tmp_key}"
    return 1
  fi

  local key_ext="gpg"
  if _zshef::util::os::debian::is_ascii_armored_key "${tmp_key}"; then
    key_ext="asc"
  fi

  local keyring_path="${keyrings_dir}/${name}.${key_ext}"
  if ! _zshef::util::os::debian::install_keyring "${tmp_key}" "${keyring_path}"; then
    rm -f "${tmp_key}"
    return 1
  fi
  rm -f "${tmp_key}"

  local list_path="${sources_list_dir}/${name}.list"
  local entry="deb [arch=${arch} signed-by=${keyring_path}] ${repo_spec}"
  _zshef::util::os::debian::write_source_list "${list_path}" "${entry}" || return 1

  if [[ "${run_update}" -eq 1 ]]; then
    $(_zshef::util::os::debian::install::cmd::sudo) $(_zshef::util::os::debian::install::cmd) update || return 1
  fi
}

