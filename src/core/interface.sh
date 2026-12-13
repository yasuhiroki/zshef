#!/usr/bin/env zsh

function _zshef::core::interface::is_fail_fast() {
  [[ "${ZSHEF_FAIL_FAST:-0}" == (1|true|TRUE|yes|YES) ]]
}

function _zshef::core::interface::print_failure_summary() {
  local failure_log="$1"
  [[ -n "${failure_log}" && -s "${failure_log}" ]] || return 0

  local phase file
  local -a entries=()
  while IFS=$'\t' read -r phase file; do
    [[ -n "${phase}" && -n "${file}" ]] || continue
    entries+=("[${phase}] ${file}")
  done < "${failure_log}"

  (( ${#entries} > 0 )) || return 0

  zshef::util::log::error "Failed cookbooks (${#entries}):"
  local entry
  for entry in "${entries[@]}"; do
    zshef::util::log::error "  ${entry}"
  done
}

function zshef::core::interface::command() {
  local cmd="$1"
  shift

  local ZSHEF_FAIL_FAST="${ZSHEF_FAIL_FAST:-0}"
  local -a targets=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --fail-fast|--stop-on-error)
        ZSHEF_FAIL_FAST=1
        shift
        ;;
      --continue-on-error)
        ZSHEF_FAIL_FAST=0
        shift
        ;;
      --)
        shift
        targets+=("$@")
        break
        ;;
      -*)
        zshef::util::log::error "Unknown option: $1"
        return 1
        ;;
      *)
        targets+=("$1")
        shift
        ;;
    esac
  done

  case "$cmd" in
    init)
      zshef::core::interface::init "$(pwd)" "${targets[@]}"
      ;;
    run)
      local ZSHEF_FAILURE_LOG
      ZSHEF_FAILURE_LOG="$(mktemp)" || return 1
      local had_error=0 phase phase_rtn
      for phase in install update config; do
        __zshef::core::interface::runner "${phase}" "$(pwd)" "${targets[@]}"
        phase_rtn=$?
        if (( phase_rtn == 2 )); then
          rm -f "${ZSHEF_FAILURE_LOG}"
          return 1
        fi
        if (( phase_rtn != 0 )); then
          had_error=1
          if _zshef::core::interface::is_fail_fast; then
            rm -f "${ZSHEF_FAILURE_LOG}"
            return 1
          fi
        fi
      done
      if (( had_error )); then
        _zshef::core::interface::is_fail_fast || _zshef::core::interface::print_failure_summary "${ZSHEF_FAILURE_LOG}"
        rm -f "${ZSHEF_FAILURE_LOG}"
        return 1
      fi
      rm -f "${ZSHEF_FAILURE_LOG}"
      return 0
      ;;
    install)
      zshef::core::interface::install "$(pwd)" "${targets[@]}"
      ;;
    config)
      zshef::core::interface::config "$(pwd)" "${targets[@]}"
      ;;
    update)
      zshef::core::interface::update "$(pwd)" "${targets[@]}"
      ;;
    *)
      echo "No support command"
      return 1
      ;;
  esac
}

function zshef::core::interface::init() {
  local work_dir="$1"
  [ -d "${work_dir}" ] || return 1
  (
    cd "${work_dir}" || return 1
    zshef::util::log::echo "Create directory"
    mkdir -p cookbooks
    zshef::util::log::echo "Create sample zshef file"
cat <<EOH > cookbooks/sample.zshef
function zshef::install() {
  echo "Install something"
}

function zshef::update() {
  echo "Update something"
}
EOH
    )
}

function zshef::core::interface::install() {
  __zshef::core::interface::runner "install" "$@" || return 1
}

function zshef::core::interface::update() {
  __zshef::core::interface::runner "update" "$@" || return 1
}

function zshef::core::interface::config() {
  __zshef::core::interface::runner "config" "$@" || return 1
}

function __zshef::core::interface::runner::exec_target() {
  local cmd="$1"
  local target_file="$2"
  local failure_log="$3"

  (( ! ${+seen[$target_file]} )) || return 0
  seen[$target_file]=1

  if ! __zshef::core::interface::run::cookbook "${cmd}" "${target_file}"; then
    zshef::util::log::error "Error ${target_file} zshef::${cmd}"
    printf '%s\t%s\n' "${cmd}" "${target_file}" >> "${failure_log}"
    had_error=1
    _zshef::core::interface::is_fail_fast && return 1
  fi
  return 0
}

