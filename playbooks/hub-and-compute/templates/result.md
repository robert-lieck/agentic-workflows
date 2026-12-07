# NNN: title
worker: <agent-id>   machine: <host>   commit: <hash>

**Status: CLAIMED | RUNNING | PARTIAL | PAUSED | CHECKPOINTED | PREEMPTED | TIMEOUT | COMPLETED | FAILED | STOPPED | NEEDS-USER | SUPERSEDED | RELEASED**

Cost: estimate <n> <unit> at submission; actual <n> <unit>.

## Jobs
| Job ID | Runs | Placement (partition/node, CPUs/GPU, mem, time limit) | State | Wall time |
|---|---|---|---|---|

## Key numbers
The table the task asked for.

## Sanity checks
"expected 0.6541, got 0.6541: matches".

## Observations and deviations
Short and factual: what deviates from the task or from expectation, and why. Measured speed and memory vs estimate.

## Problems and what the worker did
OOM, resubmissions, trivial fixes (with commit), error lines.

## Outputs and snapshots kept
Server paths and sizes. Nothing deleted unless stated.

## Questions (NEEDS-USER only)
What the human must decide; nothing runs until then.
