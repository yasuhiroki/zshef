#!/usr/bin/env zsh

function zshef::core::interface::command() {
  local cmd="$1"
  shift

  case "$cmd" in
    init)
      zshef::core::interface::init "$(pwd)" "${@}"
      ;;
    run)
      zshef::core::interface::install "$(pwd)" "${@}" \
        && zshef::core::interface::update "$(pwd)" "${@}" \
        && zshef::core::interface::config "$(pwd)" "${@}"
      ;;
    install)
      zshef::core::interface::install "$(pwd)" "${@}"
      ;;
    config)
      zshef::core::interface::config "$(pwd)" "${@}"
      ;;
    update)
      zshef::core::interface::update "$(pwd)" "${@}"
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
  __zshef::core::interface::runner "install" "$@"
}

function zshef::core::interface::update() {
  __zshef::core::interface::runner "update" "$@"
}

function zshef::core::interface::config() {
  __zshef::core::interface::runner "config" "$@"
}

function __zshef::core::interface::runner() {
  local cmd="$1"
  local work_dir="$2"
  [ -d "${work_dir}" ] || return 1
  shift 2

  zshef::util::log::header "${cmd} start"
  (
    cd "${work_dir}" || return 1
    zshef::util::log::debug "working directory ${work_dir}"

    [ -d ./cookbooks ] || return 1
    zshef::util::log::debugs ./cookbooks/*.zshef(N)

    test -n "${1}" && zshef::util::log::debug "Specify cookbooks by ${@}"
    local selected
    selected="$(__zshef::core::interface::selector "${@}")" || return 1
    [[ -n "${selected}" ]] || return 0

    local f f2
    local -A seen=()
    for f in ${(f)selected}
    do
      if (( ! ${+seen[$f]} )); then
        seen[$f]=1
        __zshef::core::interface::run::cookbook "${cmd}" "${f}" || {
          zshef::util::log::error "Error ${f} zshef::${cmd}"
          return 1
        }
      fi
      for f2 in ${(f)"$(__zshef::core::interface::selector::subdir "${${f#./cookbooks/}%.zshef}")"}
      do
        if (( ! ${+seen[$f2]} )); then
          seen[$f2]=1
          __zshef::core::interface::run::cookbook "${cmd}" "${f2}" || {
            zshef::util::log::error "Error ${f2} zshef::${cmd}"
            return 1
          }
        fi
      done
    done
  )
  local rtn=$?
  zshef::util::log::header "${cmd} end"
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
