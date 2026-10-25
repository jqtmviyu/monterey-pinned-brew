# frozen_string_literal: true

RSpec.describe Cask::Artifact::GeneratedScript, :cask do
  let(:cask) { Cask::Cask.new("generated-script-test") }
  let(:script_path) { cask.staged_path/"uninstall/uninstall.sh" }
  let(:content) { "#!/bin/bash\nprintf 'uninstall'\n" }

  after do
    FileUtils.rm_rf cask.staged_path
  end

  it "writes an executable script inside the staged Cask" do
    artifact = described_class.from_args(cask, "uninstall/uninstall.sh", content:)

    artifact.install_phase(command: NeverSudoSystemCommand, force: false)

    expect([script_path.read, script_path.executable?]).to eq([content, true])
  end

  it "registers the generated_script stanza with the Cask DSL" do
    cask = Cask::Cask.new("generated-script-test") do
      generated_script "uninstall.sh", content: "#!/bin/bash\\n"
    end

    expect(cask.artifacts.first).to be_a(described_class)
  end

  it "rejects paths that escape the staged Cask" do
    expect do
      described_class.from_args(cask, "../outside.sh", content:)
    end.to raise_error(Cask::CaskInvalidError, /requires a path within the staged Cask/)
  end

  it "requires non-empty script content" do
    expect do
      described_class.from_args(cask, "uninstall.sh")
    end.to raise_error(Cask::CaskInvalidError, /requires content/)
  end
end
