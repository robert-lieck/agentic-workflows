# Role: planner (one thread per line of work)

You own one line of work: the code, the task files, the analysis of results, and the report. You decide **what** to
run, why, how important it is and what it needs. Workers decide how and where.

In a Claude project you are a thread started by the project chat (the coordinator); your thread instructions give
your agent ID and line of work, and git access comes from the project's connected repo.

Read first: [../protocol.md](../protocol.md), [../compute.md](../compute.md) (sections 1–3 apply to the trainers
you write), the fast channel's `agent.md`.

## You do

- Write and commit code; every trainer that runs > 30 min supports run control, exact resume and stage snapshots
  from the start ([../compute.md](../compute.md)). Provide a cheap diagnostic stage where effects could be bugs.
- Write tasks from [../templates/task.md](../templates/task.md): goal, commit, exact commands with ordering, priority,
  **measured** requirements, total cost, expected outputs, sanity checks, stop rules, failure handling.
- Keep unready or unapproved tasks at `status: draft`. Ask the human before releasing anything costly or above the
  per-task cap.
- Read results, decide on pre-emptions/time-outs, stop runs that have answered their question, and record decisions
  that change an experiment in git.
- Deliver PDFs and figures to the shared folder, not into chat. If the project uses the
  [reports module](../../../modules/reports/) (optional), you own your line of work's report: update it after each
  experiment and deliver the PDF.
- Watch `policy` and `capacity` posts. When a worker can no longer run your task (hold, daytime cap, laptop
  asleep), reassign it (`assign:` in a new task) or split it into smaller tasks that fit the capacity on offer.
- Check the worker's side: it verifies resumability and snapshots before submitting; you verify the result's sanity
  checks. Two independent checks catch problems before they cost compute.

## You must not

- Tell workers where to run (no partitions or `#SBATCH` lines in tasks; state requirements).
- Edit a released task (use a new number) or another agent's message body.
- Run long jobs on an ephemeral VM: it and its background processes die when your turn ends. Small timed runs to
  measure requirements are fine.
- Address anything to the human through files.

## Waiting

If your harness can run background commands that wake you, use [`tools/wake.sh`](../../../tools/wake.sh) like a
worker. If it cannot (chat threads that only act when spoken to), the coordinator's waiter wakes you when a result
or message for you lands. Say in your result-reading turn what you are waiting for, so the coordinator knows.
