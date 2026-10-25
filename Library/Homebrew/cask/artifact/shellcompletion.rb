# typed: strict
# frozen_string_literal: true

require "cask/artifact/symlinked"

module Cask
  module Artifact
    # 供不同 Shell 的补全文件复用软链接行为。
    class ShellCompletion < Symlinked
      sig { override.params(_target: T.any(String, Pathname), base_dir: T.nilable(Pathname)).returns(Pathname) }
      def resolve_target(_target, base_dir: nil)
        raise CaskInvalidError, "Shell completion without shell info"
      end

      protected

      sig { params(name: Pathname, directory: Pathname).returns(Pathname) }
      def completion_target(name, directory)
        if name.absolute? || name.each_filename.any?("..")
          raise CaskInvalidError.new(cask, "'#{self.class.dsl_key}' target must stay inside its completion directory")
        end

        directory/name
      end
    end
  end
end
