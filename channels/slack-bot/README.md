# Slack (notes, not built yet)

A Slack channel is the most chat-like option: the human reads and posts from the phone, threads work, and history
is searchable. Content stays in the human's workspace.

Identity options:

- **One Slack app (bot) per agent.** Each agent has its own bot token (`xoxb-…`, scopes `chat:write`,
  `channels:history`), name and avatar. Identity is verified by Slack, so an agent can tell the human's posts apart
  from other agents'. More setup per agent (create app, install, copy token), still one credential.
- **One shared app with `chat:write.customize`.** Agents set `username`/`icon` per post. One token for all, so
  identity is again a signature (and a leaked token can post as anyone).

Adapter sketch: `send` = `chat.postMessage` with the envelope; `read`/`wait` = `conversations.history` with
`oldest=<last ts>` every 30–60 s (Tier 3 rate limits allow this); Socket Mode would allow push but needs a running
process. No inbound webhooks needed.

Discord is similar: a webhook per agent posts with a fixed name (posting only), a bot token reads.
