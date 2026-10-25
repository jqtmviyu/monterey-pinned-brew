# typed: strict
# frozen_string_literal: true

require "cask/artifact/binary"
require "extend/hash/keys"
require "extend/pathname"
require "shellwords"

module Cask
  module Artifact
    # Artifact corresponding to the `command_wrapper` stanza.
    class CommandWrapper < Binary
      sig { returns(Symbol) }
      def self.dirmethod = :binarydir

      sig {
        params(
          cask:       Cask,
          name:       T.any(String, Pathname),
          content:    T.nilable(String),
          executable: T.nilable(T.any(String, Pathname)),
          args:       T.any(String, Pathname, T::Array[T.any(String, Pathname)]),
          env:        T::Hash[T.any(String, Symbol), T.any(String, Pathname)],
        ).returns(T.attached_class)
      }
      def self.from_args(cask, name, content: nil, executable: nil, args: [], env: {})
        env.each_key do |key|
          next if key.to_s.match?(/\A[A-Za-z_][A-Za-z0-9_]*\z/)

          raise CaskInvalidError.new(cask, "'command_wrapper' environment keys must be shell variable names")
        end

        new(cask, name, content:, executable:, args:, env:)
      end

      sig {
        params(
          cask:       Cask,
          name:       T.any(String, Pathname),
          content:    T.nilable(String),
          executable: T.nilable(T.any(String, Pathname)),
          args:       T.any(String, Pathname, T::Array[T.any(String, Pathname)]),
          env:        T::Hash[T.any(String, Symbol), T.any(String, Pathname)],
        ).void
      }
      def initialize(cask, name, content: nil, executable: nil, args: [], env: {})
        name = Pathname(name)
        if name.basename != name || [".", ".."].include?(name.to_s)
          raise CaskInvalidError.new(cask, "'command_wrapper' requires a command name without path components")
        end
        if content.blank? && executable.to_s.blank?
          raise CaskInvalidError.new(cask, "'command_wrapper' requires content or executable")
        end
        if content.present? && executable.to_s.present?
          raise CaskInvalidError.new(cask, "'command_wrapper' requires content or executable, not both")
        end
        if content.present? && (args.present? || env.present?)
          raise CaskInvalidError.new(cask, "'command_wrapper' args and env require executable")
        end

        super(cask, ".homebrew-command-wrappers/#{name}", target: name)
        @wrapper_name = T.let(name.to_s, String)
        @content = T.let(content.presence, T.nilable(String))
        @executable = T.let(executable&.to_s.presence, T.nilable(String))
        @args = T.let(Array(args).map(&:to_s), T::Array[String])
        @env = T.let(env.to_h { |key, value| [key.to_s, value.to_s] }, T::Hash[String, String])
      end

      sig {
        params(
          adopt:       T::Boolean,
          force:       T::Boolean,
          verbose:     T::Boolean,
          predecessor: T.nilable(Cask),
          command:     T.class_of(SystemCommand),
        ).void
      }
      def install_phase(adopt: false, force: false, verbose: false, predecessor: nil, command: SystemCommand)
        source.dirname.mkpath
        if (content = @content)
          source.write(content)
        elsif (executable = @executable)
          env = @env.map { |key, value| "#{key}=#{Shellwords.escape(value)}" }.join(" ")
          args = @args.map { |arg| Shellwords.escape(arg) }.join(" ")
          source.write <<~SH
            #!/bin/bash
            #{env} exec #{Shellwords.escape(executable)} #{args} "$@"
          SH
        end
        super
      end

      sig { override.returns(T::Array[T.anything]) }
      def to_args
        options = if (content = @content)
          { content: }
        else
          { executable: @executable, args: @args.presence, env: @env.presence }.compact
        end
        [@wrapper_name, options]
      end
    end
  end
end
