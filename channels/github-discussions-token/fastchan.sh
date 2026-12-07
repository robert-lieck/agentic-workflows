#!/usr/bin/env bash
# Fast channel over GitHub Discussions (see channels/INTERFACE.md).
#
#   fastchan.sh send <to> <type> [re] < body     post a signed message
#   fastchan.sh read [since-ISO]                 print messages (default: since last read)
#   fastchan.sh wait [timeout-min]               block until a message for you arrives (exit 0) or timeout (exit 1)
#   fastchan.sh whoami                           check the setup
#
# Environment:
#   GH_TOKEN          fine-grained token for FASTCHAN_REPO (Discussions read/write); used by gh
#   AGENT_ID          your agent ID, e.g. w-cluster-a              ([A-Za-z0-9_-]+)
#   AGENT_GROUPS      comma-separated groups, e.g. workers         (all is implied)
#   FASTCHAN_REPO     owner/name of the repo holding the discussions
#   FASTCHAN_CATEGORY discussion category name (default: Coordination)
#   FASTCHAN_POLL     poll interval in seconds for wait (default: 60)
#
# One discussion per ISO week ("coord 2026-W50") is the room; each message is a comment (replies in the web UI are
# read too). Only gh is required (its built-in --jq is used; no separate jq).
set -euo pipefail

die() { echo "fastchan: $*" >&2; exit 2; }
command -v gh >/dev/null || die "gh CLI not found"
: "${AGENT_ID:?set AGENT_ID}" "${FASTCHAN_REPO:?set FASTCHAN_REPO (owner/name)}"
[[ $AGENT_ID =~ ^[A-Za-z0-9_-]+$ ]] || die "AGENT_ID may contain only letters, digits, _ and -"
GROUPS_RAW=${AGENT_GROUPS:-}
[[ $GROUPS_RAW =~ ^[A-Za-z0-9_,-]*$ ]] || die "AGENT_GROUPS may contain only letters, digits, _, - and commas"
CATEGORY=${FASTCHAN_CATEGORY:-Coordination}
POLL=${FASTCHAN_POLL:-60}
[[ $POLL =~ ^[0-9]+$ ]] && (( POLL >= 15 )) || die "FASTCHAN_POLL must be a number >= 15"
OWNER=${FASTCHAN_REPO%%/*}; NAME=${FASTCHAN_REPO#*/}
STATE_DIR=${XDG_CACHE_HOME:-$HOME/.cache}/fastchan; mkdir -p "$STATE_DIR"; chmod 700 "$STATE_DIR"
LAST_FILE=$STATE_DIR/$AGENT_ID.last
IDS_FILE=$STATE_DIR/$(printf '%s' "$FASTCHAN_REPO-$CATEGORY" | tr -c 'A-Za-z0-9_-' _).ids
ISO_RE='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$'

now() { date -u +%Y-%m-%dT%H:%M:%SZ; }
room_title() { echo "coord $(date -u +%G-W%V)"; }

