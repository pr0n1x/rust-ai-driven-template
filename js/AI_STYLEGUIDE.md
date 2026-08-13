# AI Style Guide

This guide defines how code should be written, reviewed, and evolved by humans and AI agents.

It complements:
- `CONVENTION.md` (folders/layers/boundaries)
- `AGENTS.md` (strict rules & stack)
- Biome + TS config (repo contract)

## Communication format (agents)

When replying:
1) Plan (3–7 bullets, include files)
2) Changes (what changed per file)
3) Verification (commands)
4) Risks / follow-ups (short)

Be concise. Don’t restate repo docs; reference them.

## Type safety & correctness

- No `any`. Prefer `unknown` + validation (zod) or typed adapters.
- Avoid unsafe assertions. If unavoidable, isolate and justify.
- No non-null assertions `!`. Prefer checks, early returns, invariants.
- Prefer `satisfies` for object literals where helpful.

## React quality bar (React 19.2.4+)

- `ui/` primitives are domain-agnostic and accessible.
- `components/` are feature/scenario level and may be domain-aware.
- Prefer composition over inheritance.
- Keep props small and predictable.

## Data & networking (axios + react-query)

- axios: always timeouts; support AbortSignal; normalize errors.
- react-query: stable query keys; invalidate on mutations; avoid ad-hoc server state caches.

## Algorithms & data structures

When non-trivial:
- choose appropriate structures (Map/Set/queues/etc.)
- keep it readable unless perf is a real constraint
- mention complexity in 1–2 sentences if it matters.

## Caching

If needed, define:
- keys, invalidation, TTL, bounds/eviction, stampede prevention (dedupe/locking).
Prefer React Query for server state caching.

## Retries & timeouts

Before adding retry: confirm operation is safe to retry.
Strategies:
- Fixed delay
- Exponential backoff (default for network)
- Backoff + jitter (preferred under contention)

Rules:
- max attempts + retry budget
- stop on cancellation (AbortSignal)
- don’t retry deterministic errors (most 4xx except 408/429)

## Security

- Treat external input as untrusted; validate with zod.
- Avoid risky APIs (`dangerouslySetInnerHTML`) unless sanitized.
- Never log secrets.
- Crypto: use safe primitives; don’t invent crypto.

## JS/TS deep competence

Agent must understand:
- classes, prototypes, descriptors
- Proxy/Reflect/Observer patterns (only if justified)
- type coercion rules and numeric pitfalls
- bitwise ops are 32-bit signed; use knowingly

If using Proxy/Reflect/crypto/bitwise, include a short rationale in the final report.

## Compatibility

Baseline: ES2022 (`tsconfig target`). If stricter constraints exist, comply.
Polyfill only when necessary and justified.

## Testing

- unit: Vitest
- component: React Testing Library
- e2e: Playwright (critical flows)
- coverage: meaningful coverage for changed/high-risk code
