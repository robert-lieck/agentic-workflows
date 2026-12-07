# Machine rules: <host>
<!-- Put this on the compute host as CLAUDE.md / AGENTS.md (or point the session at it). Machine-specific only;
     shared rules live in the playbook. -->

## Login node (mandatory)
1. Never run downloads, preprocessing, training, env builds/compiles, test suites or pip install here; use
   sbatch/srun.
2. Caches on scratch: HF_HOME=<...> PIP_CACHE_DIR=<...> TORCH_EXTENSIONS_DIR=<...> TORCHINDUCTOR_CACHE_DIR=<...>
3. No recursive du/find on <shared fs> from the login node.
4. Before starting any long process, say what it is and where it runs; if it is not clearly a job, ask.
5. Login-node commands: <submit>, <queue>, <accounting>, git, small edits.

## This machine
- account / qos: <...>   partitions: <cheapest sufficient first, with rates>
- budget tool: <e.g. sbalance>; allowance <n> <unit> per <period>
- storage: home <quota> (no growth), scratch <path, size>; work dir <repo>/work -> <scratch path>
- the session may touch only: <repo>, <scratch project dir>. Absolute paths, never `..`.
- environment: <module loads>, <venv>, constraints file <path>
- clock / time zone: <tz> (the human is in <tz>)
- credential: <e.g. ~/.config/agentic/gh-token, chmod 600>

## Job script skeleton
```bash
#!/bin/bash
#SBATCH --account=<acct> --qos=<qos> --partition=<chosen by the worker>
#SBATCH --cpus-per-task=<n> --mem=<measured+headroom> --time=<from measured speed; generous if resumable>
#SBATCH --signal=B:USR1@600
#SBATCH --output=slurm_logs/%x-%j.out
set -euo pipefail
cd "$SLURM_SUBMIT_DIR"
export HF_HOME=<scratch>/cache/hf PIP_CACHE_DIR=<scratch>/cache/pip TORCH_EXTENSIONS_DIR=<scratch>/cache/torch_ext
echo "node $(hostname), commit $(git rev-parse --short HEAD)"
python train.py ...; rc=$?
[ $rc -eq 3 ] && echo "checkpointed; rerun the same command to resume"
exit $rc
```

## Packed small CPU runs
```bash
( python run.py --run a > logs/a.out 2>&1; echo "a exit $?" ) &
( python run.py --run b > logs/b.out 2>&1; echo "b exit $?" ) &
wait; echo all finished      # then check every "exit" line, not just the job state
```

## Standing rules from the human for this machine
- <date>: <rule>