function __zshef::core::interface::runner() {
  local cmd="$1"
  local work_dir="$2"
  [ -d "${work_dir}" ] || return 2
  shift 2

  local own_failure_log=0
  local failure_log="${ZSHEF_FAILURE_LOG:-}"
  if [[ -z "${failure_log}" ]]; then
    failure_log="$(mktemp)" || return 2
    own_failure_log=1
  fi

  zshef::util::log::header "${cmd} start"
  (
    cd "${work_dir}" || return 2
    zshef::util::log::debug "working directory ${work_dir}"

    [ -d ./cookbooks ] || return 2
    zshef::util::log::debugs ./cookbooks/*.zshef(N)

    test -n "${1}" && zshef::util::log::debug "Specify cookbooks by ${@}"
    local selected
    selected="$(__zshef::core::interface::selector "${@}")" || return 2
    [[ -n "${selected}" ]] || return 0

    local f f2
    local had_error=0
    local -A seen=()
    for f in ${(f)selected}
    do
      __zshef::core::interface::runner::exec_target "${cmd}" "${f}" "${failure_log}" || return 1
      for f2 in ${(f)"$(__zshef::core::interface::selector::subdir "${${f#./cookbooks/}%.zshef}")"}
      do
        __zshef::core::interface::runner::exec_target "${cmd}" "${f2}" "${failure_log}" || return 1
      done
    done
    return ${had_error}
  )
  local rtn=$?
  zshef::util::log::header "${cmd} end"
  if (( own_failure_log )); then
    if (( rtn == 1 )) && ! _zshef::core::interface::is_fail_fast; then
      _zshef::core::interface::print_failure_summary "${failure_log}"
    fi
    rm -f "${failure_log}"
  fi
  return ${rtn}
}

function __zshef::core::interface::selector() {
  local f l rel target
  local -a all_files=() rtn=() matched=()

  if [[ $# -eq 0 ]]; then
    rtn=(./cookbooks/*.zshef(N))
    (( ${#rtn} > 0 )) && printf '%s\n' "${rtn[@]}"
    return 0
  fi

  all_files=(./cookbooks/**/*.zshef(N))
  for l in "${@}"
  do
    target="${l#./}"
    target="${target#cookbooks/}"
    target="${target%.zshef}"
    target="${target%/}"

    if [[ -z "${target}" ]]; then
      zshef::util::log::error "Cookbook not found: ${l}"
      return 1
    fi

    matched=()
    for f in "${all_files[@]}"
    do
      rel="${${f#./cookbooks/}%.zshef}"
      if [[ "${rel}" == "${target}" || "${rel}" == */"${target}" ]]; then
        matched+=("${f}")
      fi
    done

    if (( ${#matched} == 0 )); then
      zshef::util::log::error "Cookbook not found: ${l}"
      return 1
    fi
    rtn+=("${matched[@]}")
  done
  (( ${#rtn} > 0 )) && printf '%s\n' "${rtn[@]}"
  return 0
}

function __zshef::core::interface::selector::subdir() {
  local base="${1%/}"
  [[ -n "${base}" ]] || return 0

  local dir="./cookbooks/${base}"
  [[ -d "${dir}" ]] || return 0

  local f
  for f in "${dir}"/*.zshef(N)
  do
    printf '%s\n' "${f}"
    __zshef::core::interface::selector::subdir "${${f#./cookbooks/}%.zshef}"
  done
  return 0
}

function __zshef::core::interface::run::cookbook() {
  local cmd="$1"
  local f="$2"
  (
    zshef::util::mng::unset "${cmd}"
    source "${f}" || return 1
    zshef::util::log::header "Run ${f}"
    __zshef::core::interface::run::function "zshef::${cmd}::before" || return 1
    __zshef::core::interface::run::function "zshef::${cmd}" || return 1

    if zshef::util::os::is_osx; then
      __zshef::core::interface::run::function "zshef::${cmd}::osx::before" || return 1
      __zshef::core::interface::run::function "zshef::${cmd}::osx" || return 1
      __zshef::core::interface::run::function "zshef::${cmd}::osx::after" || return 1
    elif zshef::util::os::is_debian; then
      __zshef::core::interface::run::function "zshef::${cmd}::debian::before" || return 1
      __zshef::core::interface::run::function "zshef::${cmd}::debian" || return 1
      __zshef::core::interface::run::function "zshef::${cmd}::debian::after" || return 1
    fi
    __zshef::core::interface::run::function "zshef::${cmd}::after" || return 1
    return 0
  )
}

function __zshef::core::interface::run::function() {
  local fn="${1}"
  if zshef::util::mng::is_defined "${fn}"; then
    zshef::util::log::debug "${fn}"
    "${fn}" || {
      zshef::util::log::error "Error ${fn}"
      return 1
    }
  else
    zshef::util::log::debug "Skip ${fn}"
  fi
  return 0
}
