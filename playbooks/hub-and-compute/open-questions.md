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
- **Agent identity on the fast channel:** a token-per-agent adapter posts as the human's account, so identity rests on
  signatures. An app/bot per agent would make identity verifiable (see `channels/`).
- **Human posts on the fast channel:** today they count as requests within an agent's remit, not approvals. Is a
  verified-identity channel enough to treat them as approvals?
