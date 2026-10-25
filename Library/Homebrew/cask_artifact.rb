# typed: strict
# frozen_string_literal: true

raise "#{__FILE__} must not be loaded via `require`." if $PROGRAM_NAME != __FILE__

require_relative "global"

require "cask/config"
require "digest"
require "extend/ENV"
require "install_steps"
require "json"

module Cask
  # Minimal Cask state needed to resolve structured install-step paths.
  class InstallStepsContext
    sig { returns(T.any(String, T::Array[String])) }
    attr_reader :name

    sig { returns(String) }
    attr_reader :token

    sig { returns(T.nilable(String)) }
    attr_reader :arch

    sig { returns(String) }
    attr_reader :version

    sig { returns(Pathname) }
    attr_reader :staged_path, :caskroom_path, :home, :temp

    sig { returns(Config) }
    attr_reader :config

    sig { params(context: T::Hash[String, T.untyped]).void }
    def initialize(context)
      @name = T.let(context.fetch("name"), T.any(String, T::Array[String]))
      @token = T.let(context.fetch("token"), String)
      @arch = T.let(context["arch"], T.nilable(String))
      @version = T.let(context.fetch("version"), String)
      @staged_path = T.let(Pathname(context.fetch("staged_path")), Pathname)
      @caskroom_path = T.let(Pathname(context.fetch("caskroom_path")), Pathname)
      @home = T.let(Pathname(context.fetch("home")), Pathname)
      @temp = T.let(Pathname(context.fetch("temp")), Pathname)
      @config = T.let(Config.from_json(context.fetch("config"), ignore_invalid_keys: true), Config)
    end

    sig { returns(String) }
    def to_s = token
  end
end

ENV["TMPDIR"] = HOMEBREW_TEMP.to_s
ENV["TEMP"] = HOMEBREW_TEMP.to_s
ENV["TMP"] = HOMEBREW_TEMP.to_s
ENV.delete("HOMEBREW_PATH")
ENV["PATH"] = PATH.new(ORIGINAL_PATHS).to_s
ENV.clear_sensitive_environment!
ENV.activate_extensions!

payload_json = File.binread(ARGV.fetch(0))
raise "Cask sandbox payload checksum mismatch." if Digest::SHA256.hexdigest(payload_json) != ARGV.fetch(1)

payload = T.cast(JSON.parse(payload_json), T::Hash[String, T.untyped])
case payload.fetch("action")
when "install_steps"
  context = Cask::InstallStepsContext.new(payload.fetch("context"))
  Homebrew::InstallSteps::Runner.new(context:).run(payload.fetch("steps"), phase: payload.fetch("phase").to_sym)
else
  raise ArgumentError, "unknown sandboxed Cask action: #{payload.fetch("action")}"
end
