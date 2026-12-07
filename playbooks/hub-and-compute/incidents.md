# Incident catalogue

What went wrong in one week of running this playbook (one coordinator, several planning threads, one compute worker
on a Slurm cluster), and the rule each incident produced. The rules are already in the other files; this is the why.

| What happened | Cost | Rule / fix |
|---|---|---|
| Per-task and concurrency guardrails only; monthly allowance nobody tracked | ~90% of the month's budget in ~3 days; all compute stopped | Budget ledger and thresholds ([budget.md](budget.md)) |
| "B200 or A100" requests landed on the ~6x more expensive GPU | budget | Pin the cheapest sufficient hardware |
| Budget usage attributed to "others"; it was ours | wrong conclusion relayed to all threads | Quote the accounting tool; correct explicitly |
| No checkpoints, time limit hit | ~7 long runs lost | Run control, deadline checkpoint, exit 3 ([compute.md](compute.md) §2) |
| Non-resumable runs with tight time limits | reruns | Generous limits until run control exists |
| Staged runs without stage snapshots | earlier stages retrained | Stage/periodic snapshots, checked before submission (§3) |
| Worker deleted a finished task's checkpoints; the planner needed them next | reruns | Never delete checkpoints/snapshots without asking |
| Milestone snapshots skipped (exact-equality trigger) | lost snapshots | Trigger on crossing |
| Resume path crashed on first use (RNG state on wrong device) | failed resume | Test resume in the smoke run |
| Dataset download on the login node | node slow for ~250 users; human's remote session dropped | Heavy work only in jobs (§4) |
| Guessed estimates: 5x slower, 15x more memory | budget overrun; two OOM rounds | Measure first; heartbeat ETAs; worker flags early |
| Packed CPU jobs OOM-killed, one kill unnoticed for hours | lost time | Check every process's exit line; big runs in single jobs |
| Controller wind-up; schedule stuck on an unreachable reference | hours of useless compute | Watch control variables; pause and report; diagnostic stage |
| Parallel JIT compiles of the same extension | 3-hour stall | Pre-build once in a job |
| Dependency upgrade broke torch during setup | failed setup task | Constraints file, pinned wheels |
| Missing plotting package made the report job fail | rerun | Install inside the job; environment check in smoke run |
| `afterok` chain never started after an exit-3 job | stalled pipeline | `afterany` plus a check |
| Task-number collision: two threads, same number, within a minute | confusion | Pull right before numbering; renumber on collision; or ranges |
| Task file 042 whose text said 041 | confusion | File name wins; say so |
| Messages addressed `to: user` | human had to read the repo | Never address files to the human |
| Human relaying text between chats | bottleneck | Message files; later a fast channel |
| 15-min polling, threads that can't poll | round trips of 30 min to hours; ~100 idle polling turns/day | Fast channel + waiter that costs no tokens |
| Cloud VMs die after the turn | background runs and files lost | Long runs to workers; deliverables to git or the shared folder |
| Generated files left untracked blocked `git pull` | stalled loop | No generated files in tracked dirs |
| `sacct` window given in UTC; cluster on local time | wrong numbers | Use the scheduler's clock |
| A monitor matched its own command line | false "running" | Exact process matching |
| Approval prompt through a symlink; earlier variable paths slipped past | trust issue | Full plain paths; register scratch as a working dir; never route around approvals |
