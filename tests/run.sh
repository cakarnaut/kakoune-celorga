#!/bin/sh
# All tests:          sh tests/run.sh
# Script tests only:  sh tests/run.sh quick
# Needs: celorga, jq, gawk, GNU date; for the end-to-end tests python3 and kak.
cd "$(dirname "$0")" || exit 1
rc=0
for t in *-test.sh; do
    sh "$t" || rc=1
done
if [ "${1:-}" != quick ]; then
    PYTHONDONTWRITEBYTECODE=1 python3 e2e.py || rc=1
fi
exit $rc
