# frozen_string_literal: true

RSpec.describe Cask::Artifact::PreflightSteps, :cask do
  let(:stage_path) { Pathname(Dir.mktmpdir("cask-install-steps")) }

  after { FileUtils.rm_rf stage_path }

  it "parses staged install steps for all four phases" do
    cask = Cask::Cask.new("install-steps-test") do
      preflight_steps { write_file "before.txt", "before" }
      postflight_steps { write_file "after.txt", "after" }
      uninstall_preflight_steps { write_file "uninstall-before.txt", "before" }
      uninstall_postflight_steps { write_file "uninstall-after.txt", "after" }
    end

    expect(cask.artifacts.map(&:class)).to contain_exactly(
      described_class,
      Cask::Artifact::PostflightSteps,
      Cask::Artifact::UninstallPreflightSteps,
      Cask::Artifact::UninstallPostflightSteps,
    )
  end

  it "runs staged file steps through the sandboxed child", :needs_macos do
    cask = Cask::Cask.new("install-steps-test") do
      preflight_steps { write_file "created.txt", "ready" }
    end
    allow(cask).to receive(:staged_path).and_return(stage_path)

    cask.artifacts.first.install_phase(command: NeverSudoSystemCommand)

    expect((stage_path/"created.txt").read).to eq("ready")
  end

  it "rejects writes through a symlink in the staged Cask" do
    external_directory = Pathname(Dir.mktmpdir("cask-install-steps-external"))
    (stage_path/"external").make_symlink(external_directory)
    cask = Cask::Cask.new("install-steps-test") do
      preflight_steps { write_file "external/created.txt", "blocked" }
    end
    allow(cask).to receive(:staged_path).and_return(stage_path)

    expect do
      cask.artifacts.first.install_phase(command: NeverSudoSystemCommand)
    end.to raise_error(ArgumentError, /cannot write through symlink/)
  ensure
    FileUtils.rm_rf external_directory if external_directory
  end

  it "rejects a step path that escapes its staged Cask" do
    cask = Cask::Cask.new("install-steps-test") do
      preflight_steps { write_file "../escaped.txt", "blocked" }
    end
    allow(cask).to receive(:staged_path).and_return(stage_path)

    expect do
      cask.artifacts.first.install_phase(command: NeverSudoSystemCommand)
    end.to raise_error(ArgumentError, /escapes its staged_path base/)
  end

  it "includes install-step artifacts in uninstall metadata" do
    cask = Cask::Cask.new("install-steps-test") do
      preflight_steps { write_file "before.txt", "before" }
      postflight_steps { write_file "after.txt", "after" }
    end

    expect(cask.artifacts_list(uninstall_only: true).map { |artifact| artifact.keys.first })
      .to contain_exactly(:preflight_steps, :postflight_steps)
  end

  it "rejects steps that require sudo" do
    cask = Cask::Cask.new("install-steps-test") do
      preflight_steps { symlink "bin/tool", "tool", sudo: true }
    end

    expect do
      cask.artifacts.first.install_phase(command: NeverSudoSystemCommand)
    end.to raise_error(Cask::CaskError, /requiring sudo are unsupported/)
  end
end
