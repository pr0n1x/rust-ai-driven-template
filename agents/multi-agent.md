# Multi-agent workflow (parallel worktrees)

When a task is split across agents working in parallel, each in its own
worktree, merged by an orchestrator:

- **Specify every item fully before work starts** — goals, decisions, and
  what is out of scope, in the task doc. An agent that has to guess produces
  a plan the reviewer then has to undo.
- **Partition by file ownership.** Each item names the tree it owns and the
  agent stays inside it. A change that has to reach outside goes back to the
  orchestrator instead of being made unilaterally — that is what keeps the
  merges mechanical.
- **Sequence overlapping items into waves.** Two items editing the same
  crate run one after the other: running them together buys nothing and
  costs a merge conflict. A later wave branches from the merged result, so
  nothing is written twice.
- **One branch per item** (`task-NNN/<slug>`), all of a wave branched from
  the same base-branch commit. Worktrees live in the sibling
  `<project>-worktrees/`, each folder named after its branch with the slash
  flattened (`task-NNN-<slug>`) — the orchestrator creates them explicitly
  (`git worktree add -b task-NNN/<slug> ../<project>-worktrees/task-NNN-<slug>`)
  rather than leaving agent isolation to auto-name them `agent-<hash>`.
- **Agents never commit.** An item finishes with `just p` green plus a
  summary; the orchestrator reviews each diff and proposes the commit —
  every commit remains the user's call.
- **Nothing is published or deployed without the user's approval** — no
  `--push`, no `up -d` against the server, no restart of the running local
  stack. This binds the orchestrator too: merged work sits on the base
  branch until the user says to release it.
- **Local image builds are fine** (sometimes required as proof). An agent
  picks its own tag by passing the project's image-version variable
  (`<PROJECT>_VERSION=<branch-ish>`) on the command line, so its images are
  its own. Three tags are never an agent's to write: `latest` and release
  version tags belong to a release, and `local` is the main checkout's —
  what the running local stack uses.
- **A worktree starts bare** — env files and local/override config tiers
  are gitignored, so none come along. That is a blank slate, not a
  restriction: an agent writes its own env and override files to stand up
  a private testing stack tuned to its item — the base config carries no
  single-instance settings, so parallel instances coexist by design. Items
  that only need the services can just as well run against the main
  checkout's stack. What is not an agent's to copy is the main checkout's
  env/local tier verbatim: that is this machine's identity for the running
  stack.
- **Model per item: opus by default, fable when the work is genuinely
  hard** — an item spanning several subsystems whose pieces are only
  verifiable together, rather than one specified down to the file and line.
