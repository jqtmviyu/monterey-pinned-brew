# typed: strict
# frozen_string_literal: true

require "cask/artifact/shellcompletion"

module Cask
  module Artifact
    # Artifact corresponding to the `bash_completion` stanza.
    class BashCompletion < ShellCompletion
      sig { override.params(target: T.any(String, Pathname), base_dir: T.nilable(Pathname)).returns(Pathname) }
      def resolve_target(target, base_dir: nil)
        target = Pathname(target)
        name = target.extname.empty? ? target : target.basename(target.extname)

        completion_target(name, config.bash_completion)
      end
    end
  end
end
