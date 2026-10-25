# typed: strict
# frozen_string_literal: true

require "abstract_command"
require "shell_command"

module Homebrew
  module Cmd
    class UpdateReset < AbstractCommand
      include ShellCommand

      cmd_args do
        description <<~EOS
          Reset a specified non-protected tap repository to its latest `origin/HEAD`.
          Homebrew and the pinned `homebrew/core` tap cannot be reset.
        EOS

        named_args :repository
      end
    end
  end
end
