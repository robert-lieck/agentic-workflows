#!/usr/bin/env bash
# Wait for whatever comes first: new commits from other agents (git-watch.sh) or a fast-channel message for you
# (the command in FASTCHAN_WAIT, e.g. "fastchan.sh wait"). Prints what arrived and exits 0; exit 1 on timeout.
# Run it as a background command; your harness wakes you when it exits. Restart it after every pass.
#
#   wake.sh [timeout-min]      env: AGENT_ID, AGENT_BRANCH, optional FASTCHAN_WAIT (unset = git only)
set -uo pipefail
dir=$(cd "$(dirname "$0")" && pwd); timeout_min=${1:-0}
out=$(mktemp -d); trap 'kill $(jobs -p) 2>/dev/null; rm -rf "$out"' EXIT
"$dir/git-watch.sh" "$timeout_min" > "$out/git" 2>&1 &
[[ -n ${FASTCHAN_WAIT:-} ]] && { bash -c "$FASTCHAN_WAIT $timeout_min" > "$out/chan" 2>&1 & }
wait -n; rc=$?
sleep 1   # let a near-simultaneous second event finish printing
for f in chan git; do [[ -s $out/$f ]] && { echo "== $f =="; cat "$out/$f"; }; done
exit $rc
