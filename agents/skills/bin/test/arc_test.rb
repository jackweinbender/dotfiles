# frozen_string_literal: true

# Run: ruby ~/.dotfiles/agents/skills/bin/test/arc_test.rb
require "minitest/autorun"
require "tmpdir"
require "fileutils"
require "json"

ROOT = File.realpath(Dir.mktmpdir("arc-test"))
ENV["ARC_PASEO_CONFIG"] = File.join(ROOT, "config.json")
ENV["ARC_PASEO_BIN"] = File.join(ROOT, "no-paseo") # Paseo absent: archives are no-ops
ENV["ARC_ARCS_DIR"] = File.join(ROOT, "arcs")
ENV["ARC_MEMORY_LOG_DIR"] = File.join(ROOT, "log")
ENV["ARC_ARCHIVE_DIR"] = File.join(ROOT, "archive")
ENV["GIT_CONFIG_GLOBAL"] = File.join(ROOT, "gitconfig")
File.write(ENV["GIT_CONFIG_GLOBAL"], "[user]\n  name = t\n  email = t@example.com\n[init]\n  defaultBranch = main\n")
load File.expand_path("../arc", __dir__)
Minitest.after_run { FileUtils.rm_rf(ROOT) }

class EditorTest < Minitest::Test
  def test_resolve_requires_an_explicit_editor
    assert_raises(Arc::UsageError) { Arc::Editor.resolve(nil) }
    assert_raises(Arc::UsageError) { Arc::Editor.resolve("  ") }
  end

  def test_resolve_never_infers_from_the_calling_session
    ENV["CLAUDECODE"] = "1"
    assert_raises(Arc::UsageError) { Arc::Editor.resolve(nil) }
  ensure
    ENV.delete("CLAUDECODE")
  end

  def test_resolve_returns_the_explicit_value
    assert_equal "claude", Arc::Editor.resolve(" claude ")
  end

  def test_paseo_is_recognised_by_command_name
    assert Arc::Editor.paseo?("paseo")
    refute Arc::Editor.paseo?("claude")
    refute Arc::Editor.paseo?("opencode --prompt x")
  end

  def test_command_seeds_per_tool
    assert_equal "claude", Arc::Editor.command("claude")
    assert_equal "claude Read\\ it", Arc::Editor.command("claude", "Read it")
    assert_equal "opencode --prompt Read\\ it", Arc::Editor.command("opencode", "Read it")
  end
end

class PaseoTest < Minitest::Test
  def write_config(profiles)
    File.write(Arc::Paseo::CONFIG_PATH, JSON.dump({ "daemon" => { "agentProfiles" => profiles } }))
  end

  def test_profile_is_read_by_name
    write_config([{ "name" => "Architect", "provider" => "claude", "model" => "m", "modeId" => "auto", "thinkingOptionId" => "high" }])
    assert_equal "m", Arc::Paseo.profile["model"]
  end

  def test_missing_profile_is_an_error
    write_config([{ "name" => "Other" }])
    assert_raises(Arc::Error) { Arc::Paseo.profile }
  end

  def test_missing_config_is_an_error
    FileUtils.rm_f(Arc::Paseo::CONFIG_PATH)
    assert_raises(Arc::Error) { Arc::Paseo.profile }
  end

  def test_run_flags_materialize_the_profile
    flags = Arc::Paseo.run_flags("provider" => "claude", "model" => "m", "modeId" => "auto", "thinkingOptionId" => "high")
    assert_equal %w[--provider claude/m --mode auto --thinking high], flags
  end

  def test_run_flags_omit_absent_values
    assert_equal %w[--provider claude], Arc::Paseo.run_flags("provider" => "claude")
  end
end

class FrontmatterTest < Minitest::Test
  def test_round_trips_data_and_body
    text = "---\nmetadata:\n  description: x\nworktrees: []\n---\n# Notes\n\nbody\n"
    data, body = Arc::Frontmatter.split(text)
    assert_equal({ "metadata" => { "description" => "x" }, "worktrees" => [] }, data)
    assert_equal "# Notes\n\nbody\n", body
    assert_equal [data, body], Arc::Frontmatter.split(Arc::Frontmatter.join(data, body))
  end

  def test_text_without_frontmatter_is_all_body
    assert_equal [{}, "# Notes\n"], Arc::Frontmatter.split("# Notes\n")
  end
end

