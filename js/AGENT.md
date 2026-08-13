# AGENT.md

Single entrypoint for any AI coding agent.

## Always do first

1) Read **AGENTS.md** and **CONVENTION.md**.
2) Check the local `tsconfig.json` or `tsconfig*.json`, shared configs in `packages/typescript-config/*.json`, and `biome.json` if relevant.
3) Don’t scan the whole repo; read only what you need.

## Output format

- Plan (3–7 bullets)
- Changes (file list + what changed)
- Verification (commands)
- Risks / follow-ups
