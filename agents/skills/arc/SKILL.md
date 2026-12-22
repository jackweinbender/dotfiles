---
name: arc
description: Operations on arcs — the task-level unit under ~/Code/arcs/ that owns a task's ARC.md, plans, and brief, and lists the worktrees the task spans. create, open, current (which arc this session belongs to), attach/detach a worktree, status, list, snapshot (mid-flight ARC.md compaction for a clean handoff, no teardown), complete (distill ARC.md, review loose artifacts into publish/archive/drop, retro the environment for defects worth fixing, archive to memory/log, remove the worktrees), and destroy (force-remove with no archive). Use when the user asks to scaffold, switch into, inspect, link a worktree to, compact, wrap up, or abandon an arc.
---

# arc

An **arc** is one task. It lives at `~/Code/arcs/<name>/`: an `AGENTS.md`, an `ARC.md` (notes, status, log, and the list of worktrees the task spans), plus whatever the task produces (`BRIEF.md`, `plans/`). See `~/Code/AGENTS.md` for the broader convention.

Three terms, kept distinct:

- **arc** — the task and its folder. One arc spans any number of repos and worktrees.
- **worktree** — a git checkout where code is edited. It can live anywhere: under the arc's `.worktrees/`, in Paseo's worktree store, or elsewhere. Location doesn't matter; being listed in `ARC.md` does.
- **workspace** — Paseo's term only: one directory (an arc folder or one worktree) with its agents. The `arc` CLI works with or without Paseo.

**The worktree list.** `ARC.md`'s YAML frontmatter carries `worktrees:` — one entry per checkout (`path`, `repo`, `branch`). The CLI owns that key; `attach`/`detach` edit it, and everything else in `ARC.md` is left alone. Worktrees under the arc's own `.worktrees/` count even when unlisted.

**Worktrees the CLI's callers create** go at `~/Code/arcs/<name>/.worktrees/<org>/<repo>-<branchslug>/` — `<branchslug>` is the branch name with `/` replaced by `-` (the branch keeps its real name), so several branches of one repo coexist and a slashed branch doesn't nest a directory. A worktree created anywhere else (e.g. by Paseo) joins the arc with `arc attach`.

All arc lifecycle operations go through the `arc` CLI (on your `PATH`). **Whenever a step can be done procedurally, prefer the CLI over ad-hoc shell.**

## When to use

Invoke when the user asks to:
- create a new arc (e.g. "make a scratch arc", "new arc for X")
- open or switch into an arc ("jump into X", "open the X window")
- find out which arc this session belongs to, or link a worktree to an arc ("add this worktree to X")
- inspect an arc's state ("what's in X?", "is X clean?")
- complete an arc ("close out X", "wrap up X")
- snapshot an arc mid-flight ("compact this arc", "clean this up so I can hand it off", "snapshot my work")
- destroy an arc ("nuke X", "trash X", "force-delete X" — for throwaways with no work worth archiving)
- list arcs ("what arcs do I have?")

Do **not** invoke for:
- edits inside an existing arc — that's just regular file editing
- changes to the arc template — edit it in `~/.dotfiles/agents/templates/arc/`

## Resolving the arc (for other skills)

Skills that need an arc (`plan`, `improve`, `brief`, `execute`) resolve it the same way:

1. Run `arc current`. Exit 0 → use the arc it names (JSON when piped: `name`, `path`, `arc_md`, `worktree`).
2. Exit 3 (not in an arc) → **ask the user**, offering: add this checkout to an existing arc (`arc attach --name <x>`; suggest arcs that already list the same repo), or start a new one (`arc create --name <suggested-slug>`, then `arc attach` when the session is in a checkout). Create nothing until they choose.

## CLI

```
arc <command> [options]
```

The `arc` CLI is on `PATH` and permitted via `Bash(arc:*)` in `~/Code/.claude/settings.json`, so it runs without an approval prompt. Exit codes: 0 ok, 2 usage, 3 not found, 1 anything else.

### Commands

#### `create --name <name> [--open --editor <cmd|paseo> [--prompt <text>]]` (alias: `new`)

Copy the arc template (`~/.dotfiles/agents/templates/arc/`) to `~/Code/arcs/<name>/`. With `--open`, also open it — `--editor` is then required, exactly as for `open` below.

```bash
arc new --name <name> --open --editor claude
# seeded launch (e.g. from the `brief` skill), in Paseo:
arc create --name <name> --open --editor paseo \
  --prompt "Read ./BRIEF.md and follow it; invoke the plan skill to produce the plan set."
```

Fails if `<name>` already exists, the template is missing, or the name contains characters outside `[A-Za-z0-9._-]`.

#### `open --name <name> --editor <cmd|paseo> [--worktree <path>] [--prompt <text>]`

