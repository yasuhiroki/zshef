#!/usr/bin/env zsh

source ${${(%):-%N}:A:h}/../init.sh

failed=0
zshef::util::os::is_osx   || { echo 'Failed, should be return 0'; failed=1; }
zshef::util::os::is_linux && { echo 'Failed, should be return 1'; failed=1; }
exit ${failed}
