# Arcs

Conventions for work happening inside any arc under `~/Code/arcs/<name>/`.

## Edit in worktrees

All edits happen inside one of the arc's worktrees — listed in `ARC.md`'s frontmatter `worktrees:`, or under `.worktrees/<org>/<repo>-<branchslug>/` (the branch name with `/` replaced by `-`, so multiple branches of one repo can coexist). A worktree made elsewhere (e.g. by Paseo) joins with `arc attach`. Never edit the clone under `~/Code/github.com/<org>/<repo>/`.

## Keep ARC.md current

`ARC.md` has two kinds of content. `## Log` is a running, append-only history — append decisions, dead ends, links as work progresses; only the `arc` skill's `snapshot` procedure may compact old entries (for brevity, never to change what happened). `## Notes` and `## Status` must always reflect the *current* state of the work — edit stale claims away in place rather than leaving both old and corrected versions. On completion the whole file is distilled and archived to `~/Code/memory/log/`.

## TODOs (optional)

An arc may optionally have its own `TODOS.md` for followups scoped to this work — same three sections as the global file (`END OF DAY`, `Active followups`, `TODO`). It is **not** in the template; create one ad-hoc when needed. Cross-cutting items go in `~/Code/TODOS.md` instead. On `arc complete`, if a `TODOS.md` exists with open items, they're rolled up or explicitly discarded before tear-down — they don't survive the arc.

## Lifecycle

Use the `arc` skill / `arc` CLI (on `PATH`) for create / open / status / complete / destroy. Don't reinvent these in ad-hoc shell.

## Memory

Durable, reusable knowledge lives in the shared memory store at `~/Code/memory/knowledge/` — scan its `INDEX.md` to recall, or `memory add` to record (see the `## Memory` contract in each arc's own `AGENTS.md`, seeded from the template). The store is knowledge only: task-scoped notes go in `ARC.md`, not the store.
