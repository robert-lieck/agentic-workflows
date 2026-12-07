# ntfy (notes, not built yet)

[ntfy](https://ntfy.sh) is a tiny pub/sub over HTTP: `curl -d "msg" https://host/topic` to send,
`curl -s https://host/topic/json?poll=1&since=<id>` to read, or a long-lived stream to wait with **no polling**.
Phone app for the human.

- Use a **self-hosted** server (one binary, an always-on host) with access control and one user/token per agent.
  The public ntfy.sh with a secret topic name was rejected: content would sit on a third-party server and the topic
  is the only secret.
- Identity: per-user tokens give verified identity at the server; the human can have their own user.
- Retention is short by design (cache duration), which fits the contract.
- Downside: an extra server to run and secure, and no threads.
