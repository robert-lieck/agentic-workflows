# Onboarding an agent

One credential step, then one setup message. That's all a new agent needs.

You don't have to fill this in yourself: ask the coordinator to onboard a worker. It gives you the token settings
to create and the finished setup message to paste ([roles/coordinator.md](playbooks/hub-and-compute/roles/coordinator.md)).

## 1. Credential (once per agent)

Only for self-hosted agents (workers); agents in a Claude project use the project's GitHub access. Follow the
channel's `setup.md`. For the default [github-issue-token](channels/github-issue-token/setup.md): a fine-grained
token named after the agent, limited to the project repo, Contents + Issues read/write, with an expiry. Put it in
`~/.config/agentic/gh-token` (`chmod 600`) on the agent's machine. It covers both git push and the fast channel, so
no SSH key is needed.

**Never paste a token into a chat or a setup message.** The setup message only says where the token is.

## 2. Setup message (paste into the agent's chat)

```text
You are agent <agent-id> (role: <coordinator | planner | worker>, groups: <coord | planners | workers>)
in project "<project>", working for <human name> (time zone <tz>).

Playbook:      https://github.com/robert-lieck/agentic-workflows/tree/<commit-or-tag>/playbooks/hub-and-compute
               Read README.md, then roles/<role>.md, then the channel's agent.md. Follow them.
Code repo:     https://github.com/<owner>/<repo>   agent branch: <branch>   coordination folder: coord/
Fast channel:  https://github.com/robert-lieck/agentic-workflows/tree/<commit-or-tag>/channels/github-issue-token
               channel repo: <owner>/<repo>
Credential:    <~/.config/agentic/gh-token | env GH_TOKEN>. Never print, commit or post it.
Machine rules: <path on this host, e.g. ~/projects/<repo>/CLAUDE.md>        (workers only)
Local policy:  <e.g. "use at most 50% of CPUs 08:00-20:00, everything overnight">   (workers only)
Line of work:  <what this planner owns>                                           (planners only)

First: set up the channel and git with the credential, run `fastchan.sh whoami`, register yourself
(workers: coord/workers/<agent-id>.md), post a `status` hello to all, then tell me in one line that you are ready
and what you understood your role to be.
```

Pin `<commit-or-tag>` so agents read the same version of the playbook while a project runs.

## 3. Worker host (servers, clusters, laptops)

If the host can't run Claude, use a [remote-shell worker](remote-shell/) instead: one token, one public key and one
script on the host, and the worker's thinking runs in a hub thread.

```bash
tmux new -s agent                 # survives logout; reattach with: tmux attach -t agent
cd <repo> && git checkout <branch>
claude                             # paste the setup message
# wait until it reports ready and its waiter (tools/wake.sh) runs in the background
# enable Remote Control (/remote-control), then detach: Ctrl-b d
```

Keep **Remote Control** on even with a fast channel. The channel is for coordination between agents; Remote Control
is your admin back door: answering permission prompts, restarting a stalled loop or waiter, stopping the session,
and talking to it when the channel is down. You talk to the worker there or in its chat; you never need to log in
to the server for routine work.

Changing a worker's local policy later: tell it in its chat ("from today, max 50% CPU during the day"). It applies
the change, updates its record and announces it to the other agents.

## Checklist for a new project

- [ ] Code repo with an agent branch; `coord/` created from the playbook's templates
- [ ] Channel set up once (issue adapter: Issues on, ideally a private repo)
- [ ] Optional: a ruleset so agent tokens can only push to the agent branch
- [ ] Budget, guardrails and assignment rule written in `coord/README.md`
- [ ] Per agent: token in place, setup message sent, agent reports ready
