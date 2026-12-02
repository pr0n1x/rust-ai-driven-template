---
name: rust-testing
description: What gets a test in this workspace, where the test lives and how async tests are written so they cannot hang or flake. Use before adding, moving or reviewing a Rust test, or when a test is slow, flaky or hangs.
---

# Tests

## Where a test lives

- **With the code it tests.** A unit test sits in a `#[cfg(test)] mod tests`
  beside the function; a test of a crate's public behaviour sits in that
  crate's `tests/`. A test never lives in another crate because that crate
  happened to have the fixtures.
- **Behaviour a client observes is tested from outside**, in the serving
  crate's `tests/`: start the server on `127.0.0.1:0`, make a real
  request, assert on the answer. Each
  scenario of a requirement in `openspec/specs/` is a candidate for one such
  test.

## What does not get a test

- **What a dependency already guarantees.** That the HTTP library parses a
  header; that serde round-trips a derive; that a database enforces a CHECK
  or cascades an FK. That tests the dependency.
- **A copy of shipped code.** Never retype a shipped query, encoder or
  constant into a test and assert on the copy: it proves the copy works and
  passes while the real one drifts. Call the shipped code, or don't write
  the test.
- A test that restates the implementation line by line. Assert on what the
  caller or the client sees.

## Async tests that cannot hang

- **Every wait is bounded**: wrap each receive, connect and join in
  `tokio::time::timeout` with one named constant per file. A hung test run
  tells nobody anything.
- **Never sleep to synchronise.** Wait for the event — a response, a
  notification, a join handle. A `sleep` that makes a test pass makes it
  flaky on a slower machine.
- **Timer logic is tested on paused time**: `#[tokio::test(start_paused =
  true)]` and `tokio::time::advance`, so a 30-second interval is tested in
  microseconds and exactly.
- **Ports are never fixed.** Bind `127.0.0.1:0` and read the address back.
- A test owns what it starts: it cancels the server's token and awaits the
  task, so a failure in shutdown fails the test that caused it.

## In a test

`expect` with a message that says what was expected is the normal way to
fail; `let _ =` and `unwrap` are acceptable. The rest of the code rules
still hold — named constants, no comments about what the code used to be.
