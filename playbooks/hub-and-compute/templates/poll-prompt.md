# Backstop poll prompt (worker)

Schedule this every 30-60 min next to the waiter; the waiter handles fast reactions.

```text
Worker poll. FIRST obey the machine rules (no heavy work on the login node; jobs only).
In <repo> on <branch>: (1) git pull --rebase --autostash. (2) Check the budget (<tool>); past a stop threshold:
submit nothing and report. (3) New tasks for you (no result file, no "status: draft", assign you|any): check
guardrails, cost vs per-task cap, resumability of every trainer > 30 min, stage snapshots, data steps inside jobs;
claim, submit, write coord/results/NNN-*.md with RUNNING, job IDs, placement, cost estimate; push. Unclear or over a
limit: NEEDS-USER and tell the human. (4) Running work: queue/accounting/heartbeats; stop rules; write up finished
tasks; post status on the fast channel. Report pre-emptions before resubmitting. (5) Unhandled messages to you or
workers (git and fast channel): act within your remit, reply, fill handled:, push. (6) Make sure tools/wake.sh is
running in the background. (7) Nothing changed: no message, or one short line.
```
