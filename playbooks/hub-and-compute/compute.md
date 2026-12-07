# Compute rules: resumability, run control, snapshots, shared machines

Shared by every worker and every planner that writes trainers. Machine-specific values (paths, partitions,
accounts, cache locations, quotas) go in the host's machine rules file, never here.

## 1. Resumability (both sides check it)

Every non-trivial run (> ~30 min) must support run control and exact resume. Planners build it into every trainer;
workers check for it before every submission and flag or refuse tasks without it. Until a trainer has it, the worker
gives its runs a time limit far above the expected runtime and flags tasks where even that is unsafe.

**Checkpoint** = everything needed to continue bit-identically: model, optimiser, scheduler/curriculum state,
counters, RNG states, log offsets. Written atomically (write to tmp, then rename).

**Resume = rerun the identical command.** Finished runs and stages are skipped; init/branch-from arguments are ignored
once a checkpoint exists.

**Test resume once** in the smoke run (checkpoint-and-exit, then rerun). An untested resume path crashed on first
use (an RNG state loaded onto the wrong device).

## 2. Run control (talking to running jobs)

A small helper module imported by every trainer. Provide it before the first long run.

| Mechanism | Behaviour |
|---|---|
| **Control file** `<run_dir>/control.json` (or `<control_dir>/<JOB_ID>.json` for packed jobs), read every epoch or N steps | `{"id":"c1","checkpoint":true}` save and continue; `{"id":"c2","checkpoint_and_exit":true}` save and exit 3; `{"id":"c3","stop":true}` finish now with normal outputs from the best state, exit 0 |
| **Ack** `control.ack.json` | `{"id","epoch","time","action","checkpoint_path"}`; an id is never applied twice |
| **Deadline** | read the job's end time from the scheduler; checkpoint and exit 3 when time left < 2 × longest epoch + 5 min |
| **Signals** | SIGUSR1 / SIGTERM → checkpoint and exit at the next safe point; drivers forward to children |
| **Heartbeat** `status.json`, rewritten each epoch | epoch, max_epochs, sec_per_epoch, longest_epoch_s, best_loss, epochs_since_best, last_ckpt, eta_s, deadline, state |
| **Exit codes** | 0 done, 3 checkpointed (rerun to resume), anything else failure; drivers exit 3 if any run is unfinished |

The heartbeat lets the worker predict time-outs, pack jobs and send ETAs without parsing logs.

Scheduler pitfalls: a dependent job with `afterok` never starts after an exit-3 job, and a packed job with one
OOM-killed process ends as failed. Use `afterany` plus a check, or resubmit the chain.

## 3. Snapshots

Distinct from the rolling resume checkpoint, which is deleted when a run finishes.

- Runs with stages (curricula, gates, warm-up/decay, data stages) keep a full resumable snapshot at the **end of each
  stage**; long single-stage runs keep one about every 25%. A few per run, not every epoch.
- Purpose: when a curriculum changes, restart from the stage before the change instead of retraining; study models
  later. Trainers accept `--start_from_snapshot PATH` (changed arguments allowed).
- **The longer a run took, the more its snapshots matter.** If storage is tight, thin out short runs first, and only
  after asking. **Never delete checkpoints or snapshots of long or staged runs without the human's decision**, even if
  someone earlier said "can be deleted" for another purpose.
- Trigger milestones on crossing (`prev < m <= now`), not on equality; schedules jump over exact values.
- Results list snapshot paths and sizes. The worker checks staged tasks for snapshots before running them.

## 4. Shared-machine hygiene

From an incident: a dataset download on a shared login node ran for over an hour, slowed the node for ~250 users and
dropped the human's remote connection to the worker session.

1. Never run downloads, preprocessing, tokenisation, training, environment builds or compiles, test suites, or
   `pip install` on a login node. Submit them as jobs (`sbatch`, or `srun` for short tests).
2. Login-node commands stay light: submit, queue, accounting, git, small edits. No recursive `du`/`find` on shared
   filesystems (do it in a job).
3. Before starting any long process, say what it is and where it runs. If it is not clearly a job, ask.
4. Keep caches (e.g. `HF_HOME`, `PIP_CACHE_DIR`, `TORCH_EXTENSIONS_DIR`, `TORCHINDUCTOR_CACHE_DIR`) on scratch, not on a
   quota-limited home.
5. Do not restart a big download unless asked; check what exists; run it resumably in a job with a log.
6. Touch only the repo and your own scratch project directory. Use absolute paths, never `..`.
7. The same applies to any agent host: the agent session itself must stay responsive.

## 5. Running well

- **Smoke test before large batches.** On a busy queue every failed attempt costs a full queue wait. The smoke run
  doubles as speed check, memory check, environment check and resume test.
- **Pin dependencies** (constraints file; `--no-deps` for compiled kernels). Upgrades during setup broke torch once.
- **Pre-build compiled extensions once** in a job before many jobs start; parallel JIT compiles stalled one job 3 h.
- **Pick the cheapest resource that is fast enough** and pin GPU types. Mixed partition lists may be billed and
  reserved at the most expensive member. Tiny sequential models idle a GPU: packed 1-core runs on a CPU partition often
  start at once while GPU queues wait.
- **Memory:** read max RSS a few minutes in; packed jobs need per-process headroom; check **every** process's exit line
  in a packed job, not just the job state.
- **Is the run doing anything?** Watch control variables, not just the loss. Pause and report a run whose controlled
  quantity cannot change (controller wind-up, unreachable schedule reference). A cheap diagnostic stage separates
  "bug" from "real effect" in minutes.
- **Report measured speed and memory** back in the result so the next estimate improves.
- **Verify diagnoses with the accounting tool** and quote its numbers.
- Use the scheduler's own clock/time zone in accounting queries; match processes exactly in monitors.
- Don't leave generated files in tracked directories; they block the next pull.
