---
name: rust-async-lifecycle
description: Startup, cancellation and graceful shutdown of async Rust in this workspace, following the termicy cancellation convention - who may cancel, how work observes shutdown, how tasks are spawned and awaited. Use before spawning a task, writing a loop that waits or sleeps, adding a select!, touching main, signal handling, startup or shutdown, or when a binary does not exit on SIGINT/SIGTERM.
---

# Async lifecycle

Graceful shutdown follows the **cancellation convention** documented in the
[`termicy`](https://docs.rs/termicy) crate. **Read its crate-level docs
before touching lifecycle code** — they are the full rule set, seven short
points; the registry copy is
`~/.cargo/registry/src/*/termicy-*/src/lib.rs`. This skill is how those
rules land in this workspace.

## The two rules that bind every change

1. **Every binary MUST die promptly on SIGINT/SIGTERM, whatever it is
   doing.** Needing SIGKILL is a BUG, not an inconvenience.
2. **Prefer `Cancellable::until_cancelled` over a two-branch `select!`**
   whose only job is racing work against the cancellation signal.

## Who holds what

- **One root token per process**, created in `main` and cancelled by exactly
  one owner: the signal listener.

  ```rust
  let shutdown = CancellationToken::new();
  {
      let shutdown = shutdown.clone();
      tokio::spawn(async move {
          Termination::new(None).listen().await;
          shutdown.cancel();
      });
  }
  ```

- **Everything else receives `impl CancellationListener`** — it can wait for
  cancellation and derive a child, and has no `.cancel()` on what it was
  given. A function signature that takes a `CancellationToken` is claiming
  the right to stop the whole process; almost none should.
- **Cancel down, never up.** A subsystem that must stop its own work cancels
  a `child_token()` it derived.
- A subprocess whose failure makes the whole process pointless may cancel
  the root — and logs the reason first. A whole-process cancel is never
  silent.

## Observing shutdown

Race a future against shutdown with `until_cancelled`; it is cancel-biased
and returns `Result<Output, ()>`-shaped: `Err` means cancelled.

```rust
use termicy::cancellation::{Cancellable, CancellationListener};

match jobs.recv().until_cancelled(shutdown.cancelled()).await {
    Ok(job) => run(job).await,
    Err(()) => return,
}
```

- `until_cancelled_void` when which side won does not matter.
- A genuine multi-way `select!` puts the `.cancelled()` branch **first under
  `biased;`**, so a pending cancel beats new work.
- **No uncancellable waits.** Never a bare `sleep(interval).await` in a
  loop, never a `recv().await` on a channel that may stay silent, never a
  lock acquisition that can wait on a peer. Each is raced against shutdown
  or bounded by a timeout that is itself a named constant.
- `.cancelled()` borrows — use it inside an async block that owns its token;
  `.cancelled_owned()` hands a `'static` future to `spawn` or
  `with_graceful_shutdown`.
- A future that already receives the observer and watches it internally
  needs no wrapper.

## Spawning

- **No detached tasks.** Whoever spawns a task owns its handle and awaits it
  before returning, so the task's cleanup runs and its panic is seen. Use a
  `JoinSet` for a set whose results matter, a `TaskTracker` for a set that
  is only waited for.
- A spawned task receives the observer it must stop on. A task that owns
  nothing to observe is a task that cannot be stopped.
- A panic in a tokio task ends that task only. Decide what it means where
  the handle is awaited: log and continue for one request's task, stop the
  process for a task the server cannot run without.
- Blocking or CPU-heavy work goes to `spawn_blocking`; it cannot be
  cancelled once started, so it is short or checks `is_cancelled()` between
  steps.

## Draining

- Servers use `with_graceful_shutdown(shutdown.cancelled_owned())`.
- **Every wait during shutdown is bounded** by a named timeout — a peer that
  never answers must not hold the process. The bound is
  shorter than the stack's `stop_grace_period`.
- Abrupt drop of in-flight work is allowed only where something reconciles
  it afterwards. Prefer designs where dying at any instant leaves nothing
  inconsistent: SIGKILL, OOM and power loss skip every graceful path.

## Checking it

A lifecycle change is not done until it has been seen to stop:

- a test that cancels the token and asserts, within a timeout, that the
  function returned;
- for a new binary or command path, start it and send SIGINT while it is in
  its longest wait. A `main` that installs the signal listener and then
  runs a path that never observes the token has made that path unkillable.
