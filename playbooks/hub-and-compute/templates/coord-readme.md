# Coordination: <project>

This folder follows the playbook <link to playbooks/hub-and-compute, pinned to a commit or tag>.
Below are this project's choices and the human's standing rules; they override the playbook's defaults.

agent branch: <branch>          fast channel: <adapter link>, <room/repo>
assignment default: named worker, else first eligible worker that claims | coordinator decides
task number ranges: none | <planner-id>: 100-199, ...
auto-run guardrails: <= <n> concurrent GPU jobs; <= <n> <unit> per task; above: NEEDS-USER
budget thresholds: 50% urgent only, 75% nothing new without go-ahead, keep 10% reserve
checkpointed runs may resume automatically: yes | no

## Standing rules from the human
- <date>: <rule>
