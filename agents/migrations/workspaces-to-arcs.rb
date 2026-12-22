#!/usr/bin/env ruby
# frozen_string_literal: true

# One-off: move ~/Code/workspaces/<name>/ to ~/Code/arcs/<name>/.
#
#   ruby workspaces-to-arcs.rb           # dry run: print what would happen
#   ruby workspaces-to-arcs.rb --apply   # do it
#
# Per workspace: skip it if a Paseo agent is live there; move the folder;
# WORKSPACE.md -> ARC.md with a `worktrees:` list built from .worktrees/;
# rewrite ~/Code/workspaces/ paths in its markdown; `git worktree repair` each
# worktree; replace template-owned files that match a past template version
# (others are reported, not touched). Stale Paseo workspaces on old paths are
# reported, not archived. Re-runnable: already-moved workspaces are skipped.

require "fileutils"
require "json"
require "yaml"
require "date"

APPLY    = ARGV.include?("--apply")
HOME     = Dir.home
OLD_ROOT = File.join(HOME, "Code/workspaces")
NEW_ROOT = File.join(HOME, "Code/arcs")
DOTFILES = File.join(HOME, ".dotfiles")
TEMPLATE = File.join(DOTFILES, "agents/templates/arc")
OWNED    = ["AGENTS.md", "CLAUDE.md", "opencode.json", ".claude/settings.json"].freeze
OLD_STUB = "_Filled in when the workspace is completed._"
NEW_STUB = "_Filled in when the arc is completed._"

