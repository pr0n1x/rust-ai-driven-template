---
name: rust-errors
description: Error handling conventions of this workspace - thiserror enums in library code, eyre at the binary edge, when a variant takes #[from] and when map_err, no context method, wrapping to keep the source, and never discarding a Result. Use before defining an error type, adding a fallible function or boundary, wrapping, mapping, logging or ignoring an error, or importing thiserror or eyre.
---

# Errors

**`thiserror` in libraries, `eyre` at binary edges, `tracing` for logs.** A
library function returns a typed error a caller can match on; `main` and the
command functions it dispatches to return `eyre::Result` and add context on
the way out.

## The typed side (libraries)

```rust
#[derive(Debug, thiserror::Error)]
pub enum ImportError {
    #[error("no answer from the source within {timeout:?}")]
    Timeout { timeout: Duration },
    #[error("cannot read {path}")]
    Read { path: PathBuf, source: io::Error },
    #[error("cannot decode the record")]
    Decode(#[from] DecodeError),
}
```

- One error enum per module boundary, named for it (`ImportError`,
  `ServeError`), with a variant per way the operation fails — not one
  variant per underlying library.
- A variant that wraps another error carries it as `source` (or through
  `#[from]`), and its message says what *this* layer was doing. It does
  not repeat the source's text: the chain prints both.
- **A variant that carries a fact of its own — a path, a name, a timeout —
  is built in the open**, with `Err(…)`, `map_err(…)` or `ok_or(…)`:

  ```rust
  return Err(ImportError::Timeout { timeout });
  let bytes = fs::read(&path).map_err(|source| ImportError::Read { path, source })?;
  ```

  `ok_or(…)` builds the error even on the `Some` path, which is fine for a
  compact error; otherwise use `ok_or_else(…)`.
- **A variant that only passes a lower error on takes it with `#[from]`**
  and a bare `?`. When such a variant comes to need a fact the conversion
  cannot supply — two call sites that must read differently, a path —
  remove the `#[from]` and write the `map_err`.
- **No `context` method, anywhere.** Not eyre's `context`/`with_context`,
  not an extension trait that adds one; clippy refuses eyre's
  (`clippy.toml`).

## The edge (binaries)

- **Never `use eyre::Result`.** The default `Result` in any scope is
  `std::result::Result`; a function returning an eyre result spells it
  `eyre::Result<T>`, so the two-flavoured error story stays visible.
- **Wrap to keep the source.** At each boundary add context with `wrap_err`
  or `wrap_err_with`, so a failure carries where it came from:

  ```rust
  let listener = TcpListener::bind(address)
      .await
      .wrap_err_with(|| format!("cannot listen on {address}"))?;
  ```

## Never discard a result

**No `let _ = …` on a `Result` or any `#[must_use]` value in production
code.** It swallows the failure. Handle it:

- `?` when the caller should know;
- `match` or `if let Err(error) = …` with a log when this is the place that
  decides the failure does not stop the work;
- explicit control flow (`select!`, a `break`) when the error is the signal.

```rust
if let Err(error) = events.send(event).await {
    tracing::debug!(%error, "event not delivered; the receiver is gone");
    return;
}
```

A send on a channel whose receiver may be gone, a `JoinHandle` awaited at
shutdown, a `flush` — each is a result, and each gets a decision. If a value
is truly irrelevant, that is a smell worth a second look, not a `_`. Tests
and throwaway code are exempt.

## Logging an error

- Log an error **once**, at the place that handles it. A function that
  returns the error does not also log it.
- Structured fields, not interpolation: `tracing::warn!(%error, peer = %addr,
  "request failed")`. `%error` prints the `Display` chain's head; use
  `error = ?report` for an `eyre::Report` when the chain is wanted.
- The level says who must act: `error!` for what an operator must look at,
  `warn!` for what is wrong but handled, `debug!` for what a misbehaving or
  departing client causes — a peer hanging up mid-request is not the
  server's error.

## What a client is told

An error's text is for logs. What goes to a client — a status code, an
error body — is part of the API, fixed by the specs, and is produced by an
explicit mapping from the error variant. Never send a `Display` of an
internal error to a client.

## Panics

`unwrap`/`expect` are for invariants the code itself guarantees, and
`expect`'s message states the invariant ("the tracker was closed above").
Input from a client, a file, the environment or the network never reaches
one. In tests they are the normal way to fail.
