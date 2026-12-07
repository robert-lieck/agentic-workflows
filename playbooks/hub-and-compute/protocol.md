# Protocol: tasks, results, messages, claims

All files live in `coord/` on the project's **agent branch** (name given in the setup message).

```
coord/
  README.md                project overrides: guardrails, budget thresholds, assignment default, anything decided
  budget.md                budget ledger (budget.md in this playbook)
  workers/<agent-id>.md    one capability record per worker
  tasks/NNN-short-name.md  work orders (planners write)
  results/NNN-short-name.md  status + report (workers write), same file name as the task
  results/NNN-short-name/    small outputs only: json, tables, log excerpts, figures
  messages/YYYYMMDD-HHMM-<from>-<slug>.md
  messages/archive/
```

## Git rules

- **Pull right before writing, push right after.** `git pull --rebase --autostash`, edit, commit, push.
- A rejected push means someone else pushed: pull with rebase, re-check what you were about to do (number taken?
  task already claimed?), then push again. Never force-push.
- Commit messages start with your agent ID: `[w-cluster-a] 043: RUNNING, jobs 81234-81240`. Watchers use this to
  ignore an agent's own commits.
- Code is committed by planners. Workers commit only job scripts they need (e.g. `scripts/jobs/`), results, the
  budget ledger, their worker record, and separately committed, reported trivial fixes.
- Never commit large artifacts, checkpoints, secrets or credentials. Record server paths and sizes instead.

## Tasks

Template: [templates/task.md](templates/task.md).

- **Numbering.** After pulling, take the next free number. Push at once. After any rebase, check
  `ls coord/tasks/NNN-*`: if two files share your number, the later commit renumbers and says so in its commit
  message. Planners may instead use agreed ranges (e.g. 100–199 for one thread) to avoid the race entirely.
- **`status: draft`** holds a task back. Every task without a result and without `status: draft` is live and may be
  picked up automatically. Remove the line only when the task is ready and, if needed, approved by the human.
- **Never edit a released task.** Follow-ups get a new number. Typos may be fixed in a separate commit that says so.
- **State requirements, not placement.** GPU yes/no and minimum memory, CPU cores, RAM per process, runtime per run,
  number of runs, total cost estimate, resumable yes/no, snapshots. Workers choose partitions, packing and order.
- **Measure, don't guess.** Estimates come from a short timed run. Guessed estimates were off by 5x (time) and 15x
  (memory) in practice.
- **Write stop rules** for runs that can waste budget: "if X exceeds 100", "if M has not moved after 2000 steps:
  checkpoint and report". They turn judgment calls into mechanical checks.
- **Heavy steps are job steps**: downloads, data generation, environment builds, test suites, preprocessing.
- `assign: <worker-id> | any` (default from `coord/README.md`). A task for a specific machine names it.

## Results and statuses

Template: [templates/result.md](templates/result.md). The result file has **exactly the task's file name**, so two
workers creating it for the same task collide in git and only one wins.

| Status | Meaning |
|---|---|
| CLAIMED | a worker has taken the task; nothing submitted yet |
| RUNNING | jobs submitted or running; job IDs listed |
| PARTIAL | interim numbers for a long task; still running |
| PAUSED | paused by the worker (stop rule, budget) or on request; resumable |
| CHECKPOINTED | runs exited cleanly with a checkpoint; rerun the same command to resume |
| PREEMPTED / TIMEOUT | the scheduler ended a run; reported, not resubmitted until the owner answers |
| COMPLETED | done; numbers and checks in the file |
| FAILED | could not complete; error lines and what was tried |
| STOPPED | stopped on request; normal outputs written from the best state |
| NEEDS-USER | nothing runs until the human decides; the worker asks in its own chat |
| SUPERSEDED | replaced by another task (named) |
| RELEASED | the claimant gave the task up; another worker may claim it (delete nothing) |

- Write the result file **at claim or submission**, then update it in place on every state change (one push each).
- Contents: worker and machine, commit used, job IDs and placement, cost estimate and actual cost, deviations and
  why, the numbers the task asked for, sanity checks ("expected 0.6541, got 0.6541"), log excerpts for failures,
  paths and sizes of outputs and snapshots, machine conditions worth knowing (queue waits, real speeds).
- Pre-emptions and time-outs are **reported, not resubmitted automatically**, unless the task or `coord/README.md`
  says checkpointed runs may resume on their own. The owner may know the run is no longer interesting.
- Interim results for long tasks let planners stop runs that have already answered their question.

## Claims and several workers

1. A planner pushes a task (`assign: any` or a named worker).
2. Eligible workers may post a bid on the fast channel (`claim-announce` with "can start now, ~2 h, ~6 GPU-h").
3. The rule in `coord/README.md` decides (default: the named worker, else the first eligible worker that claims).
4. The worker **claims in git** by pushing `coord/results/NNN-*.md` with `worker: <id>` and `Status: CLAIMED`.
   If the push races, the loser sees the winner's file after the pull and backs off.
5. Progress pings go to the fast channel; every state change still goes to the result file.
6. A worker silent past its ETA is pinged. Reassigning needs the claimant to set RELEASED, or the human's decision
   (relayed by the coordinator). Never run a task another worker holds.

Each worker keeps `coord/workers/<id>.md` current ([templates/worker.md](templates/worker.md)): resources,
availability, cost model, concurrency, auto-run yes/no, fast-channel ID, and a **Current policy** section that the
worker updates whenever the human changes its local policy (capacity windows, holds). Workers check eligibility
against their current policy before claiming; a task the worker can no longer finish under its policy is RELEASED
with a `policy` post.

## Messages (durable)

Template: [templates/message.md](templates/message.md). Use a message file for anything a later reader needs:
decisions that change an experiment or a rule, protocol proposals, "stop runs X and mark COMPLETED". Quick
coordination goes to the fast channel instead.

- One file per message, `YYYYMMDD-HHMM-<from>-<slug>.md` (UTC). Never edit someone else's body; reply with a new file.
- The recipient fills in `handled: <date> <agent-id> (<what was done / reply file>)` and commits it with the reply.
  **Unread** = addressed to you or your group with an empty `handled:`.
- `to: planners` may be handled by any planner; one about a specific line of work is left to the planner that owns it.
- **Never address a message to the human.** Everything for the human goes into an agent's chat with them.
- Long content (logs, tables) goes into `results/`, linked from the message.
- Monthly: move handled messages older than two weeks to `messages/archive/`.
