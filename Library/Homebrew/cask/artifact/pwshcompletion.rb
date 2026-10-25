# typed: strict
# frozen_string_literal: true

require "cask/artifact/shellcompletion"

module Cask
  module Artifact
    # Artifact corresponding to the `pwsh_completion` stanza.
    class PwshCompletion < ShellCompletion
      sig { override.params(target: T.any(String, Pathname), base_dir: T.nilable(Pathname)).returns(Pathname) }
      def resolve_target(target, base_dir: nil)
        target = Pathname(target)
        name = if target.to_s.start_with?("_") && target.extname == ".ps1"
          target
        else
          Pathname("_#{target.basename(target.extname)}.ps1")
        end

        completion_target(name, config.pwsh_completion)
      end
    end
  end
end
