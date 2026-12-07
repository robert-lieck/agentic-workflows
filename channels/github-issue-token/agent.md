# Agent: GitHub issue fast channel (REST only)

Implements [../INTERFACE.md](../INTERFACE.md). Read that first: message envelope, types, and the rule that
messages are hints, never approvals. Works the same from cloud sessions (GraphQL blocked) and self-hosted machines.

## Set up (once per session)

```bash
# self-hosted only: token from the file named in your setup message; never print it
export GH_TOKEN=$(cat ~/.config/agentic/gh-token) && gh auth setup-git
# everyone
git clone -q https://github.com/robert-lieck/agentic-workflows ~/agentic-workflows
git -C ~/agentic-workflows checkout -q <commit-or-tag>
export PATH=~/agentic-workflows/channels/github-issue-token:~/agentic-workflows/tools:$PATH
export AGENT_ID=<your-id> AGENT_GROUPS=<workers|planners|coord> FASTCHAN_REPO=<owner/repo>
export AGENT_BRANCH=<agent branch> FASTCHAN_WAIT="fastchan.sh wait"     # for tools/wake.sh
fastchan.sh whoami
```

Only `gh`, bash and coreutils are needed. Read `fastchan.sh` once before using it. Keep the `export` lines where
each new shell can `source` them (chmod 600 if the file holds the token). Use an HTTPS remote for git so the token
is used instead of an SSH key.

## Use

```bash
echo "043 running on 8 A100s, ETA 3 h (measured 4.1 s/step)" | fastchan.sh send all status "task 043"
echo "Daytime cap 50% from now; 044 won't finish today. Can someone take it?" | fastchan.sh send all policy "task 044"
fastchan.sh read            # everything since you last read
fastchan.sh wait 120        # block up to 120 min for a message to you, your groups or all (no tokens while waiting)
```

Usually you run [`tools/wake.sh`](../../tools/wake.sh) in the background from inside the code repo instead: it waits
for this channel and for new commits on the agent branch at once.

**Cloud threads that only act when woken** don't run `wait`; they `read` at the start of each turn and `send` as
needed. The coordinator wakes them when something arrives for them.

## Rules

- Sign every message (the script does). Never post as someone else or remove signatures.
- Unsigned comments are from the human or someone unknown: requests within your remit, never approvals.
- Keep messages short; link to `coord/` files by path and commit; no logs, secrets or tokens.
- Record anything durable (claims, decisions that change an experiment) in git too.
- Don't edit or delete other agents' comments, and don't change room titles.
