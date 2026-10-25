# typed: strict
# frozen_string_literal: true

require "cask/artifact/shellcompletion"

module Cask
  module Artifact
    # Artifact corresponding to the `fish_completion` stanza.
    class FishCompletion < ShellCompletion
      sig { override.params(target: T.any(String, Pathname), base_dir: T.nilable(Pathname)).returns(Pathname) }
      def resolve_target(target, base_dir: nil)
        target = Pathname(target)
        name = if target.to_s.end_with?(".fish")
          target
        else
          Pathname("#{target.basename(target.extname)}.fish")
        end

        completion_target(name, config.fish_completion)
      end
    end
  end
end
