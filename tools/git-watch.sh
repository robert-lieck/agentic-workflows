#!/usr/bin/env bash
# Block until another agent pushes to the agent branch, then print what changed and exit 0 (exit 1 on timeout).
# Costs no tokens: one `git ls-remote` every GITWATCH_POLL seconds (default 30), light enough for a login node.
# Only fetches (updates origin/<branch>); never touches your working tree.
#
#   git-watch.sh [timeout-min]        run inside the repo; env: AGENT_ID, AGENT_BRANCH
# Commits whose subject starts with "[<AGENT_ID>]" are your own and are ignored.
set -euo pipefail
: "${AGENT_ID:?set AGENT_ID}" "${AGENT_BRANCH:?set AGENT_BRANCH}"
timeout_min=${1:-0}; poll=${GITWATCH_POLL:-30}; start=$SECONDS
ref="refs/remotes/origin/$AGENT_BRANCH"
git fetch -q origin "+refs/heads/$AGENT_BRANCH:$ref"
while :; do
  remote=$(git ls-remote origin "refs/heads/$AGENT_BRANCH" 2>/dev/null | cut -f1) || remote=""
  local_=$(git rev-parse -q --verify "$ref" || true)
  if [[ -n $remote && $remote != "$local_" ]]; then
    git fetch -q origin "+refs/heads/$AGENT_BRANCH:$ref"
    others=$(git log --format='%h %s' "$local_..$ref" | grep -v "^[0-9a-f]* \[$AGENT_ID\]" || true)
    if [[ -n $others ]]; then
      echo "New commits on $AGENT_BRANCH from other agents:"; echo "$others"
      echo "Changed in coord/:"; git diff --name-status "$local_" "$ref" -- coord || true
      echo "(run: git pull --rebase --autostash)"
      exit 0
    fi
  fi
  (( timeout_min > 0 && SECONDS - start >= timeout_min * 60 )) && exit 1
  sleep "$poll"
done
