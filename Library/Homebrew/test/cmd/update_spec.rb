# frozen_string_literal: true

require "open3"
require "shellwords"
require "tmpdir"

RSpec.describe "brew update", type: :system do
  let(:repository_root) { HOMEBREW_LIBRARY_PATH.parent.parent }
  let(:test_root) { Pathname(Dir.mktmpdir("brew-update-")) }
  let(:update_script) { repository_root/"Library/Homebrew/cmd/update.sh" }
  let(:update_reset_script) { repository_root/"Library/Homebrew/cmd/update-reset.sh" }
  let(:library) { test_root/"Library" }
  let(:repositories) do
    FileUtils.mkdir_p library
    FileUtils.ln_s HOMEBREW_LIBRARY_PATH, library/"Homebrew"
    {
      brew:  create_checkout("brew", test_root/"Homebrew"),
      core:  create_checkout("core", library/"Taps/homebrew/homebrew-core"),
      cask:  create_checkout("cask", library/"Taps/homebrew/homebrew-cask"),
      other: create_checkout("other", library/"Taps/example/homebrew-tools"),
    }
  end
  let(:brew_repository) { repositories.fetch(:brew).fetch(:checkout) }
  let(:core_repository) { repositories.fetch(:core).fetch(:checkout) }
  let(:cask_repository) { repositories.fetch(:cask).fetch(:checkout) }
  let(:other_repository) { repositories.fetch(:other).fetch(:checkout) }

  after do
    FileUtils.rm_rf test_root
  end

  it "updates only homebrew/cask, even with --force" do
    brew_revision = git_revision(brew_repository)
    core_revision = git_revision(core_repository)
    other_revision = git_revision(other_repository)
    next_cask_revision = advance_remote(repositories.fetch(:cask).fetch(:seed), "Casks/new-cask.rb")

    _stdout, _stderr, status = run_shell(update_script, "homebrew-update \"$@\"", "--force")

    expect([
      status.success?,
      git_revision(cask_repository),
      git_revision(brew_repository),
      git_revision(core_repository),
      git_revision(other_repository),
    ]).to eq([true, next_cask_revision, brew_revision, core_revision, other_revision])
  end

  it "preserves local changes and refuses to update a dirty Cask tap" do
    local_file = cask_repository/"local.rb"
    local_file.write("local change\n")
    cask_revision = git_revision(cask_repository)
    _stdout, stderr, status = run_shell(update_script, "homebrew-update")

    expect([status.success?, stderr, git_revision(cask_repository), local_file.read])
      .to eq([false, "ERROR: #{cask_repository} has local changes. Commit or stash them before updating.\n",
              cask_revision, "local change\n"])
  end

  it "preserves divergent Cask history instead of resetting it" do
    git "-C", cask_repository.to_s, "config", "user.name", "Homebrew Test"
    git "-C", cask_repository.to_s, "config", "user.email", "test@example.com"
    local_file = cask_repository/"Casks/local.rb"
    local_file.write("local commit\n")
    git "-C", cask_repository.to_s, "add", "Casks/local.rb"
    git "-C", cask_repository.to_s, "commit", "-m", "local change"
    local_revision = git_revision(cask_repository)
    advance_remote(repositories.fetch(:cask).fetch(:seed), "Casks/remote.rb")

    _stdout, stderr, status = run_shell(update_script, "homebrew-update")

    expect([status.success?, stderr, git_revision(cask_repository), local_file.read])
      .to eq([false, "ERROR: homebrew/cask cannot be updated with a fast-forward; local history was preserved.\n",
              local_revision, "local commit\n"])
  end

  it "refuses package names without fetching Cask" do
    cask_revision = git_revision(cask_repository)
    _stdout, stderr, status = run_shell(update_script, "homebrew-update \"$@\"", "formula-name")

    expect([status.success?, stderr, git_revision(cask_repository)])
      .to eq([false, "ERROR: brew update only refreshes the homebrew/cask tap; it accepts no package names.\n",
              cask_revision])
  end

  it "does not reset all repositories when update-reset has no arguments" do
    brew_revision = git_revision(brew_repository)
    core_revision = git_revision(core_repository)
    _stdout, stderr, status = run_shell(update_reset_script, "homebrew-update-reset")

    expect([status.success?, stderr, git_revision(brew_repository), git_revision(core_repository)])
      .to eq([false, "ERROR: Specify a tap to reset; Homebrew and homebrew/core are protected.\n",
              brew_revision, core_revision])
  end

  it "refuses to reset Homebrew and homebrew/core before changing either repository" do
    brew_revision = git_revision(brew_repository)
    core_revision = git_revision(core_repository)
    _stdout, brew_stderr, brew_status = run_shell(update_reset_script, "homebrew-update-reset \"$@\"",
                                                  brew_repository.to_s)
    _stdout, core_stderr, core_status = run_shell(update_reset_script, "homebrew-update-reset \"$@\"",
                                                  core_repository.to_s)

    expect([brew_status.success?, core_status.success?, brew_stderr, core_stderr,
            git_revision(brew_repository), git_revision(core_repository)]).to eq([
              false,
              false,
              "ERROR: Refusing to reset protected repository #{brew_repository}.\n",
              "ERROR: Refusing to reset protected repository #{core_repository}.\n",
              brew_revision,
              core_revision,
            ])
  end

  def create_checkout(name, checkout)
    remote = test_root/"#{name}.git"
    seed = test_root/"#{name}-seed"
    git "init", "--bare", remote.to_s
    git "init", seed.to_s
    git "-C", seed.to_s, "checkout", "-b", "main"
    git "-C", seed.to_s, "config", "user.name", "Homebrew Test"
    git "-C", seed.to_s, "config", "user.email", "test@example.com"
    FileUtils.mkdir_p(seed/"Casks")
    (seed/"Casks/initial.rb").write("initial\n")
    git "-C", seed.to_s, "add", "."
    git "-C", seed.to_s, "commit", "-m", "initial"
    git "-C", seed.to_s, "remote", "add", "origin", remote.to_s
    git "-C", seed.to_s, "push", "-u", "origin", "main"
    git "-C", remote.to_s, "symbolic-ref", "HEAD", "refs/heads/main"
    FileUtils.mkdir_p(checkout.dirname)
    git "clone", remote.to_s, checkout.to_s
    git "-C", checkout.to_s, "remote", "set-head", "origin", "main"
    { remote:, seed:, checkout: }
  end

  def advance_remote(seed, path)
    file = seed/path
    FileUtils.mkdir_p(file.dirname)
    file.write("updated\n")
    git "-C", seed.to_s, "add", path
    git "-C", seed.to_s, "commit", "-m", "update"
    git "-C", seed.to_s, "push", "origin", "main"
    git_revision(seed)
  end

  def git(*args)
    success = system(Utils::Git.git, *args, out: File::NULL, err: File::NULL)
    raise "Git command failed: #{args.join(" ")}" unless success
  end

  def git_revision(repository)
    Utils.popen_read(Utils::Git.git, "-C", repository.to_s, "rev-parse", "HEAD").chomp
  end

  def run_shell(script, body, *args)
    command = <<~SH
      source #{Shellwords.escape(script.to_s)}
      lock() { :; }
      odie() { printf 'ERROR: %s\\n' "$*" >&2; exit 1; }
      ohai() { :; }
      brew() { printf 'Unexpected brew call: %s\\n' "$*" >&2; exit 2; }
      #{body}
    SH
    env = {
      "GIT_EXECUTABLE"           => Utils::Git.path,
      "HOMEBREW_LIBRARY"         => library.to_s,
      "HOMEBREW_REPOSITORY"      => brew_repository.to_s,
      "HOMEBREW_CORE_REPOSITORY" => core_repository.to_s,
      "HOMEBREW_CASK_REPOSITORY" => cask_repository.to_s,
      "HOMEBREW_PREFIX"          => (test_root/"prefix").to_s,
    }
    Open3.capture3(env, "/bin/bash", "-c", command, "brew-test", *args)
  end
end
