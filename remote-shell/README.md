# Remote-shell worker: control a machine where Claude can't run

Some machines can't host a Claude session: an unsupported CPU architecture (e.g. ppc64le login nodes), an old OS,
no outbound access to Anthropic, or a site that won't allow it. Some also can't be driven over SSH from the hub,
because SSH needs 2FA and the session dies.

A **remote-shell worker** is a small script with no intelligence, [`rsh.py`](rsh.py), running on that machine. It
polls a **private control room**, runs only commands **signed with the hub's private key**, and posts back the exit
code and output. A Claude session on the hub (a planner, or a worker thread dedicated to that machine) drives it with
`rsh.py run`, like a terminal with a few seconds of lag. All the thinking happens on the hub.

```
hub thread ──rsh.py run──▶ signed comment ──▶ [private repo, issue "rsh <worker-id>"] ◀── polls ── rsh.py serve
          ◀── exit code, stdout, stderr ◀── result comment ◀───────────────────────────── runs, posts ─┘
```

It needs only Python 3.6+ (standard library) and the `openssl` command, no root, on any CPU architecture. The
transport is GitHub issue comments over REST, the same as the default fast channel, but in **its own private repo**
and never in the shared room.

## Before you use it: read this

- **It bypasses the machine's interactive login.** If SSH needs 2FA, this gives a hub agent standing access without
  it. Many sites' acceptable-use policies forbid that. **Ask the admins first.** It is your account on the line.
- **Who can run code as you:** only holders of the hub's private key. Who can **read** commands and output: anyone
  with read access to the control repo. Keep that repo private, with nobody else added.
- **Login nodes are shared.** Heavy work goes through the scheduler (`sbatch`, `qsub`), never directly. Each command
  has a timeout (default 60 s, worker cap 600 s), so long work must be submitted as a job anyway.
- **Use the allowlist** if you want a hub agent to only look and submit, not change things (see below).

## How it is secured

| Threat | Protection |
|---|---|
| Someone posts a command in the room | Runs only if signed with the hub key (RSA-3072, SHA-256, verified by `openssl`). The worker holds only the public key, so a stolen worker can't sign. |
| A valid command is reposted (replay) | Each command carries a sequence number (time in ms) that must be higher than the last one run, and at most 10 minutes old. |
| A command meant for another worker | The worker ID is inside the signed payload. |
| Runaway or hanging commands | Per-command timeout; the whole process group is killed. stdin is `/dev/null`. |
| Huge output | The reply keeps the first 4k and last 12k characters per stream; the full output stays in `~/.local/state/agentic-rsh/<worker-id>/out/<seq>.{out,err}`. |
| Too much power | Optional allowlist: commands then run **without a shell** and must fully match one regex. |
| The token leaks | Fine-grained, one repo, Issues only, with an expiry. It can't sign commands, only read the room and post. |

Results are not signed: anyone who can post in the private room could fake a result, but not run anything. Every
reply and rejection shows up in the room, so you can read the whole session on GitHub.

## Setup (for the human)

### Once: the control repo and the hub key

1. Create a **private** repo for control rooms, e.g. `<you>/rsh-control` (Issues on; nothing else needed). One repo
   serves all remote-shell workers; each gets its own issue `rsh <worker-id>`, created by the worker on first start.
2. Give the hub access to it. In a Claude project: add the repo to the project's repositories, so its threads can
   read and post there. Make sure the Claude GitHub App can see it.
3. The hub key pair: `rsh.py keygen --dir <dir>` on the hub. In a Claude project the coordinator keeps it in the
   project folder (`/mnt/project-files/remote-shell/hub-key/`), so any thread of the project can drive the worker.
   The **public** key (`rsh-hub.pub`) is safe to paste anywhere. The **private** key never leaves the hub.

### Once per machine: one token

1. github.com → Settings → Developer settings → **Fine-grained tokens** → Generate new token. Name: the worker ID
   (e.g. `rsh-cluster-a`). Expiration: e.g. 30 days. Repository access: **Only select repositories** → the control
   repo. Permissions: **Issues: Read and write**. Nothing else.
2. On the machine, in your own shell:
   ```bash
   mkdir -p ~/.config/agentic && chmod 700 ~/.config/agentic
   (umask 077 && cat > ~/.config/agentic/gh-token)       # paste the token, Enter, Ctrl-D
   cat > ~/.config/agentic/rsh-hub.pub                    # paste the PUBLIC key block, Enter, Ctrl-D
   curl -fsSLo ~/.config/agentic/rsh.py \
     https://raw.githubusercontent.com/robert-lieck/agentic-workflows/<commit>/remote-shell/rsh.py
   ```
   If your account already has a `gh-token` for another repo, put this one elsewhere and set
   `GH_TOKEN=$(cat <file>)` in the start command below instead.
3. Optional allowlist, `~/.config/agentic/rsh-allow`, one Python regex per line, matched against the whole command:
   ```
   # look and submit only
   squeue( -u myuser)?( --start)?
   sacct( -[A-Za-z]+( [A-Za-z0-9_,.:=-]+)?)*
   sbatch [A-Za-z0-9_./-]+\.sh
   (cat|tail|head|ls) [A-Za-z0-9_./ -]+
   ```
   Without the file, any signed command runs in `bash -c`.

### Start, stop

```bash
tmux new -s rsh                    # survives logout; detach with Ctrl-b d, reattach with: tmux attach -t rsh
export RSH_WORKER=rsh-cluster-a RSH_REPO=<you>/rsh-control
python3 ~/.config/agentic/rsh.py serve
```

It posts `rsh-online` in its room and then waits. While idle it polls every 20 s (`RSH_POLL`), and every 3 s for
5 minutes after each command, which stays far inside GitHub's 5,000 requests per hour. It survives network outages
by backing off and retrying.

To stop it: the hub runs `rsh.py stop`, or you press Ctrl-C in tmux, or you **revoke the token** (it then can't
read the room, so nothing more runs). Settings for the worker: `RSH_WORKDIR` (default home), `RSH_MAX_TIMEOUT`
(default 600 s), `RSH_PUBKEY`, `RSH_ALLOW`.

It lasts as long as the tmux session does: a reboot of the login node or a tmux reaper ends it, and you restart it
with the three lines above. Some sites forbid long-running processes on login nodes. Ask, as above.

### Tell the hub

Ask the coordinator to set up a thread for the machine, or put this in a thread's setup message:

```text
Remote-shell worker: <worker-id> on <machine>, control repo <you>/rsh-control.
Drive it as in https://github.com/robert-lieck/agentic-workflows/blob/<commit>/remote-shell/agent.md
Hub key: <path to rsh-hub.key>. Machine rules: <path or summary: scheduler, partitions, budget, scratch>.
```

## In the hub-and-compute playbook

A remote-shell worker is a **compute worker whose hands are on the machine and whose head is on the hub**. The hub
thread that drives it takes the worker role ([roles/worker.md](../playbooks/hub-and-compute/roles/worker.md)) for
that machine: it claims tasks, submits jobs, monitors, keeps the ledger and posts on the shared fast channel under
the worker ID. It is woken by the coordinator or by its own reminders instead of by a waiter on the machine, so it
checks queues on a schedule rather than reacting within seconds.

## Swapping the transport

The script talks to GitHub through one small class (`GitHub`: find or create the room, list new comments, post).
Another private channel (a self-hosted ntfy topic with auth, a Slack DM, a shared file system both sides can see)
needs only another class with those three methods. Signing, replay protection and execution stay the same.