def say(msg) = puts(msg)
def tilde(p) = p.sub(/\A#{Regexp.escape(HOME)}/, "~")

def git(dir, *args)
  out = IO.popen(["git", "-C", dir, *args], err: File::NULL, &:read).to_s.strip
  $?.success? ? out : nil
end

def origin_repo(dir)
  url = git(dir, "remote", "get-url", "origin").to_s
  path = url.sub(%r{\A[a-z+]+://[^/]+/}, "").sub(/\A[^@\s]+@[^:]+:/, "").delete_prefix("/").delete_suffix(".git")
  path.match?(%r{\A[\w.-]+/[\w.-]+\z}) ? path : nil
end

# Every version a template-owned file has ever had, under either template name.
def past_versions(rel)
  paths = ["agents/templates/workspace/#{rel}", "agents/templates/arc/#{rel}"]
  revs = IO.popen(["git", "-C", DOTFILES, "rev-list", "HEAD", "--", *paths], &:read).split
  revs.flat_map do |rev|
    paths.filter_map { |p| IO.popen(["git", "-C", DOTFILES, "show", "#{rev}:#{p}"], err: File::NULL, &:read).then { |o| $?.success? ? o : nil } }
  end.uniq
end
# Also match copies whose paths the markdown rewrite below already touched.
PAST = OWNED.to_h { |rel| v = past_versions(rel); [rel, (v + v.map { |t| t.gsub("Code/workspaces/", "Code/arcs/") }).uniq] }

def paseo(*args)
  out = IO.popen(["paseo", *args, "--json"], err: File::NULL, &:read)
  $?.success? ? JSON.parse(out) : []
rescue Errno::ENOENT, JSON::ParserError
  []
end
AGENTS     = paseo("ls", "--global")
WORKSPACES = paseo("workspace", "ls")

def under?(path, dir)
  p = File.expand_path(path.to_s)
  p == dir || p.start_with?("#{dir}/")
end

# The same substitution the dotfiles rename used, for customized template files.
def rename_terms(text)
  text.gsub("WORKSPACE.md", "ARC.md").gsub("Workspaces", "Arcs").gsub("workspaces", "arcs")
      .gsub("Workspace", "Arc").gsub("workspace", "arc").gsub(/\b([Aa]) arc/, '\\1n arc')
end

def arc_md(text, worktrees)
  text = text.sub(OLD_STUB, NEW_STUB).gsub("Code/workspaces/", "Code/arcs/")
  m = text.match(/\A---\s*\n(.*?)\n?^---\s*$\n?/m)
  data = m ? (YAML.safe_load(m[1], permitted_classes: [Date, Time]) || {}) : {}
  body = m ? m.post_match : text
  data["worktrees"] = worktrees
  "#{data.to_yaml.sub(/\A---\s*\n/, "---\n")}---\n#{body}"
end

abort "No #{OLD_ROOT}; nothing to migrate." unless Dir.exist?(OLD_ROOT)
say(APPLY ? "Applying migration" : "Dry run (pass --apply to migrate)")
FileUtils.mkdir_p(NEW_ROOT) if APPLY

skipped = []
names = Dir.children(OLD_ROOT).select { |n| File.directory?(File.join(OLD_ROOT, n)) && !n.start_with?(".") }.sort
names.each do |name|
  old = File.join(OLD_ROOT, name)
  dest = File.join(NEW_ROOT, name)
  say "\n== #{name}"

  live = AGENTS.select { |a| a["status"] != "closed" && under?(a["cwd"], old) }
  unless live.empty?
    say "  SKIP: live Paseo agent(s) in #{tilde(old)} — rerun once they close"
    skipped << name
    next
  end
  if File.exist?(dest)
    say "  SKIP: #{tilde(dest)} already exists"
    skipped << name
    next
  end

  worktrees = Dir.glob(File.join(old, ".worktrees", "*", "*")).select { |d| File.directory?(d) }.sort
  broken, worktrees = worktrees.partition { |wt| git(wt, "rev-parse", "--show-toplevel") != File.realpath(wt) }
  broken.each { |wt| say "  NOT A CHECKOUT: #{wt.delete_prefix("#{old}/")} (moved as-is, not listed)" }
  records = worktrees.map do |wt|
    moved = File.join(dest, wt.delete_prefix("#{old}/"))
    { "path" => tilde(moved), "repo" => origin_repo(wt), "branch" => git(wt, "rev-parse", "--abbrev-ref", "HEAD") }.compact
  end

  say "  move #{tilde(old)} -> #{tilde(dest)}"
  records.each { |r| say "  worktree: #{r["path"]} (#{r["repo"]} @ #{r["branch"]})" }
  FileUtils.mv(old, dest) if APPLY
  base = APPLY ? dest : old

  ws_md = File.join(base, "WORKSPACE.md")
  if File.exist?(ws_md)
    say "  WORKSPACE.md -> ARC.md (+ #{records.size} worktree record(s))"
    if APPLY
      File.write(File.join(base, "ARC.md"), arc_md(File.read(ws_md), records))
      FileUtils.rm(ws_md)
    end
  else
    say "  no WORKSPACE.md: stamping ARC.md from the template"
    File.write(File.join(base, "ARC.md"), arc_md(File.read(File.join(TEMPLATE, "ARC.md")), records)) if APPLY
  end

  Dir.glob(File.join(base, "**", "*.md")).reject { |p| p.include?("/.worktrees/") || p.end_with?("/ARC.md", "/WORKSPACE.md") }.each do |p|
    text = File.read(p)
    next unless text.include?("Code/workspaces/")
    say "  rewrite paths in #{p.delete_prefix("#{base}/")}"
    File.write(p, text.gsub("Code/workspaces/", "Code/arcs/")) if APPLY
  end

  OWNED.each do |rel|
    cur = File.join(base, rel)
    if !File.exist?(cur)
      say "  stamp #{rel}"
    elsif PAST[rel].include?(File.read(cur))
      say "  refresh #{rel} (a past template version)"
    else
      say "  KEEP #{rel}: customized; renaming workspace -> arc in place (review against #{tilde(File.join(TEMPLATE, rel))})"
      File.write(cur, rename_terms(File.read(cur))) if APPLY
      next
    end
    next unless APPLY
    FileUtils.mkdir_p(File.dirname(cur))
    FileUtils.cp(File.join(TEMPLATE, rel), cur)
  end

  next unless APPLY
  Dir.glob(File.join(dest, ".worktrees", "*", "*")).select { |d| File.directory?(d) }.each do |wt|
    ok = system("git", "-C", wt, "worktree", "repair", out: File::NULL, err: File::NULL)
    say "  #{ok ? "repaired" : "REPAIR FAILED:"} #{tilde(wt)}"
    # `worktree repair` skips submodules: their relative core.worktree still
    # names ../workspaces/ (same depth as ../arcs/, so a substitution suffices).
    gd = git(wt, "rev-parse", "--absolute-git-dir")
    Dir.glob(File.join(gd.to_s, "modules", "**", "config")).select { |c| File.file?(c) }.each do |c|
      w = IO.popen(["git", "config", "-f", c, "core.worktree"], err: File::NULL, &:read).strip
      next unless w.include?("../workspaces/")
      system("git", "config", "-f", c, "core.worktree", w.sub("../workspaces/", "../arcs/"))
      say "  fixed submodule core.worktree in #{tilde(c)}"
    end if gd
  end
end

stale = WORKSPACES.select { |w| under?(w["cwd"], OLD_ROOT) }
unless stale.empty?
  say "\nPaseo workspaces still on old paths (archive in Paseo when convenient):"
  stale.each { |w| say "  #{w["workspaceId"]}  #{tilde(w["cwd"])}" }
end

leftovers = Dir.exist?(OLD_ROOT) ? Dir.children(OLD_ROOT) - names.reject { |n| skipped.include?(n) } : []
if APPLY && (leftovers - %w[AGENTS.md CLAUDE.md .DS_Store]).empty?
  FileUtils.rm_rf(OLD_ROOT)
  say "\nRemoved #{tilde(OLD_ROOT)}. Run agents_init to compile ~/Code/arcs/{AGENTS,CLAUDE}.md and relink skills."
elsif APPLY
  say "\nKept #{tilde(OLD_ROOT)}: #{(leftovers - %w[AGENTS.md CLAUDE.md]).join(", ")}"
end
