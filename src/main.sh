#!/usr/bin/env zsh

function zshef::help(){
cat <<-EOH
zshef [options] <command> [options] [targets...]

<command>
    init    : Create directories for zshef
    install : Run install function
    update  : Run update function
    config  : Run config function
    run     : Run install, update and config function

<options>
    --fail-fast, --stop-on-error : Stop immediately on the first error
    --continue-on-error          : Continue on error and print summary (default)
    -h, --help                   : Show this help
EOH
}

for f in "${${(%):-%N}:A:h}"/*/**/*.sh(N); do
  source "${f}"
done
