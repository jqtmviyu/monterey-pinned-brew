# frozen_string_literal: true

RSpec.describe Cask::DSL::Rename, :cask do
  let(:cask) { Cask::Cask.new("rename-test") }
  let(:staged_path) { cask.staged_path }

  after do
    FileUtils.rm_rf staged_path
  end

  it "renames the first matching path within the staged Cask" do
    source = staged_path/"Julia-1.app"
    source.mkpath
    rename = described_class.new("Julia-*.app", "Julia.app")

    rename.perform_rename(staged_path)

    expect([source.exist?, (staged_path/"Julia.app").directory?]).to eq([false, true])
  end

  it "rejects rename paths that escape the staged Cask" do
    expect do
      described_class.new("../outside", "inside")
    end.to raise_error(ArgumentError, /requires paths within the staged Cask/)
  end
end
