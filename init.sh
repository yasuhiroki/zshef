#!/usr/bin/env zsh

typeset -g ZSHEF_ROOT_DIR="${${(%):-%N}:A:h}"

source "${ZSHEF_ROOT_DIR}/src/main.sh"

(( ${path[(Ie)${ZSHEF_ROOT_DIR}/bin]} )) || path=("${ZSHEF_ROOT_DIR}/bin" $path)
export PATH
