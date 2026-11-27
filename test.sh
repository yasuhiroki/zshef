#!/usr/bin/env zsh

status_code=0
for t in test/*_test.sh; do
  zsh "$t" || status_code=1
done
exit ${status_code}
