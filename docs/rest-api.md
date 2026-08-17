# HTTP / REST services

The workspace convention for **every** machine-facing HTTP service.

<!-- TEMPLATE: name the services this applies to, and any exemptions — an
     HTML UI's pages and form-POST routes are the UI's private wire, not a
     contract, and a plain Prometheus `/metrics` endpoint needs no REST
     codegen. A machine-facing JSON API follows this. -->

## Spec-first, like tonic

The OpenAPI 3 document is the **source of truth**, the way a `.proto` is for
tonic: handlers are generated *from* the spec, not derived from code. This rules
out the code-first Rust crates (`utoipa` / `aide` / `apistos`) by design — there
the spec is an *output*, which is the opposite of what we want.

- **Framework:** `axum` (tokio/tower), shared across the workspace.
- **Source:** `spec/<service>.openapi.yaml`, hand-authored and version-controlled
  under the top-level `spec/` dir so generated clients can share it.
- **Server stubs:** [`openapi-generator`](https://openapi-generator.tech/docs/generators/rust-axum/)
  `rust-axum` template → an `Api` trait (one async method per operation), an axum
  router that decodes/validates path/query/body and dispatches, and serde models.
  The hand-written `impl Api` (business logic) lives beside the generated module.
- **Clients:** typed clients come from the same spec via
  [`progenitor`](https://github.com/oxidecomputer/progenitor) (pure-Rust,
  `build.rs`-friendly) — integration tests, internal callers, a future SDK.

## Generated code is committed

Stubs are checked in under `crates/<service>/src/generated/`, like ORM
entities. Consequences:

- `openapi-generator` is a Java tool; it runs via **Docker at a pinned version**,
  so no local JVM is needed and `cargo build` stays pure-Rust — the JVM toolchain
  lives only in dev/CI, never in a normal build.
- `just gen-api` regenerates; `just prepare` fails if regen leaves a diff
  (`git diff --exit-code`). The spec can never silently diverge from the
  committed stubs.
  <!-- TEMPLATE: neither recipe exists yet — both land with the first
       spec'd service. -->

## Why not code-first

`utoipa`/`aide`/`apistos` are the best-polished Rust OpenAPI crates, but they
*derive* the spec from annotated handlers — the spec follows the code. We want
the inverse (contract-first), so the spec leads and the code is generated.
There is no pure-Rust spec-first *server* generator at tonic's quality;
`rust-axum` is the mature option, and the JVM codegen step (dev/CI only) is the
accepted cost.
