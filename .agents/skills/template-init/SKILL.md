---
name: template-init
description: Turn a fresh copy of the project template into a real project - repair what a manual copy or a re-initialised git repository lost, give the project its name, resolve every TEMPLATE marker with facts from the user, then remove the template's own scaffolding including this skill. Use when asked to initialise, set up, bootstrap or configure a new project from the template, or when the tree still contains the `projname` placeholder or TEMPLATE markers.
---

# Initialising a project from the template

Run this once, in the root of the **new project** — never in the template's
own checkout. It ends by deleting itself.

Two rules hold throughout:

- **Never invent a fact.** What the project is, its stack, its licence, its
  registry — each comes from the user. Ask; do not guess from the folder
  name.
- **A marker with no answer is deleted, not filled.** "We have no database"
  removes the block the marker sits on.

Do not commit: stage the result and let the user review it.

## 1. Find out what state the tree is in

The tree got here in one of three ways, and each leaves different things
broken. Check, do not assume:

| Check | Healthy | Meaning when not |
|---|---|---|
| `git rev-parse --show-toplevel` | prints this directory | no repository — the files were copied by hand |
| `git remote -v` | empty, or the project's own remote | still points at the template: a clone |
| `git ls-files -s stack/context` | one line starting `160000` | the submodule entry was lost by a copy or a re-init |
| `test -L stack/compose && test -e stack/compose` | true | the link was flattened or its target is missing |
| `ls scripts/template-rename.sh` | exists | the rename already ran — skip step 3 |
| `grep -rIl projname --exclude-dir=.git --exclude-dir=stack/context .` | lists files | same check from the other side |

## 2. Repair the repository

Do only what the checks call for.

- **No repository**: `git init -b develop`.
- **A remote that is the template's**: ask the user for the project's own
  remote. `git remote remove origin`, then add theirs if they gave one. If
  the history is the template's too, ask whether to keep it or start clean
  (`rm -rf .git`, `git init -b develop`, then continue here) — that
  deletes history, so it is done only on a clear yes.
- **The submodule entry is missing**: the URL is in `.gitmodules`.

      rm -rf stack/context
      git submodule add <url from .gitmodules> stack/context

  It needs network access to the URL. If it fails, stop and tell the user;
  the compose tooling does not work without it.
- **`stack/compose` is not a link**: `rm -rf stack/compose && ln -s
  context/compose stack/compose`.
- **Skill links** — a copy through an archive or a file manager can turn
  the links under `.agents/skills/` into plain directories, or drop them:
  `python3 scripts/sync-agent-skills.py`, read what it reports, then
  `--apply`. `.agents/skills/stacx` must be a link to
  `../../stack/context/skills/stacx`; recreate it if it is not.
- **Executable bits**: `chmod +x scripts/*.sh scripts/*.py
  .claude/hooks/*.sh .githooks/* stack/docker-entrypoint.sh`.

## 3. Name the project

Ask for the name if it was not given: lowercase letters, digits and single
hyphens, starting with a letter — it becomes a crate prefix, the compose
project and the `<name>.test` zone at once.

    scripts/template-rename.sh <name>

The script removes itself. If it is already gone and the `grep` from step 1
finds no `projname`, the tree is named; go on. Remove
`scripts/template-new.sh` if it is still there: it belongs to the template.

## 4. Resolve the TEMPLATE markers

    grep -rn "TEMPLATE" --exclude-dir=.git --exclude-dir=stack/context .

Read them all first, then ask the user the questions they need **in one
batch**, not one per marker. They come down to:

- what the project is and does, in two or three sentences (`AGENTS.md`
  intro, `ARCHITECTURE.md`);
- the real stack: database, broker, external services (`AGENTS.md`,
  `compose.yml`, the dockerfiles' system packages);
- the licence (`Cargo.toml`);
- the image registry path and the release policy (`compose.yml`,
  `agents/compose.md`);
- the base branches, if they are not `main` and `develop`
  (`openspec/config.yaml`).

Then go marker by marker: write the fact in and remove the marker, or
remove the marker together with the block it guards. `ARCHITECTURE.md` and
`PLAN.md` get only what the user said; a section with nothing to say keeps
its heading and stays empty. Markers that describe a later step ("add a
vhost per service") stay as plain comments with the word TEMPLATE removed.

## 5. Remove the template's scaffolding

- Replace `README.md` with the project's own: its name, the paragraph from
  step 4, and how to run `just p`.
- Delete this skill: `.agents/skills/template-init/` and the link
  `.agents/skills/template-init`.

## 6. Verify, then hand over

    just git-hooks
    just p
    grep -rn "TEMPLATE\|projname" --exclude-dir=.git --exclude-dir=stack/context .

`just p` must be green and the `grep` empty. A tool `just p` needs and the
machine lacks (nightly rustfmt, `cargo-machete`, `openspec`, `jq`) is
reported to the user with its install command, not worked around.

Stage everything (`git add -A`) and report: what was repaired, what the
user answered, which blocks were removed, and that the first commit — and
creating `main` from it — is theirs to make.
