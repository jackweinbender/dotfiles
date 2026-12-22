#!/usr/bin/env zsh
# agents — set up the ~/Code orchestration config from this dotfiles topic.
#
#   templates/root/  → COMPILED (copied) into ~/Code: AGENTS.md, CLAUDE.md,
#                      .claude/settings.json, arcs/ conventions. Build artifacts —
#                      edit templates/root/ and re-run; don't hand-edit the ~/Code copies.
#   skills/<name>/   → SYMLINKED live into ~/.claude/skills/ and ~/.agents/skills/ (user level,
#                      so sessions anywhere see them). Edit a SKILL.md and it's live
#                      immediately (still git-tracked here = change-controlled).
#                      skills/bin is on PATH (via zsh/lib/path.zsh), not linked here.
#   overlays         → any ~/.dotfiles-*/agents/skills/ (e.g. a private
#                      ~/.dotfiles-<name> repo) is linked the same way, after this topic's skills. A name
#                      already taken is skipped with a warning. Their bin/ is on PATH too.
#   permissions      → Bash(arc:*), Bash(memory:*) merged into ~/.claude/settings.json.
#
#   memory topics    → configures the .gitattributes filter that keeps the memory skill's
#                      synced topic list out of git, then syncs it.
#
# Idempotent. NOT touched: ~/Code/memory, ~/Code/github.com, live ~/Code/arcs/*.
# The arc template (templates/arc) is read straight from source by `arc create`.
#
# Run on a fresh machine via osx/bootstrap.zsh, or by hand:
#   zsh ~/.dotfiles/agents/bootstrap.zsh

DOTFILES="${DOTFILES:-$HOME/.dotfiles}"
_ROOT="$DOTFILES/agents/templates/root"
_SKILLS="$DOTFILES/agents/skills"
_CODE="$HOME/Code"

if [[ -f "$DOTFILES/zsh/lib/helpers.zsh" ]]; then
  source "$DOTFILES/zsh/lib/helpers.zsh"
else
  function info { print -- "==> $*"; }
  function success { print -- "==> $*"; }
  function warn { print -- "==> $*"; }
fi

# replace dest with a fresh copy of src
_copy() {
  local src="$1" dest="$2"
  mkdir -p "${dest:h}"
  rm -rf "$dest"
  cp -R "$src" "$dest"
}

info "Setting up ~/Code config from ${DOTFILES/#$HOME/~}/agents ..."

# 1. orchestration config — COMPILED (copied): templates/root → ~/Code
_copy "$_ROOT/AGENTS.md"             "$_CODE/AGENTS.md"             && success "compiled ~/Code/AGENTS.md"
_copy "$_ROOT/CLAUDE.md"             "$_CODE/CLAUDE.md"             && success "compiled ~/Code/CLAUDE.md"
_copy "$_ROOT/claude/settings.json"  "$_CODE/.claude/settings.json" && success "compiled ~/Code/.claude/settings.json"
_copy "$_ROOT/opencode.json"         "$_CODE/opencode.json"         && success "compiled ~/Code/opencode.json"
_copy "$_ROOT/arcs/AGENTS.md"  "$_CODE/arcs/AGENTS.md"  && success "compiled ~/Code/arcs/AGENTS.md"
_copy "$_ROOT/arcs/CLAUDE.md"  "$_CODE/arcs/CLAUDE.md"  && success "compiled ~/Code/arcs/CLAUDE.md"

# 2. skills — SYMLINKED live at USER level, so every session finds them wherever its
#    checkout lives (an arc, a Paseo worktree, anywhere): skills/<name>/ → each of
#      ~/.claude/skills/<name>   Claude Code (OpenCode reads it too)
#      ~/.agents/skills/<name>   Codex, OpenCode, other AGENTS-style tools
#    Other tools install their own skills in these folders (e.g. Paseo), so only our
#    symlinks (into ~/.dotfiles*/agents/skills) are pruned and relinked; a name already
#    taken by something else is skipped with a warning. This topic first, then overlays.
rm -rf "$_CODE/.claude/skills"   # the old project-level location; would duplicate in ~/Code sessions
for target in "$HOME/.claude/skills" "$HOME/.agents/skills"; do
  mkdir -p "$target"
  for l in "$target"/*(@N); do
    [[ "$(readlink "$l")" == "$HOME"/.dotfiles*/agents/skills/* ]] && rm "$l"
  done
  for root in "$_SKILLS" "$HOME"/.dotfiles-*/agents/skills(/N); do
    for d in "$root"/*(/N); do
      name=${d:t}
      [[ "$name" == bin ]] && continue
      if [[ -e "$target/$name" || -L "$target/$name" ]]; then
        warn "skipped ${d/#$HOME/~}: ${target/#$HOME/~}/$name already exists"
        continue
      fi
      ln -s "$d" "$target/$name"
    done
  done
  success "linked skills into ${target/#$HOME/~}"
done

# 2b. user-level permission for the skills' CLIs — merged into ~/.claude/settings.json (which
#     isn't ours: only missing entries are added; nothing else is touched).
_settings="$HOME/.claude/settings.json"
_allow='["Bash(arc:*)","Bash(memory:*)"]'
[[ -f "$_settings" ]] || print '{}' > "$_settings"
if _merged=$(jq --argjson add "$_allow" '.permissions.allow = ((.permissions.allow // []) as $a | $a + ($add - $a))' "$_settings"); then
  print -r -- "$_merged" > "$_settings" && success "allowed arc/memory in ~/.claude/settings.json"
else
  warn "couldn't merge permissions into ~/.claude/settings.json (invalid JSON?)"
fi

# 3. memory topics — the skill's `Topics —` line is synced from private ~/Code/memory/TOPICS.md;
#    the clean filter (see .gitattributes) commits a placeholder so the real list stays local.
if git -C "$DOTFILES" config filter.memory-topics.clean "sed -E 's/^([[:space:]]*Topics — ).*/\\1none yet (read INDEX.md)./'" &&
   git -C "$DOTFILES" config filter.memory-topics.smudge cat; then
  success "configured memory-topics git filter"
fi
"$_SKILLS/bin/memory" topics --sync >/dev/null 2>&1 && success "synced memory topics into the memory skill"
git -C "$DOTFILES" add -- agents/skills/memory/SKILL.md  # refresh the stat; the filter stages the placeholder

success "Done. Config compiled; skills linked live; CLIs on PATH (skills/bin via zsh/lib/path.zsh)."
info "Untouched: ~/Code/memory, github.com, live arcs."