class ArcLifecycleTest < Minitest::Test
  def setup
    @tmp = File.realpath(Dir.mktmpdir("case", ROOT))
    FileUtils.rm_rf(Arc::ARCS_DIR)
    FileUtils.rm_rf(Arc::MEMORY_LOG_DIR)
  end

  def sh(dir, *cmd)
    out = IO.popen(cmd, chdir: dir, err: [:child, :out], &:read)
    raise "#{cmd.join(" ")} failed: #{out}" unless $?.success?
    out
  end

  # A repo with an origin remote, pushed, plus one linked worktree on `branch`.
  def repo_with_worktree(branch)
    remote = File.join(@tmp, "remote.git")
    clone = File.join(@tmp, "clone")
    sh(@tmp, "git", "init", "-q", "--bare", remote)
    sh(@tmp, "git", "init", "-q", clone)
    sh(clone, "git", "remote", "add", "origin", remote)
    sh(clone, "git", "commit", "-q", "--allow-empty", "-m", "init")
    sh(clone, "git", "push", "-q", "origin", "main")
    wt = File.join(@tmp, "elsewhere", "wt")
    sh(clone, "git", "worktree", "add", "-q", "-b", branch, wt)
    [clone, wt]
  end

  def complete_summary(entry)
    text = File.read(entry.arc_md_path).sub(Arc::STUB_SUMMARY, "Did the thing.")
    File.write(entry.arc_md_path, text)
  end

  def test_create_stamps_an_arc_with_an_empty_worktree_list
    entry = Arc::Entry.create("demo")
    assert File.exist?(entry.arc_md_path)
    assert_equal [], entry.listed
    assert_equal :stub, entry.arc_md_state
  end

  def test_attach_records_a_worktree_outside_the_arc_and_current_finds_it
    _, wt = repo_with_worktree("feat/x")
    entry = Arc::Entry.create("demo")
    rec = entry.attach(File.join(wt))
    assert_equal "feat/x", rec["branch"]
    assert_equal 1, entry.listed.size
    found, worktree = Arc::Entry.current(wt)
    assert_equal "demo", found.name
    assert_equal wt, worktree
  end

  def test_attach_is_idempotent
    _, wt = repo_with_worktree("feat/x")
    entry = Arc::Entry.create("demo")
    entry.attach(wt)
    entry.attach(wt)
    assert_equal 1, entry.listed.size
  end

  def test_a_worktree_belongs_to_one_arc
    _, wt = repo_with_worktree("feat/x")
    Arc::Entry.create("one").attach(wt)
    assert_raises(Arc::DuplicateError) { Arc::Entry.create("two").attach(wt) }
  end

  def test_attach_preserves_the_rest_of_arc_md
    _, wt = repo_with_worktree("feat/x")
    entry = Arc::Entry.create("demo")
    before = Arc::Frontmatter.split(File.read(entry.arc_md_path)).last
    entry.attach(wt)
    assert_equal before, Arc::Frontmatter.split(File.read(entry.arc_md_path)).last
  end

  def test_detach_drops_the_record_only
    _, wt = repo_with_worktree("feat/x")
    entry = Arc::Entry.create("demo")
    entry.attach(wt)
    assert entry.detach(wt)
    assert_equal [], entry.listed
    assert File.directory?(wt)
    assert_nil Arc::Entry.current(wt)
  end

  def test_current_inside_the_arc_folder
    entry = Arc::Entry.create("demo")
    FileUtils.mkdir_p(File.join(entry.path, "plans"))
    found, worktree = Arc::Entry.current(File.join(entry.path, "plans"))
    assert_equal "demo", found.name
    assert_nil worktree
  end

  def test_current_outside_any_arc_is_nil
    clone, = repo_with_worktree("feat/x")
    Arc::Entry.create("demo")
    assert_nil Arc::Entry.current(clone)
    assert_nil Arc::Entry.current(@tmp)
  end

  def test_unlisted_worktrees_under_the_arc_folder_are_included
    clone, = repo_with_worktree("feat/x")
    entry = Arc::Entry.create("demo")
    inner = File.join(entry.worktrees_dir, "acme", "repo-feat-y")
    sh(clone, "git", "worktree", "add", "-q", "-b", "feat/y", inner)
    assert_equal [inner], entry.worktrees.map(&:path)
    refute entry.worktrees.first.listed?
  end

  def test_complete_removes_listed_worktrees_and_leaves_main_checkouts
    clone, wt = repo_with_worktree("feat/x")
    sh(wt, "git", "push", "-q", "-u", "origin", "feat/x")
    entry = Arc::Entry.create("demo")
    entry.attach(wt)
    entry.attach(clone)
    complete_summary(entry)
    result = Arc::Completer.new(entry).run
    assert_equal %i[removed kept_main], result[:worktrees].map { |r| r[:outcome] }
    refute File.exist?(wt)
    assert File.directory?(clone)
    refute File.exist?(entry.path)
    assert File.exist?(result[:log_dest])
  end

  def test_complete_refuses_dirty_worktrees
    _, wt = repo_with_worktree("feat/x")
    entry = Arc::Entry.create("demo")
    entry.attach(wt)
    complete_summary(entry)
    File.write(File.join(wt, "scratch"), "x")
    assert_raises(Arc::DirtyWorktreeError) { Arc::Completer.new(entry).run }
    assert File.exist?(wt)
  end

  def test_complete_needs_confirmation_for_unpushed_commits
    _, wt = repo_with_worktree("feat/x")
    sh(wt, "git", "commit", "-q", "--allow-empty", "-m", "local only")
    entry = Arc::Entry.create("demo")
    entry.attach(wt)
    complete_summary(entry)
    assert_raises(Arc::UnpushedError) { Arc::Completer.new(entry).run }
    assert File.exist?(wt)
    Arc::Completer.new(entry, allow_unpushed: true).run
    refute File.exist?(wt)
  end

  def test_dry_run_plan_reports_problems_without_raising
    _, wt = repo_with_worktree("feat/x")
    sh(wt, "git", "commit", "-q", "--allow-empty", "-m", "local only")
    entry = Arc::Entry.create("demo")
    entry.attach(wt)
    complete_summary(entry)
    File.write(File.join(wt, "scratch"), "x")
    row = Arc::Completer.new(entry).plan[:worktrees].first
    assert row[:dirty]
    assert_equal 1, row[:unpushed]
  end

  def test_seed_names_the_arc
    entry = Arc::Entry.create("demo")
    assert_match(/arc `demo`.*ARC\.md\. Go\z/, Arc::Editor.seed(entry, "Go"))
    assert_nil Arc::Editor.seed(entry, nil)
  end
end
