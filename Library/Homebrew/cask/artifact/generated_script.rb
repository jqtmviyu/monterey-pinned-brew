# typed: strict
# frozen_string_literal: true

require "cask/artifact/abstract_artifact"

module Cask
  module Artifact
    # Artifact corresponding to the `generated_script` stanza.
    class GeneratedScript < AbstractArtifact
      sig {
        params(
          cask:    Cask,
          path:    T.any(String, Pathname),
          content: T.nilable(String),
        ).returns(T.attached_class)
      }
      def self.from_args(cask, path, content: nil)
        raise CaskInvalidError.new(cask, "'generated_script' requires content") if content.nil? || content.blank?

        new(cask, path, content:)
      end

      sig { params(cask: Cask, path: T.any(String, Pathname), content: String).void }
      def initialize(cask, path, content:)
        super(cask, path)

        path = Pathname(path)
        if path.absolute? || path.each_filename.any?("..")
          raise CaskInvalidError.new(cask, "'generated_script' requires a path within the staged Cask")
        end

        @path = T.let(cask.staged_path/path, Pathname)
        @path_string = T.let(path.to_s, String)
        @content = T.let(content, String)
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
        @path.ascend do |path|
          break if path == cask.staged_path

          raise CaskInvalidError.new(cask, "'generated_script' path contains a symlink") if path.symlink?
        end

        @path.dirname.mkpath
        File.open(@path, File::WRONLY | File::CREAT | File::TRUNC | File::NOFOLLOW) do |file|
          file.write(@content)
          file.chmod(0755)
        end
      end

      sig { override.returns(T::Array[T.anything]) }
      def to_args
        [@path_string, { content: @content }]
      end

      sig { override.returns(String) }
      def summarize = @path_string
    end
  end
end
