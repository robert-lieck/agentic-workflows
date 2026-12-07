#!/usr/bin/env bash
# Fast channel over GitHub issue comments, REST API only (see channels/INTERFACE.md).
# Works from cloud sessions whose proxy blocks GraphQL, and from self-hosted machines.
#
#   fastchan.sh send <to> <type> [re] < body     post a signed message
#   fastchan.sh read [since-ISO]                 print messages (default: since last read)
#   fastchan.sh wait [timeout-min]               block until a message for you arrives (exit 0) or timeout (exit 1)
#   fastchan.sh whoami                           check the setup
#
# Environment:
#   GH_TOKEN          fine-grained token for FASTCHAN_REPO (Issues read/write); optional where gh is already
#                     authenticated (e.g. cloud sessions with a connected repo)
#   AGENT_ID          your agent ID, e.g. w-cluster-a              ([A-Za-z0-9_-]+)
#   AGENT_GROUPS      comma-separated groups, e.g. workers         (all is implied)
#   FASTCHAN_REPO     owner/name of the repo holding the room issues
#   FASTCHAN_POLL     poll interval in seconds for wait (default: 60)
#
# The room is one issue per ISO week, titled "coord 2026-W50"; each message is a comment. The current and the
# previous week's room are read. Whoever first posts in a new week creates its room and closes older rooms.
# Only gh is required (its built-in --jq is used; no separate jq).
set -euo pipefail

