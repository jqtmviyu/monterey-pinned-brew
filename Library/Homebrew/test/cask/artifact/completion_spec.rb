# frozen_string_literal: true

RSpec.describe Cask::Artifact::ShellCompletion, :cask do
  let(:cask) { Cask::Cask.new("completion-test") }

  it "targets the Bash completion directory and removes the extension" do
    artifact = Cask::Artifact::BashCompletion.from_args(cask, "tool.sh")

    expect(artifact.target).to eq(cask.config.bash_completion/"tool")
  end

  it "rejects targets outside the completion directory" do
    artifact = Cask::Artifact::BashCompletion.from_args(cask, "tool", target: "../outside")

    expect { artifact.target }
      .to raise_error(Cask::CaskInvalidError, /target must stay inside its completion directory/)
  end

  it "adds a leading underscore to Zsh completions" do
    artifact = Cask::Artifact::ZshCompletion.from_args(cask, "tool")

    expect(artifact.target).to eq(cask.config.zsh_completion/"_tool")
  end

  it "adds the Fish completion extension" do
    artifact = Cask::Artifact::FishCompletion.from_args(cask, "tool")

    expect(artifact.target).to eq(cask.config.fish_completion/"tool.fish")
  end

  it "adds PowerShell's completion filename and extension" do
    artifact = Cask::Artifact::PwshCompletion.from_args(cask, "tool")

    expect(artifact.target).to eq(cask.config.pwsh_completion/"_tool.ps1")
  end

  it "registers the shell completion stanzas with the Cask DSL" do
    cask = Cask::Cask.new("completion-test") do
      bash_completion "tool.sh"
      zsh_completion "tool"
      fish_completion "tool"
      pwsh_completion "tool"
    end

    expect(cask.artifacts.map(&:class)).to contain_exactly(
      Cask::Artifact::BashCompletion,
      Cask::Artifact::ZshCompletion,
      Cask::Artifact::FishCompletion,
      Cask::Artifact::PwshCompletion,
    )
  end
end
