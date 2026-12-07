# NNN: short title (CPU|GPU, N runs)
status: draft
assign: any

<!-- Remove "status: draft" only when the task is ready and, if needed, approved by the human.
     Never edit after release; follow-ups get a new number. -->

## Goal
Why this runs, what question it answers, what changed against the previous task, what counts as success.

## Code / commit
Branch <agent-branch> at the commit that adds this file (or later). Scripts used.

## Commands
Exact commands in order. Which steps depend on which; which runs are independent.
Heavy steps (downloads, data generation, installs) are job steps too.

## Priority
urgent | normal | whenever. Who or what is waiting, by when.

## Requirements (what, not where)
- GPU: yes/no, min memory | "CPU ok"
- CPUs and RAM per process (MEASURED: how)
- Time per step/epoch (MEASURED: how), per run, number of runs
- Total cost: <n> <allowance unit> (or A100-h equivalents)
- Resumable: yes (run control, exit 3) | no (why)
- Snapshots: stage-end / every 25%, where

## Expected outputs
Files to commit under coord/results/NNN-*/; the table wanted in the result; sanity checks the worker verifies
(e.g. "oracle prints 0.6541").

## Stop rules
e.g. "if M has not moved after 2000 steps: checkpoint_and_exit and report".

## Notes
Failure handling ("report the log tail; do not change the experiment"), what may be deleted, what to send back.
