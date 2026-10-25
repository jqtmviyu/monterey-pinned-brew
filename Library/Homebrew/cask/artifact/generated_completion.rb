# typed: strict
# frozen_string_literal: true

require "cask/artifact/abstract_artifact"
require "digest"
require "cask/artifact/bashcompletion"
require "cask/artifact/fishcompletion"
require "cask/artifact/pwshcompletion"
require "cask/artifact/zshcompletion"
require "utils/shell_completion"

module Cask
  module Artifact
    # Artifact corresponding to the `generate_completions_from_executable` stanza.
    class GeneratedCompletion < AbstractArtifact
      SUPPORTED_SHELLS = [:bash, :zsh, :fish, :pwsh].freeze
      SAFE_BASE_NAME = T.let(%r{\A(?!\.{1,2}\z)[^/\\\0]+\z}, Regexp)

      sig { override.returns(Symbol) }
      def self.dsl_key
        :generate_completions_from_executable
      end

      sig {
        params(
          cask:                   Cask,
          commands:               T.any(Pathname, String),
          base_name:              T.nilable(String),
          shell_parameter_format: T.nilable(T.any(Symbol, String)),
          shells:                 T.nilable(T::Array[T.any(Symbol, String)]),
        ).returns(T.attached_class)
      }
      def self.from_args(cask, *commands, base_name: nil, shell_parameter_format: nil, shells: nil)
        raise CaskInvalidError.new(cask, "'#{dsl_key}' requires at least one command") if commands.empty?

        resolved_shells = (shells || ::Utils::ShellCompletion.default_completion_shells(shell_parameter_format))
                          .map(&:to_sym)
        unsupported_shells = resolved_shells - SUPPORTED_SHELLS
        unless unsupported_shells.empty?
          raise CaskInvalidError.new(cask,
                                     "'#{dsl_key}' does not support shell(s): #{unsupported_shells.join(", ")}")
        end

        new(cask, commands, base_name:, shell_parameter_format:, shells: resolved_shells)
      end

      sig {
        params(
          cask:                   Cask,
          commands:               T::Array[T.any(Pathname, String)],
          base_name:              T.nilable(String),
          shell_parameter_format: T.nilable(T.any(Symbol, String)),
          shells:                 T::Array[Symbol],
        ).void
      }
      def initialize(cask, commands, base_name:, shell_parameter_format:, shells:)
        super(cask, *commands, base_name:, shell_parameter_format:, shells:)

        validate_base_name(base_name) if base_name
        @commands = commands
        @base_name = base_name
        @shell_parameter_format = shell_parameter_format
        @shells = shells
        @resolved_base_name = T.let(nil, T.nilable(String))
      end

      sig { returns(T::Array[T.any(Pathname, String)]) }
      attr_reader :commands

      sig { returns(T::Array[Symbol]) }
      attr_reader :shells

      sig { override.returns(String) }
      def summarize
        "#{commands.join(" ")} (base_name: #{resolved_base_name}, shells: #{shells.join(", ")})"
      end

      sig {
        params(
          adopt:        T::Boolean,
          auto_updates: T.nilable(T::Boolean),
          force:        T::Boolean,
          verbose:      T::Boolean,
          predecessor:  T.nilable(Cask),
          command:      T.class_of(SystemCommand),
        ).void
      }
      def install_phase(adopt: false, auto_updates: nil, force: false, verbose: false, predecessor: nil,
                        command: SystemCommand)
        executable = staged_path_join_executable(commands.fetch(0))
        completion_commands = [executable, *commands.drop(1)]
        completions = shells.map do |shell|
          env = { "SHELL" => shell.to_s }
          shell_parameter = ::Utils::ShellCompletion.completion_shell_parameter(
            @shell_parameter_format, shell, executable.to_s, env
          )
          {
            "shell"           => shell.to_s,
            "commands"        => completion_commands.map(&:to_s),
            "shell_parameter" => shell_parameter,
            "env"             => env,
            "output_path"     => completion_script_path(shell).to_s,
            "print_stderr"    => false,
          }
        end

        sandbox = cask_sandbox
        raise CaskError, "Generating Cask completions requires macOS sandbox support." if sandbox.nil?

        completions.each do |completion|
          environment = ENV.sensitive_environment.keys.to_h { |key| [key, nil] }
          environment.merge!(completion.fetch("env"))
          shell_parameter = completion["shell_parameter"]
          output = sandbox.popen_read(environment, *completion_commands, *Array(shell_parameter),
                                      print_stderr: completion.fetch("print_stderr"))
          write_completion(Pathname(completion.fetch("output_path")), output)
        rescue => e
          opoo "Failed to generate #{completion.fetch("shell")} completions from #{executable}: #{e}"
        end
      end

      sig {
        params(
          skip:      T::Boolean,
          force:     T::Boolean,
          verbose:   T::Boolean,
          successor: T.nilable(Cask),
          upgrade:   T::Boolean,
          reinstall: T::Boolean,
          command:   T.class_of(SystemCommand),
        ).void
      }
      def uninstall_phase(skip: false, force: false, verbose: false, successor: nil, upgrade: false,
                          reinstall: false, command: SystemCommand)
        shells.each do |shell|
          path = completion_script_path(shell)
          validate_completion_path!(path)
          ownership = completion_owner(path)
          next if ownership.nil? || ownership.fetch(0) != cask.token

          if path.file? && !path.symlink? && Digest::SHA256.file(path).hexdigest == ownership.fetch(1)
            FileUtils.rm_f(path)
          end
          FileUtils.rm_f(owner_marker_path(path))
        rescue => e
          opoo "Failed to remove #{shell} generated completions: #{e}"
        end
      end

      private

      sig { params(name: String).void }
      def validate_base_name(name)
        return if SAFE_BASE_NAME.match?(name)

        raise CaskInvalidError.new(cask, "'generate_completions_from_executable' base_name must be a filename")
      end

      sig { params(path: Pathname, content: String).void }
      def write_completion(path, content)
        validate_completion_path!(path)
        marker_path = owner_marker_path(path)
        ownership = completion_owner(path)
        if (path.exist? || path.symlink?) &&
           (ownership.nil? || ownership.fetch(0) != cask.full_token || !completion_content_matches?(path, ownership))
          raise CaskInvalidError.new(cask, "refusing to overwrite a completion owned by another package: #{path}")
        end
        if (marker_path.exist? || marker_path.symlink?) &&
           (ownership.nil? || ownership.fetch(0) != cask.full_token)
          raise CaskInvalidError.new(cask, "refusing to overwrite completion ownership metadata at #{marker_path}")
        end

        path.dirname.mkpath
        File.open(path, File::WRONLY | File::CREAT | File::TRUNC | File::NOFOLLOW, 0644) do |file|
          file.write(content)
        end
        File.open(marker_path, File::WRONLY | File::CREAT | File::TRUNC | File::NOFOLLOW, 0600) do |file|
          file.write("#{cask.full_token}\n#{Digest::SHA256.hexdigest(content)}\n")
        end
      end

      sig { params(path: Pathname).returns(Pathname) }
      def owner_marker_path(path)
        path.dirname/".#{path.basename}.homebrew-cask-owner"
      end

      sig { params(path: Pathname).returns(T.nilable([String, String])) }
      def completion_owner(path)
        marker_path = owner_marker_path(path)
        return if marker_path.symlink? || !marker_path.file?

        owner, digest = marker_path.read.lines.map(&:chomp).first(2)
        return if owner.blank? || digest.blank?

        [owner, digest]
      end

      sig { params(path: Pathname, ownership: [String, String]).returns(T::Boolean) }
      def completion_content_matches?(path, ownership)
        return false if path.symlink? || !path.file?

        Digest::SHA256.file(path).hexdigest == ownership.fetch(1)
      end

      sig { params(path: Pathname).void }
      def validate_completion_path!(path)
        path = path.expand_path
        completion_root = [config.bash_completion, config.zsh_completion, config.fish_completion,
                           config.pwsh_completion].find do |directory|
          path.ascend.include?(directory.expand_path)
        end
        raise CaskInvalidError.new(cask, "generated completion path is outside its shell directory") if
          completion_root.nil?

        completion_root = completion_root.expand_path
        directories = path.dirname.ascend.take_while { |directory| directory != completion_root }
        directories.concat(completion_root.ascend.take_while { |directory| directory != HOMEBREW_PREFIX })
        directories << completion_root
        return if directories.none?(&:symlink?)

        raise CaskInvalidError.new(cask, "generated completion path contains a symlink")
      end

      sig { returns(String) }
      def resolved_base_name
        @resolved_base_name ||= begin
          executable = staged_path_join_executable(commands.fetch(0))
          name = @base_name || File.basename(executable.to_s)
          name = cask.token if name.empty?
          validate_base_name(name)
          name
        end
      end

      sig { params(shell: Symbol).returns(Pathname) }
      def completion_script_path(shell)
        case shell
        when :bash
          BashCompletion.new(cask, resolved_base_name).resolve_target(resolved_base_name)
        when :zsh
          ZshCompletion.new(cask, resolved_base_name).resolve_target(resolved_base_name)
        when :fish
          FishCompletion.new(cask, resolved_base_name).resolve_target(resolved_base_name)
        when :pwsh
          PwshCompletion.new(cask, resolved_base_name).resolve_target(resolved_base_name)
        else
          raise ArgumentError, "unsupported shell: #{shell}"
        end
      end
    end
  end
end
