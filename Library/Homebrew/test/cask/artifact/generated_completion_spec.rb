# frozen_string_literal: true

RSpec.describe Cask::Artifact::GeneratedCompletion, :cask do
  let(:config) { Cask::Config.new }
  let(:cask) { Cask::Cask.new("completion-test", config:) }
  let(:completion_directory) { Pathname(Dir.mktmpdir("cask-completion")) }

  after { FileUtils.rm_rf completion_directory }

  it "uses the shells required by Cobra" do
    expect(Utils::ShellCompletion.default_completion_shells(:cobra)).to eq([:bash, :zsh, :fish, :pwsh])
  end

  it "maps Cobra to its completion subcommand" do
    env = { "SHELL" => "pwsh" }

    expect(Utils::ShellCompletion.completion_shell_parameter(:cobra, :pwsh, "tool", env))
      .to eq(["completion", "powershell"])
  end

  it "accepts generated completions through the Cask DSL" do
    cask = Cask::Cask.new("completion-test") do
      generate_completions_from_executable "bin/tool", "completion", shells: [:bash]
    end

    expect(cask.artifacts.first).to be_a(described_class)
  end

  it "requires macOS sandbox support to generate completions" do
    allow(Sandbox).to receive(:available?).and_return(false)
    artifact = described_class.from_args(cask, "/bin/echo", "completion", shells: [:bash])

    expect do
      artifact.install_phase(command: NeverSudoSystemCommand)
    end.to raise_error(Cask::CaskError, /requires macOS sandbox support/)
  end

  it "generates completion output inside the macOS sandbox", :needs_macos do
    allow(config).to receive(:bash_completion).and_return(completion_directory)
    artifact = described_class.from_args(cask, "/bin/echo", "completion", shells: [:bash])

    artifact.install_phase(command: NeverSudoSystemCommand)

    expect((completion_directory/"echo").read)
      .to eq("completion bash\n")
  end

  it "does not write completion scripts through a symlinked directory", :needs_macos do
    external_directory = Pathname(Dir.mktmpdir("cask-completion-external"))
    FileUtils.rmdir completion_directory
    completion_directory.make_symlink(external_directory)
    allow(config).to receive(:bash_completion).and_return(completion_directory)
    artifact = described_class.from_args(cask, "/bin/echo", "completion", shells: [:bash])

    artifact.install_phase(command: NeverSudoSystemCommand)

    expect((external_directory/"echo")).not_to exist
  ensure
    FileUtils.rm_rf external_directory if external_directory
  end

  it "does not pass sensitive environment variables to the generator", :needs_macos do
    allow(config).to receive(:bash_completion).and_return(completion_directory)
    ENV["HOMEBREW_TEST_API_SECRET"] = "sensitive-value"
    artifact = described_class.from_args(
      cask,
      "/usr/bin/env",
      "SHELL=/bin/bash",
      base_name:              "tool",
      shells:                 [:bash],
      shell_parameter_format: :none,
    )

    artifact.install_phase(command: NeverSudoSystemCommand)

    expect((completion_directory/"tool").read).not_to include("HOMEBREW_TEST_API_SECRET")
  end

  it "does not overwrite a completion owned by another package", :needs_macos do
    allow(config).to receive(:bash_completion).and_return(completion_directory)
    completion_directory.mkpath
    (completion_directory/"tool").write("existing completion")
    artifact = described_class.from_args(cask, "/bin/echo", "new completion", base_name: "tool", shells: [:bash])

    artifact.install_phase(command: NeverSudoSystemCommand)

    expect((completion_directory/"tool").read).to eq("existing completion")
  end

  it "does not remove completion files owned by another Cask" do
    allow(config).to receive(:bash_completion).and_return(completion_directory)
    completion_directory.mkpath
    completion = "existing completion"
    (completion_directory/"tool").write(completion)
    (completion_directory/".tool.homebrew-cask-owner").write(
      "another-cask\n#{Digest::SHA256.hexdigest(completion)}\n",
    )
    artifact = described_class.from_args(cask, "/usr/bin/env", base_name: "tool", shells: [:bash])

    artifact.uninstall_phase(command: NeverSudoSystemCommand)

    expect((completion_directory/"tool").read).to eq("existing completion")
  end

  it "removes completion files and ownership metadata on uninstall", :needs_macos do
    allow(config).to receive(:bash_completion).and_return(completion_directory)
    artifact = described_class.from_args(cask, "/bin/echo", "completion", base_name: "tool", shells: [:bash])
    artifact.install_phase(command: NeverSudoSystemCommand)

    artifact.uninstall_phase(command: NeverSudoSystemCommand)

    expect([
      (completion_directory/"tool").exist?,
      (completion_directory/".tool.homebrew-cask-owner").exist?,
    ]).to eq([false, false])
  end

  it "rejects a base name outside the completion directory" do
    expect do
      described_class.from_args(cask, "tool", base_name: "../outside")
    end.to raise_error(Cask::CaskInvalidError, /base_name must be a filename/)
  end
end