Open a session in the arc folder, or with `--worktree` in one of the arc's worktrees. `--editor` is **always required** — the CLI never infers it from the session you're calling from. Two kinds of value:

- **A command** (`claude`, `opencode`, `vim`, …) opens a tmux window running it (named `<name>`, or `<name>-<worktree dir>`). An existing window is just re-selected. A fresh window gets the editor on top and a shell below.
- **`paseo`** launches one agent through the Paseo daemon, in the Paseo workspace for that directory (registered with local isolation if none exists), using the `Architect` agent profile from `~/.paseo/config.json`. If that directory already has a live agent, nothing is launched.

`--prompt` seeds a **fresh** session (an existing window or live agent can't be re-seeded). The CLI prefixes every seed with a line naming the arc and its `ARC.md` path, so a session in a worktree outside the arc folder knows which arc it serves. Without `--prompt`, a Paseo agent gets "read `ARC.md` and wait for instructions"; a tmux session starts unseeded.

```bash
arc open --name <name> --editor claude
arc open --name <name> --editor paseo --prompt "Read ./BRIEF.md and follow it."
arc open --name <name> --editor paseo --worktree ~/.paseo/worktrees/abc/web --prompt "Implement plans/002."
```

When you start a session in an arc's worktree some other way (Paseo MCP `create_agent`, a subagent), put the same pointer in its first prompt: "You're working in arc `<name>`; its notes, status, and plans are in `~/Code/arcs/<name>/ARC.md`."

#### `current [--path <dir>]`

Print the arc `<dir>` (default: cwd) belongs to: the arc whose folder contains it, else the arc whose `ARC.md` lists the git checkout containing it. Human-readable on a TTY, JSON when piped. Exits 3 when the directory belongs to no arc.

#### `attach --name <name> [--path <dir>]` / `detach --name <name> [--path <dir>]`

`attach` records the git checkout containing `<dir>` (default: cwd) in the arc's `ARC.md`, with its repo and current branch. Idempotent. Refuses if another arc already lists that checkout — a worktree belongs to one arc. `detach` drops the entry and touches nothing on disk.

#### `status --name <name>`

Print ARC.md state (`missing` / `empty` / `stub` / `populated`), loose files, and for each worktree: path, repo, branch, upstream, and state flags (`dirty`, ahead/behind, `no upstream`, `N on no remote`, `main checkout`, `unlisted`, `missing`). Use this **before** `complete`, instead of ad-hoc `git status` / `git log` calls.

#### `list`

Print all arcs with worktree counts, ARC.md state, and a `READY` column indicating whether `complete` would succeed.

#### `complete --name <name> [--dry-run] [--keep <path>]... [--discard-loose] [--allow-unpushed]`

Finish an arc: remove every one of its worktrees, archive `ARC.md` into the memory log, delete the arc folder, and close its session surfaces (tmux window, Paseo workspace on the folder — each skipped when absent).

Each worktree is removed the way it was made: if Paseo has a workspace on it, through `paseo workspace archive`; otherwise `git worktree remove --force` (`--force` because plain removal refuses worktrees with initialized submodules). A repo's **main checkout** is never removed — only dropped from the arc. A listed path that no longer exists is skipped. Branches survive.

**This command is destructive.** `--dry-run` previews it, flagging every worktree that would block.

The CLI refuses to run if:
- The arc doesn't exist, `ARC.md` is missing, or its `## Summary` is empty or still the template stub.
- Any worktree it would remove has uncommitted changes.
- Any worktree it would remove has commits on no remote — unless `--allow-unpushed`. A squash-merged branch whose remote was deleted also shows up here, so check (e.g. `gh pr list --head <branch> --state merged`) and **confirm with the user** before passing the flag.
- The destination log file (`~/Code/memory/log/YYYY-MM-DD-<name>.md`) already exists.
- Any **loose file** would be deleted unaccounted for. Loose files are top-level entries the template didn't create; `status` lists them. Each must be archived whole with `--keep <path>`, or `--discard-loose` passed to allow deleting the rest.
- A `--keep` path is outside the arc, missing, or is `ARC.md` / `.worktrees`; or the archive folder already exists.

`--keep <path>` (repeatable, arc-relative) moves that path to `~/Code/archive/YYYY-MM-DD-<name>/<path>` — outside the git-tracked memory store, so it may hold user data — and appends an `## Artifacts` section listing it to the archived log.

#### `destroy --name <name> [--dry-run]`

Force-remove an arc with **no archive and no AI flow**: force-removes its worktrees (discarding uncommitted changes; main checkouts are left in place), `rm -rf`s the arc folder, closes the tmux window, and archives Paseo workspaces. Branches are preserved. Refuses only if the arc doesn't exist.

Use this for throwaways — debug spikes, experiments, mistakes. For arcs with real work, use `complete`.

## The `complete` flow

The CLI handles all mechanical work. Steps 2–6 require AI judgment and must be done **before** running `complete`.

### 1. Run `arc complete --name <name> --dry-run` to confirm preflight state

Use the CLI output, not ad-hoc git commands. Every worktree it lists will be removed. For any flagged with commits on no remote, find out whether its work landed (merged PR, squash-merge) and get the user's go-ahead before step 7 passes `--allow-unpushed`. Dirty worktrees must be committed or cleaned first — the CLI won't remove them.

### 2. Distill `ARC.md`'s `## Summary` section

Read `~/Code/arcs/<name>/ARC.md` and rewrite the `## Summary` section so a reader who never saw this arc can understand what was done and why: goal, key decisions, what shipped, anything notable left undone. The `## Log` section stays as-is. If the running log is empty, reconstruct from commit messages — and say so in the Summary (`_(reconstructed from commits)_` or similar).

The CLI will refuse to complete if Summary is empty or still the stub, so this step is enforced.

### 3. Handle arc TODOs (if a `TODOS.md` exists)

Arc `TODOS.md` is optional — it's not in the template and only exists if created ad-hoc. If `~/Code/arcs/<name>/TODOS.md` is present with open items in any of `END OF DAY`, `Active followups`, or `TODO`, surface them to the user and ask what to do. The likely default is to roll them up into the matching sections of `~/Code/TODOS.md`, but the user may say to drop specific items or skip the rollup entirely. Resolve every open item before running `complete` — the arc `TODOS.md` is deleted with the arc, so anything not migrated is lost.

### 4. Review loose artifacts

`complete` deletes everything except `ARC.md`, so anything else the work produced — queries, scripts, research docs, result files, generated configs — needs a decision first. Take the **Loose files** line from `arc status`, look inside each entry, and propose one outcome per entry (split a directory when its parts deserve different outcomes):

- **Publish** — finished, shareable material moves to where others will find it: a repo (via a worktree and PR), Notion, or a team doc. Do the move, then the entry can be dropped.
- **Archive** — raw or sensitive outputs, and anything worth re-reading but not worth publishing, go to `~/Code/archive/` via `--keep <path>`. Use this, never the memory store, for anything carrying user IDs, revenue, credentials-adjacent data, or customer content.
- **Drop** — scratch and anything cheaply regenerable.

Also flag any entry whose content looks like **unfinished work** (an in-progress line in `## Status` that points at it, files newer than the last Log entry): that is a reason to stop and ask whether the arc should be completed at all.

Present the proposals as a short table (entry, outcome, why) and **wait for approval.** Then carry out the publishes and pass the approved `--keep` paths (plus `--discard-loose` if anything is dropped) to `complete` in the last step.

### 5. Propose durable-knowledge candidates and record them

Re-read the distilled ARC.md and identify anything that should outlive the arc — procedures, design decisions with lasting force, gotchas, conventions, references. **Propose** each to the user as a candidate memory note (a `--slug`, a `--type`, and a one-line `--summary`). **Wait for explicit approval.** If there's nothing durable, say so and skip.

On approval, record each through the `memory` skill — `memory add --slug … --type … --tags … --title … --summary …` — then fill in the body from the ARC.md detail and commit in `memory/`. This closes the episodic→knowledge loop: the archived log captures *what happened*; the memory note captures the *durable lesson*. Let `memory add` own the frontmatter and `INDEX.md` — don't hand-write into the store. (The completed-work log itself is moved to `~/Code/memory/log/` by the CLI in the next step — don't write there yourself.)

