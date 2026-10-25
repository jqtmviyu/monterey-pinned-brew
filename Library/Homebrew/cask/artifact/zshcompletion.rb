# typed: strict
# frozen_string_literal: true

require "cask/artifact/shellcompletion"

module Cask
  module Artifact
    # Artifact corresponding to the `zsh_completion` stanza.
    class ZshCompletion < ShellCompletion
      sig { override.params(target: T.any(String, Pathname), base_dir: T.nilable(Pathname)).returns(Pathname) }
      def resolve_target(target, base_dir: nil)
        target = Pathname(target)
        name = if target.to_s.start_with?("_")
          target
        else
          Pathname("_#{target.basename(target.extname)}")
        end

        completion_target(name, config.zsh_completion)
      end
    end
  end
end
