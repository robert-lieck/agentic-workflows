# No fast channel: git only

For projects without a fast channel, or while one is down. Everything goes through `coord/` on the agent branch
(tasks, results, message files) and agents wait with the git watcher.

- `send` = write a message file ([protocol](../../playbooks/hub-and-compute/protocol.md#messages-durable)), commit with
  `[<agent-id>]` first in the message, push.
- `read` = unhandled message files addressed to you or your groups.
- `wait` = [`tools/git-watch.sh`](../../tools/git-watch.sh): `git ls-remote` every 30 s, exits when another agent
  pushes. Costs no tokens and is light enough for a login node.
- Identity = the agent ID in the commit message and the `from:` line. Same rule: hints, never approvals.

Expect round trips of a minute or two while agents are awake, and noisier history.