### 6. Retro — what the environment cost this run

Step 5 harvests durable *knowledge*. This step harvests **environment defects**:
the things about the agent's surroundings that made this run slower, wronger, or
more expensive than it needed to be. The output is proposed edits to skills,
`AGENTS.md`, or the repo's checks — never memory notes.

Re-read the `## Log` for friction, and look specifically for:

- **Navigation** — how long did it take to find the right file? Was there a
  hidden dependency between files nothing pointed at? *Fires when the log shows
  a long hunt for one piece of information.*
- **Automated checks** — could a linter, type check, test, or schema validation
  have caught a mistake that a human or a review round caught instead? *Fires on
  any mistake a machine could have named.*
- **Reviewer rules** — should `execute`'s Standards axis carry a new rule, or a
  clarified one? *Fires when review missed something, or flagged something it
  should not have.*
- **Steering files** — is an instruction in an `AGENTS.md` doing work that a
  coding standard or an automated check should do instead? *Fires when an
  `AGENTS.md` is growing.*
- **Tool economy** — which tool calls were expensive for what they returned? Is
  a CLI or MCP server token-inefficient in a way a wrapper could fix? *Fires
  after an expensive call.*
- **No-ops** — an instruction in a skill or steering file that the model already
  obeys by default. Grade it against the test in
  `~/Code/memory/knowledge/writing-for-agents.md`. *Fires when a steering file
  is large.*
