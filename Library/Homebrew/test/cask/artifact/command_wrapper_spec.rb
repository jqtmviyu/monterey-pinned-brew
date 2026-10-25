# frozen_string_literal: true

RSpec.describe Cask::Artifact::CommandWrapper, :cask do
  let(:cask) do
    Cask::Cask.new("command-wrapper-test") do
      version "1.0"
      sha256 :no_check
      url "https://example.com/command-wrapper-test.zip"
      name "Command Wrapper Test"
      desc "Cask used to test command wrappers"
      homepage "https://example.com/"
    end
  end
  let(:binarydir) { cask.config.binarydir }
  let(:expected_path) { binarydir/"waterfox" }

  around do |example|
    binarydir.mkpath
    example.run
  ensure
    FileUtils.rm_rf expected_path
    FileUtils.rmdir binarydir if binarydir.directory? && binarydir.empty?
    FileUtils.rm_rf cask.staged_path
  end

  it "writes a safely quoted wrapper for an executable" do
    executable = cask.staged_path/"Waterfox.app/Contents/MacOS/waterfox"
    executable.dirname.mkpath
    executable.write("not executed\n")
    artifact = described_class.from_args(
      cask,
      "waterfox",
      executable:,
      args:       ["--profile", "profile with spaces"],
      env:        { "WATERFOX_HOME" => "/tmp/profile with spaces" },
    )

    artifact.install_phase(command: NeverSudoSystemCommand, force: false)

    expect(expected_path.read).to include("WATERFOX_HOME=/tmp/profile\\ with\\ spaces", "profile\\ with\\ spaces")
  end

  it "writes wrapper content directly" do
    content = "#!/bin/bash\nprintf 'wrapper'\n"
    artifact = described_class.from_args(cask, "waterfox", content:)

    artifact.install_phase(command: NeverSudoSystemCommand, force: false)

    expect(expected_path.read).to eq(content)
  end

  it "accepts the command_wrapper stanza" do
    cask = Cask::Cask.new("command-wrapper-test") do
      command_wrapper "waterfox", content: "#!/bin/bash\\n"
    end

    expect(cask.artifacts.first).to be_a(described_class)
  end

  it "requires exactly one wrapper source" do
    expect do
      described_class.from_args(cask, "waterfox")
    end.to raise_error(Cask::CaskInvalidError, /requires content or executable/)
  end
end
