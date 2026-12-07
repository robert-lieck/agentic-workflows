# Budget

**What happened:** guardrails were per task (≤ 80 GPU-h) and per moment (≤ 20 concurrent GPU jobs). Nobody tracked
the account's monthly allowance, which nobody had mentioned. In three days of auto-run about 90% of it was used,
almost all by this project, and all compute stopped until the monthly reset. Mixed GPU requests landed on a type that
cost ~6x for little gain. The worker first attributed the usage to "others"; it was ours.

Concurrency caps limit *rate*, not *money*. You need both.

## Rules

1. **Find the budget on day one** (the accounting tool, e.g. Slurm `sbalance`/`sreport`/`GrpTRESMins`, or a cloud
   bill). Tell the human the number in plain terms (GPU-hours, rough money) and record it in `coord/budget.md`.
2. **Ledger** in `coord/budget.md`, updated by each worker for its own allowance:

   ```markdown
   ## <worker-id>: <account / allowance name>
   unit: SU | GPU-h | €   rates: 1 A100-h = 555 SU, 1 CPU core-h = 5.5 SU   (example)
   period: monthly, resets 1st
   allowance: 180000   used: 41000 (23%)   reserved by running jobs: 6000
   burn: 9000/day (last 3 days)   projected exhaustion: 2026-12-22
   updated: 2026-12-07 09:00 UTC
   ```
3. **Check before every submission and at least daily.** Count reservations: running jobs reserve their full time
   limit against the cap.
4. **Tasks state total cost** in the allowance's unit (or a common unit such as A100-hour equivalents); results report
   the estimate at submission and the actual cost at the end.
5. **Thresholds that act by themselves** (defaults; override in `coord/README.md`):

   | Used | Behaviour |
   |---|---|
   | < 50% | normal auto-run within per-task cap |
   | ≥ 50% | only tasks marked urgent; others wait |
   | ≥ 75% | nothing new without the human's go-ahead (NEEDS-USER) |
   | reserve | keep ~10% for the end of the period |

6. **Per-task cost cap** agreed with the human. Above it: NEEDS-USER.
7. **Near the cap:** say so early, with options (pause with checkpoints / let run / keep some). On "stop":
   checkpoint-and-exit everything, cancel queued jobs, post an `alert` to `all` on the fast channel and a message
   file, and tell the human. Afterwards new tasks carry `status: draft` until the human approves.
8. **Spend well:** trunk/branch designs (shared stages computed once, arms branch from snapshots), measured speed-ups
   that don't change results, early stopping of runs that have answered their question, cheapest sufficient hardware.

The coordinator keeps the cross-worker view and gives the human a one-line summary when it changes materially.