- **Information access** — was a crucial fact simply unreachable? A log stream
  not teed, a dashboard without read access, an env var never surfaced. *Fires
  when the agent had to guess at something observable.*

Present the candidates ordered by severity, each naming the **fix and its home**
— a skill edit, an `AGENTS.md` line, a new check, a wrapper in `skills/bin/`, or
an access request. **Wait for approval before editing anything.** Nothing found
is a normal and good outcome; say so and move on.

Route by where the cost lands. Implementation carries the most **context
pressure** — it explores, writes, and debugs — while review receives a diff and
carries the least. So a new *standard* belongs on the review axis, not in the
implementer's prompt; only a rule the implementer must hold *while writing*
earns a place in `AGENTS.md`.

### 7. Run `arc complete --name <name>` (or `--dry-run` first)

```bash
arc complete --name <name> --keep <path> [--keep <path>]... [--discard-loose] [--allow-unpushed]
```

Report the per-worktree outcomes (removed, archived via Paseo, main checkout left in place) and archived artifacts back to the user.

## Snapshotting an arc (mid-flight hygiene)

`snapshot` is **not a CLI command** — it's a procedure you perform directly on `ARC.md` with Read/Edit, the same way `complete`'s Summary-distillation step is AI judgment rather than code. Once backups and previews are off the table (see below), there is no deterministic work left to delegate to the CLI, so this stays entirely in this document.

Use it when an arc's `ARC.md` has grown cluttered with churn — reversed decisions, corrected facts, dead ends — and you want the *next* session (yours after a restart, or a different agent) to pick up from a small, current document instead of re-deriving state from a long history. Unlike `complete`, `snapshot` doesn't end the arc, touch worktrees, or open/close any session — it only rewrites `ARC.md`.

**This operation is irreversible.** There is no backup and no dry-run — read carefully before you save. Both were considered and deliberately rejected: arc directories aren't git-tracked, and the goal was to keep this simple rather than build undo machinery.

### Precondition

`arc status --name <name>` should report `ARC.md` as `populated`. If it's `empty` or `stub`, there's nothing to snapshot.

### 1. Compact `## Log`

`## Log` carries a marker comment (seeded by the template: `<!-- snapshot marker: entries above this line are archived (compacted); entries below are since the last snapshot -->`). Entries **below** the marker are since the last snapshot — full, verbatim, as written during work. Entries **above** it are the archive — already one terse line each, in original order.

- Rewrite every entry currently below the marker into a single terse line each (the fingerprint of what happened, not the full reasoning), preserving relative order.
- Append those lines, in order, to the end of the archive block, above the marker.
- Move the marker to the end of `## Log` — nothing is "since the last snapshot" again until new entries land after it.
- Leave lines already above the marker untouched. This is a one-time demotion per entry (full → terse), not progressive re-compaction on every run — that's enough to make older entries read shorter than newer ones without tracking how many times each line has been compacted.

### 2. Refresh `## Notes` and `## Status`

These sections should always read as the current state of understanding, not a history of how you got there.

- Read the whole section. Delete anything superseded, reversed, or corrected — don't mark it "superseded" and leave it sitting next to the correction; only the true version should remain.
- If a reversal is worth remembering for provenance (e.g. "tried X, reverted because Y"), that belongs as a compacted `## Log` line, not as leftover prose here.
- Normalize `## Status` to a flat done/in-progress/todo list — no narrative.

### 3. Stop

Don't open a new session, touch tmux, or touch worktrees. Starting a fresh session on the compacted arc is a separate, already-existing step: `arc open --name <name>`.

### When your own context is the problem

Default to doing this yourself, inline, in the session that just did the work — you have the freshest read on what's actually superseded, and a fresh subagent would only have to re-derive that same judgment cold from the same messy document. But if your own context is already too degraded to trust that judgment — the reason you're bailing in the first place — dispatch a fresh subagent to read `ARC.md` cold and perform the same two steps instead.

## Adding new commands

New subcommands are added to the `arc` CLI (Ruby, stdlib only — no gems). Document each under `### Commands` above and reflect any new flow in the front-matter `description` so the skill stays discoverable.

The permission `Bash(arc:*)` covers the CLI, so new subcommands don't need additional permission entries.

**Rule of thumb when extending:** anything that's deterministic and procedural belongs in the CLI. Reserve SKILL.md prose for steps that genuinely need AI judgment (summarization, semantic filtering, asking the user).