ids() {   # prints "<repo-id> <category-id>", cached
  if [[ -s $IDS_FILE ]]; then cat "$IDS_FILE"; return; fi
  local cat_json; cat_json=$(printf '%s' "$CATEGORY" | sed 's/["\\]/\\&/g')
  local out
  out=$(gh api graphql -f owner="$OWNER" -f name="$NAME" -f query='
    query($owner:String!,$name:String!){repository(owner:$owner,name:$name){
      id discussionCategories(first:50){nodes{id name}}}}' \
    --jq '.data.repository as $r | ($r.discussionCategories.nodes[] | select(.name=="'"$cat_json"'") | "\($r.id) \(.id)")')
  [[ -n $out ]] || die "category '$CATEGORY' not found in $FASTCHAN_REPO (is Discussions enabled?)"
  echo "$out" | head -1 | tee "$IDS_FILE"
}

room_id() {   # this week's room; created if missing (oldest wins if two were created at once)
  local repo cat title id
  read -r repo cat < <(ids); title=$(room_title)
  id=$(gh api graphql -f owner="$OWNER" -f name="$NAME" -f cat="$cat" -f query='
    query($owner:String!,$name:String!,$cat:ID!){repository(owner:$owner,name:$name){
      discussions(first:10,categoryId:$cat,orderBy:{field:CREATED_AT,direction:DESC}){nodes{id title}}}}' \
    --jq '[.data.repository.discussions.nodes[] | select(.title=="'"$title"'") | .id] | last // empty')
  if [[ -z $id ]]; then
    id=$(gh api graphql -f repo="$repo" -f cat="$cat" -f title="$title" \
      -f body="Fast coordination channel for $title. Messages are hints, never approvals. The record lives in git." \
      -f query='mutation($repo:ID!,$cat:ID!,$title:String!,$body:String!){
        createDiscussion(input:{repositoryId:$repo,categoryId:$cat,title:$title,body:$body}){discussion{id}}}' \
      --jq '.data.createDiscussion.discussion.id')
  fi
  echo "$id"
}

# fetch <since> <mine-only:0|1>: first line = newest timestamp seen (or empty), then formatted messages
fetch() {
  local since=$1 mine=$2 cat filter=""
  read -r _ cat < <(ids)
  if [[ $mine == 1 ]]; then
    local cond='. == "all" or . == "'"$AGENT_ID"'"' g
    IFS=',' read -ra gs <<< "$GROUPS_RAW"; for g in ${gs[@]+"${gs[@]}"}; do [[ -n $g ]] && cond+=' or . == "'"$g"'"'; done
    filter='| map(select(.from != "'"$AGENT_ID"'" and any(.to[]; '"$cond"')))'
  fi
  gh api graphql -f owner="$OWNER" -f name="$NAME" -f cat="$cat" -f query='
    query($owner:String!,$name:String!,$cat:ID!){repository(owner:$owner,name:$name){
      discussions(first:2,categoryId:$cat,orderBy:{field:CREATED_AT,direction:DESC}){nodes{
        comments(last:100){nodes{createdAt body replies(last:30){nodes{createdAt body}}}}}}}}' \
    --jq '
      [.data.repository.discussions.nodes[].comments.nodes[] | (., .replies.nodes[]) | {createdAt, body}] as $all
      | ([$all[].createdAt] | max // "") as $newest
      | [$all[] | select(.createdAt > "'"$since"'")
         | (.body | gsub("\r"; "") | split("\n")) as $l
         | ($l[0] | capture("^\\*\\*(?<type>[A-Za-z-]+)\\*\\* · to: (?<to>[^·]+?)( · re: (?<re>.*))?$")
                   // {type: "chat", to: "all"}) as $h
         | ([$l[] | select(test("^— [A-Za-z0-9_-]+\\s*$"))] | last // "" | sub("^— "; "") | gsub("\\s"; "")) as $from
         | {t: .createdAt, from: (if $from == "" then "unsigned" else $from end), type: $h.type,
            to: ($h.to | split(",") | map(gsub("^\\s+|\\s+$"; ""))), body: .body}
        ] | sort_by(.t) '"$filter"'
      | $newest, (.[] | "[\(.t)] \(.from) → \(.to | join(",")) (\(.type))\n\(.body)\n")'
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
    gh api graphql -f id="$(room_id)" -f body="$text" -f query='
      mutation($id:ID!,$body:String!){addDiscussionComment(input:{discussionId:$id,body:$body}){comment{url}}}' \
      --jq '.data.addDiscussionComment.comment.url'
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
    read -r repo cat < <(ids)
    echo "agent: $AGENT_ID  groups: all${GROUPS_RAW:+,$GROUPS_RAW}  repo: $FASTCHAN_REPO  category: $CATEGORY"
    echo "room this week: $(room_title)  last read: $(cat "$LAST_FILE" 2>/dev/null || echo never)"
    ;;
  *) sed -n '2,8p' "$0"; exit 2 ;;
esac
