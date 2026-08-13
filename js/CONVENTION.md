# Code Convention

This convention describes organization rules that can be used across projects and stacks.

## 1) Repository Shapes

```text
├── apps/
│   ├── web/
│   │   ├── app/
│   │   ├── src/
│   │   └── public/
│   ├── admin/
│   └── api/
├── packages/
│   ├── app/
│   │   ├── components/
│   │   ├── features/
│   │   ├── hooks/
│   │   ├── types/
│   │   ├── utils/
│   │   └── provider/
│   ├── hooks/
│   ├── ui/
│   ├── lib/
│   ├── typescript-config/
│   ├── types/
│   └── utils/
├── tooling/
├── turbo.json
├── package.json
└── Dockerfile
```

Notes:
- In `apps/` live app-specific features, routing, providers, integrations.
- In `packages/` live reusable code with minimal knowledge about a specific app.

## 2) Layers and Boundaries

We use a pragmatic layering approach.

### Agnostic (portable) layers
- `ui` — UI primitives, no business/domain logic
- `lib` — self-contained modules, infrastructure abstractions, wrappers
- `types` — shared contracts and model types
- `hooks` — only if reusable across modules/apps (cross-component)

### Product-aware layers
- `components` — feature-level components (domain-aware), scenario composition
- `utils` — project/package specific helpers, may know domain model
- `app` — top-level composition, routing, providers, wiring

### Allowed dependency direction
- `ui` -> `ui`, `types`, `lib`
- `lib` -> `lib`, `types`
- `types` -> none (should not import runtime code)
- `hooks` (shared) -> `lib`, `types` (and optionally `ui` when strictly UI-related)
- `utils` -> `types`, `lib` (and app/component as needed, but avoid cycles)
- `components` -> `ui`, `hooks`, `utils`, `lib`, `types`
- `app` -> can import everything, but is NOT imported by lower layers

### Forbidden examples
- `ui -> components`
- `lib -> components`
- `packages/* -> apps/*`
- cycles anywhere

## 3) Public API & Barrels

- Each layer exports its public API via a root `index.ts`.
- Each component/module exports its public API via `index.ts`.
- Avoid deep imports that bypass intended public APIs, unless the target is explicitly `internal/`.

Example root index:
- `export * from './components'`
- `export * from './ui'`
- `export * from './utils'`
- `export * from './lib'`
- `export * from './hooks'`
- `export type * from './types'`

## 4) Naming

- Folders/files: **kebab-case** everywhere
- Exceptions: tool-specific filenames required by third-party tools (e.g. `vite.config.ts`, `next.config.js`)
- Tests:
  - Unit/Component: `__tests__/*.test.ts(x)` (adjacent to source)
  - Integration: `__tests__/*.int.test.ts` (adjacent to module)
  - E2E: `e2e/*.spec.ts` (project root)

## 5) Component/module folder structure

`components/<component-name>/` (kebab-case):
- `<component-name>.tsx` — entry implementation
- `<component-name>.types.ts` — public types
- `<component-name>.hooks.ts` — optional
- `<component-name>.context.tsx` — optional
- `<component-name>.constants.ts` — optional
- `internal/*` — internal implementation details (not exported)
- `index.ts` — public re-export

Dot-notation is allowed:
- `user-profile.types.ts`
- `user-profile.context.tsx`
- `user-profile.hooks.ts`

## 6) Hooks

- Cross-component/shared hooks go into `hooks/`.
- Component-scoped hooks live near their component in the same folder.

## 7) Utils vs Lib

- `utils/`: small project-specific helpers that know about domain types/constants.
- `lib/`: self-contained portable modules/wrappers; easy to reuse across projects.

If a util grows into a portable module, migrate it to `lib/` or a dedicated package.

## 8) TypeScript configuration

Base invariants:
- strict mode enabled
- ES2022 baseline
- bundler module resolution
- isolated modules
- no emit

Each app or package should own its local `tsconfig.json` as the entrypoint for that workspace.
Local configs extend shared bases from the dedicated workspace package `packages/typescript-config/`
via package subpaths like `@repo/typescript-config/nextjs.json` or `@repo/typescript-config/react-library.json`.

## 9) Compatibility baseline

Default baseline is ES2022. If the project defines additional target constraints (e.g. browserslist),
code must comply with those constraints. Use polyfills only when necessary and justified.
