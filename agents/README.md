# agents

The `~/Code` agent-orchestration system, managed as a dotfiles topic.

`~/Code` is a session launcher: git clones under `github.com/`, task folders in `arcs/`, a private `memory/` store. Two concerns make it work, with two materialization modes:

```
agents/
├── bootstrap.zsh     sets up ~/Code: compiles templates/root, symlinks skills
├── README.md
├── skills/           live capabilities (symlinked docs + PATH bin)
│   ├── bin/          → PATH ($DOTFILES/agents/skills/bin): memory, arc
│   ├── memory/       SKILL.md → symlinked to ~/.claude/skills/memory/ (+ ~/.agents/skills/)
│   └── arc/          SKILL.md → symlinked to ~/.claude/skills/arc/ (+ ~/.agents/skills/)
└── templates/        pure-copy resources
    ├── root/         → compiled into ~/Code (AGENTS.md, CLAUDE.md, .claude/settings.json, arcs/)
    └── arc/          → stamped per `arc create`
```

- **`skills/` — live.** A capability is a recipe (`SKILL.md`) + its primitive (a CLI in `bin/`). `bootstrap.zsh` **symlinks** each `skills/<name>/` into the user-level `~/.claude/skills/` and `~/.agents/skills/` (so sessions anywhere — arcs, Paseo worktrees — see them; other tools' skills there are left alone), adds `Bash(arc:*)`/`Bash(memory:*)` to `~/.claude/settings.json`, and `skills/bin/` is on `PATH`. Edit a skill and it's live immediately — change control comes from git-tracking it here. Per-skill `recipes/` scripts can sit alongside a `SKILL.md` later.
- **`templates/` — copied.** `root/` is **compiled** into `~/Code` by `bootstrap.zsh` (build artifacts — edit the source, recompile; don't edit the `~/Code` copies). `arc/` is **stamped** into each new `~/Code/arcs/<name>/` by `arc create`, read straight from here.

**Setup:** chained from `osx/bootstrap.zsh`, or run `zsh ~/.dotfiles/agents/bootstrap.zsh`. Idempotent. After editing anything here, run `agents_init` (defined in `zsh/lib/_.zsh`) to recompile `~/Code` config and relink skills.

**Overlays (private skills).** Any `~/.dotfiles-*/` repo with the same `agents/skills/` layout is merged in: `bootstrap.zsh` links its `skills/<name>/` into the same user-level folders after this topic's own (name clashes are skipped with a warning), and `zsh/lib/path.zsh` appends its `skills/bin/` (and a top-level `bin/`) to `PATH`. Use it for skills and scripts that shouldn't live in this public repo, e.g. work tooling. Clone it to `~/.dotfiles-<name>` and run `agents_init`.

**Not managed here (private / separate):** the `~/Code/memory/` store (its own repo) and the `~/Code/github.com/` clones.
