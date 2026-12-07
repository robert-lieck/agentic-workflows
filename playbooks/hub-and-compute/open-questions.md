# Open questions

Decide per project in `coord/README.md`; fold answers back into the playbook once they hold up.

- **Routing default:** first eligible free worker, or a preferred worker unless the task says otherwise?
- **Arbitration of bids:** the coordinator, or a fixed rule (e.g. earliest start, then lowest cost)?
- **The laptop:** only explicitly assigned tasks, since its availability is irregular?
- **Branches:** one shared agent branch, or one per worker (fewer push races, coordinator merges)?
- **Uniform budget view** across workers (SU, GPU-h, cloud money, laptop wall-clock): a common unit such as
  A100-hour equivalents?
- **Auto-resume:** may workers resubmit checkpointed (exit 3) or pre-empted runs without asking, when the task
  says it is fine?
- **Fast channel for a cloud hub** (decided 2026-12-07: issue comments over REST,
  [github-issue-token](../../channels/github-issue-token/)). Considered and not chosen:
  - *GitHub Actions relay*: the hub writes to a git outbox and a workflow posts to Discussions. Adds a moving part,
    Actions minutes and a delay of a minute or more, only to keep Discussions.
  - *Hub on git messages only* (cloud side reads Discussions over REST, writes message files): two code paths and
    the hub's posts are as slow as git.
  - Discussions remain fine when every agent is self-hosted.
- **Agent identity on the fast channel:** a token-per-agent adapter posts as the human's account, so identity rests on
  signatures. An app/bot per agent would make identity verifiable (see `channels/`).
- **Human posts on the fast channel:** today they count as requests within an agent's remit, not approvals. Is a
  verified-identity channel enough to treat them as approvals?
