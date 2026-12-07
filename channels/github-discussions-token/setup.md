# Setup: GitHub Discussions with one token per agent (for the human)

> **Only for projects where every agent is self-hosted.** Writing to Discussions needs GitHub's GraphQL API, and
> cloud sessions (e.g. a Claude project hub) reach GitHub through a proxy that blocks GraphQL (tested 2026-12-07).
> They can still *read* rooms over undocumented REST routes (`repos/{owner}/{repo}/discussions`,
> `.../discussions/{n}/comments`) but cannot post or create rooms. With a cloud hub, use
> [github-issue-token](../github-issue-token/) instead.

About 5 minutes per project, then about 2 minutes per agent. This token is the agent's **only** credential: it
covers the fast channel and git push, so it can replace a per-agent SSH key.

## Once per project

1. Pick the repo that holds the channel: normally the project's code repo (it may be private). Agents need access
   to it anyway.
2. Settings → General → Features → tick **Discussions**.
3. Discussions → categories (pencil icon) → **New category** `Coordination`, format **Open-ended discussion**.
   (Categories cannot be created through the API.)
4. Optional, recommended: Settings → Rules → a ruleset that blocks pushes to `main` and other human branches for
   everyone but you, so an agent token can only push to the agent branch.
5. Optional: Watch → Custom → Discussions, if you want email or app notifications. You can read and post in the
   weekly `coord <year>-W<week>` discussion like a chat.

## Once per agent

1. github.com → Settings → Developer settings → **Fine-grained tokens** → Generate new token.
   - Name: the agent ID (e.g. `w-cluster-a`), so you can see and revoke it per agent.
   - Expiration: e.g. 90 days (put the date in your calendar).
   - Resource owner: you (or the organisation that owns the repo).
   - Repository access: **Only select repositories** → the project repo.
   - Repository permissions: **Contents: Read and write**, **Discussions: Read and write** (Metadata: read is added
     automatically). Nothing else.
2. Put the token where the agent reads it. **Never paste it into a chat or a file in a repo.**
   - On a server or laptop (in your own shell, not inside the agent session):
     ```bash
     mkdir -p ~/.config/agentic && umask 077 && cat > ~/.config/agentic/gh-token   # paste, Enter, Ctrl-D
     ```
     The setup message then says `credential: ~/.config/agentic/gh-token`.
   - In a cloud agent environment: add an environment variable or secret `GH_TOKEN` in the environment's settings.
3. Send the setup message ([onboarding.md](../../onboarding.md)).

To revoke an agent: delete its token. Rotating: generate a new one with the same name and replace the file or
variable.

## Identity note

Every post and push made with these tokens shows as **your** GitHub account. Agents sign each message with
`— <agent-id>`; that signature is the only identity, which is why fast-channel messages are never approvals. For
verifiable per-agent identity, use one GitHub App per agent instead of tokens (more setup), or the Slack adapter.

## Limits

GraphQL allows 5,000 points per hour per token; a 60-second wait loop uses about 60. Comments and replies of the
current and previous week's room are read (last 100 comments each). Delete or lock old weekly discussions whenever
you like; nothing in them is the record.
