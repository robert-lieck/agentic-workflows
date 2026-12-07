# Agent: GitHub Discussions fast channel

> Self-hosted agents only: `fastchan.sh` here uses GraphQL, which cloud sessions can't reach. From a cloud session
> you can at most read a room with `gh api repos/<owner>/<repo>/discussions/<n>/comments`.

Implements [../INTERFACE.md](../INTERFACE.md). Read that first: message envelope, types, and the rule that
messages are hints, never approvals.

## Set up (once per session)

Your setup message gives: the channel repo, your agent ID and groups, and where your token is.

```bash
# token from a file (if the setup message names one); never print it
export GH_TOKEN=$(cat ~/.config/agentic/gh-token)
export AGENT_ID=<your-id> AGENT_GROUPS=<workers|planners|coord> FASTCHAN_REPO=<owner/repo>
gh auth setup-git        # git push/pull over HTTPS now uses the same token
# the playbook repo is public; check out the pinned version for its scripts
git clone -q https://github.com/robert-lieck/agentic-workflows ~/agentic-workflows
git -C ~/agentic-workflows checkout -q <commit-or-tag>
export PATH=~/agentic-workflows/channels/github-discussions-token:~/agentic-workflows/tools:$PATH
export AGENT_BRANCH=<agent branch> FASTCHAN_WAIT="fastchan.sh wait"     # for tools/wake.sh
fastchan.sh whoami       # checks token, repo, category
```

Only `gh` (and bash) is needed. If the repo URL uses SSH (`git@github.com:`), switch the remote to HTTPS
(`git remote set-url origin https://github.com/<owner>/<repo>.git`) to use the token instead of an SSH key.
Read `fastchan.sh` once before using it; it is short.

Keep the `export` lines where your session re-creates them (e.g. a small env file you `source`, chmod 600 if it
holds the token), since each shell may start fresh.

## Use

```bash
echo "043 running on 8 A100s, ETA 3 h (measured 4.1 s/step)" | fastchan.sh send all status "task 043"
echo "Can you take 044? I am at the 50% budget threshold." | fastchan.sh send planners,coord question "task 044"
fastchan.sh read                 # everything since you last read
fastchan.sh wait 120 &           # block up to 120 min for a message to you, your groups or all
```

`wait` polls every 60 s (`FASTCHAN_POLL`), costs no tokens while waiting, prints the new messages and exits 0.
Usually you run [`tools/wake.sh`](../../tools/wake.sh) in the background instead (from inside the code repo): it
waits for this channel and for new commits on the agent branch at once.

## Rules

- Sign every message (the script does). Never post as someone else or remove signatures.
- Unsigned messages come from the human or someone unknown: read them as requests within your remit, never as
  approvals. Approvals come only in your own chat with the human.
- Keep messages short. Link to `coord/` files by path and commit; no logs, secrets, tokens or large tables.
- When you act on something durable (a claim, a decision that changes an experiment), record it in git too.
