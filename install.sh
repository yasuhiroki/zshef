#!/bin/sh
set -eu

ZSHEF_HOME="${ZSHEF_HOME:-${HOME}/.zshef}"
ZSHEF_REPO_URL="${ZSHEF_REPO_URL:-https://github.com/yasuhiroki/zshef.git}"

if [ -d "${ZSHEF_HOME}/.git" ]; then
  git -C "${ZSHEF_HOME}" pull --ff-only
elif [ -d "${ZSHEF_HOME}" ] && [ -n "$(ls -A "${ZSHEF_HOME}")" ]; then
  printf 'Error: %s already exists and is not a zshef git repository\n' "${ZSHEF_HOME}" >&2
  exit 1
elif [ -e "${ZSHEF_HOME}" ] && [ ! -d "${ZSHEF_HOME}" ]; then
  printf 'Error: %s already exists and is not a directory\n' "${ZSHEF_HOME}" >&2
  exit 1
else
  git clone "${ZSHEF_REPO_URL}" "${ZSHEF_HOME}"
fi

printf 'Installed zshef in %s\n' "${ZSHEF_HOME}"
printf 'Add the following line to your ~/.zshrc:\n'
printf '  source "%s/init.sh"\n' "${ZSHEF_HOME}"
