# Worker <agent-id>
machine: <host / description>          fast-channel id: <agent-id>
auto-run: yes | assigned tasks only
availability: always | e.g. weekdays 09-18 Europe/London (laptop sleeps)
resources: e.g. A100 40GB x up to 8 via queue; CPU partition 64 cores; local 16 GB RAM
max concurrency: e.g. 20 GPU jobs
cost model: <allowance name, unit, rates>   ledger: coord/budget.md
storage: e.g. scratch 1 TB shared, project dir <path>
notes: queue patterns, known limits
updated: <date>

## Current policy (set by the human; keep current, announce every change as `policy` on the fast channel)
state: active | hold (no new submissions) | stopped
capacity: e.g. 22:00-07:00 all 16 cores + GPU; 07:00-22:00 max 8 cores, no GPU; weekends all
takes: any eligible task | assigned tasks only | small tasks (< 2 h, < 8 GB)
budget: e.g. 41% used; above 50% urgent only
until: e.g. until further notice | 2026-12-14
since: <date time tz>   reason: e.g. "human in meetings daytime"