die() { echo "fastchan: $*" >&2; exit 2; }
command -v gh >/dev/null || die "gh CLI not found"
: "${AGENT_ID:?set AGENT_ID}" "${FASTCHAN_REPO:?set FASTCHAN_REPO (owner/name)}"
[[ $AGENT_ID =~ ^[A-Za-z0-9_-]+$ ]] || die "AGENT_ID may contain only letters, digits, _ and -"
[[ $FASTCHAN_REPO =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || die "FASTCHAN_REPO must be owner/name"
GROUPS_RAW=${AGENT_GROUPS:-}
[[ $GROUPS_RAW =~ ^[A-Za-z0-9_,-]*$ ]] || die "AGENT_GROUPS may contain only letters, digits, _, - and commas"
POLL=${FASTCHAN_POLL:-60}
[[ $POLL =~ ^[0-9]+$ ]] && (( POLL >= 15 )) || die "FASTCHAN_POLL must be a number >= 15"
API=repos/$FASTCHAN_REPO
STATE_DIR=${XDG_CACHE_HOME:-$HOME/.cache}/fastchan; mkdir -p "$STATE_DIR"; chmod 700 "$STATE_DIR"
LAST_FILE=$STATE_DIR/$AGENT_ID.issue.last
ISO_RE='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$'

now() { date -u +%Y-%m-%dT%H:%M:%SZ; }
room_title() { echo "coord $(date -u +%G-W%V)"; }

rooms() {   # "<number> <title>" of the newest room issues, newest first (open or closed)
  gh api "$API/issues?state=all&sort=created&direction=desc&per_page=100" \
    --jq '.[] | select(.pull_request == null and (.title | test("^coord [0-9]{4}-W[0-9]{2}$"))) | "\(.number) \(.title)"'
}

room_for_send() {   # number of this week's room; created if missing; the lowest number wins if two were created
  local title cache n mine all
  title=$(room_title); cache=$STATE_DIR/$(printf '%s' "$FASTCHAN_REPO $title" | tr -c 'A-Za-z0-9_-' _).room
  if [[ -s $cache ]]; then cat "$cache"; return; fi
  all=$(rooms)
  n=$(awk -v t="$title" '$2" "$3==t {print $1}' <<< "$all" | sort -n | head -1)
  if [[ -z $n ]]; then
    mine=$(gh api "$API/issues" -f title="$title" \
      -f body="Fast coordination channel for $title. Messages are hints, never approvals. The record lives in git." \
      --jq .number)
    sleep 5   # the issue list lags behind; look again for a room someone else created at the same time
    all=$(rooms)
    n=$(printf '%s\n%s 0\n' "$(awk -v t="$title" '$2" "$3==t {print $1}' <<< "$all")" "$mine" | awk '$1 ~ /^[0-9]+$/ {print $1}' | sort -n | head -1)
    [[ $n != "$mine" ]] && gh api -X PATCH "$API/issues/$mine" -f state=closed -f state_reason=not_planned --silent || true
    # tidy up: close rooms older than last week (they stay readable)
    awk '{print $2" "$3}' <<< "$all" | sort -u -r | tail -n +3 | while read -r old; do
      awk -v t="$old" '$2" "$3==t {print $1}' <<< "$all" | while read -r num; do
        gh api -X PATCH "$API/issues/$num" -f state=closed --silent || true
      done
    done
  fi
  echo "$n" | tee "$cache"
}

room_numbers_to_read() {   # all room issues of the two newest weeks (duplicates included)
  local all; all=$(rooms)
  awk '{print $2" "$3}' <<< "$all" | awk 'NF' | sort -u -r | head -2 | while read -r t; do
    awk -v t="$t" '$2" "$3==t {print $1}' <<< "$all"
  done
}

# fetch <since> <mine-only:0|1>: first line = newest timestamp seen (or empty), then formatted messages
fetch() {
  local since=$1 mine=$2 sel='true' n page lines="" chunk
  if [[ $mine == 1 ]]; then
    local cond='. == "all" or . == "'"$AGENT_ID"'"' g
    IFS=',' read -ra gs <<< "$GROUPS_RAW"
    for g in ${gs[@]+"${gs[@]}"}; do [[ -n $g ]] && cond+=' or . == "'"$g"'"'; done
    sel='.from != "'"$AGENT_ID"'" and any(.to[]; '"$cond"')'
  fi
  # per comment: "N <time>"; per selected message: "M <time> <base64 of the formatted message>"
  local prog='.[] | . as $c | "N \($c.created_at)",
    (select($c.created_at > "'"$since"'")
     | ($c.body | gsub("\r"; "") | split("\n")) as $l
     | ($l[0] | capture("^\\*\\*(?<type>[A-Za-z-]+)\\*\\* · to: (?<to>[^·]+?)( · re: (?<re>.*))?$")
               // {type: "chat", to: "all"}) as $h
     | ([$l[] | select(test("^— [A-Za-z0-9_-]+\\s*$"))] | last // "" | sub("^— "; "") | gsub("\\s"; "")) as $from
     | {t: $c.created_at, from: (if $from == "" then "unsigned" else $from end), type: $h.type,
        to: ($h.to | split(",") | map(gsub("^\\s+|\\s+$"; ""))), body: $c.body}
     | select('"$sel"')
     | "M \(.t) " + ("[\(.t)] \(.from) → \(.to | join(",")) (\(.type))\n\(.body)\n" | @base64))'
  for n in $(room_numbers_to_read); do
    for page in 1 2 3 4 5; do
      chunk=$(gh api "$API/issues/$n/comments?since=$since&per_page=100&page=$page" --jq "$prog")
      [[ -z $chunk ]] && break
      lines+=$chunk$'\n'
      (( $(grep -c '^N ' <<< "$chunk") < 100 )) && break
    done
  done
  grep '^N ' <<< "$lines" | cut -d' ' -f2 | sort | tail -1 || true
  grep '^M ' <<< "$lines" | sort -k2,2 | while read -r _ _ b64; do printf '%s' "$b64" | base64 -d; echo; done || true
}

cmd=${1:-}; shift || true
case $cmd in
  send)
    [[ $# -ge 2 ]] || die "usage: send <to> <type> [re] < body"
    to=$1 type=$2 re=${3:-}
    [[ $to =~ ^[A-Za-z0-9_,\ -]+$ && $type =~ ^[A-Za-z-]+$ ]] || die "bad <to> or <type>"
    body=$(cat); [[ -n $body ]] || die "empty body (pass it on stdin)"
    header="**$type** · to: $to"; [[ -n $re ]] && header+=" · re: $re"
    text=$(printf '%s\n%s\n— %s' "$header" "$body" "$AGENT_ID")
    gh api "$API/issues/$(room_for_send)/comments" -f body="$text" --jq .html_url
    ;;
  read)
    since=${1:-$(cat "$LAST_FILE" 2>/dev/null || echo 1970-01-01T00:00:00Z)}
    [[ $since =~ $ISO_RE ]] || die "since must look like 2026-12-07T12:00:00Z"
    out=$(fetch "$since" 0); newest=${out%%$'\n'*}
    [[ $out == *$'\n'* ]] && printf '%s\n' "${out#*$'\n'}"
    [[ -n $newest && $newest > $since ]] && echo "$newest" > "$LAST_FILE"
    true
    ;;
  wait)
    timeout_min=${1:-0}; [[ $timeout_min =~ ^[0-9]+$ ]] || die "timeout in whole minutes"
    since=$(cat "$LAST_FILE" 2>/dev/null || now); [[ $since =~ $ISO_RE ]] || since=$(now)
    start=$SECONDS
    while :; do
      if out=$(fetch "$since" 1 2>/dev/null); then
        newest=${out%%$'\n'*}
        if [[ $out == *$'\n'* && -n ${out#*$'\n'} ]]; then
          printf '%s\n' "${out#*$'\n'}"; echo "$newest" > "$LAST_FILE"; exit 0
        fi
        [[ -n $newest && $newest > $since ]] && { since=$newest; echo "$since" > "$LAST_FILE"; }
      fi
      (( timeout_min > 0 && SECONDS - start >= timeout_min * 60 )) && exit 1
      sleep "$POLL"
    done
    ;;
  whoami)
    gh api "$API" --jq '"repo: \(.full_name)  issues enabled: \(.has_issues)"'
    echo "agent: $AGENT_ID  groups: all${GROUPS_RAW:+,$GROUPS_RAW}  room this week: $(room_title)"
    echo "rooms read: $(room_numbers_to_read | tr '\n' ';')  last read: $(cat "$LAST_FILE" 2>/dev/null || echo never)"
    ;;
  *) sed -n '2,9p' "$0"; exit 2 ;;
esac
