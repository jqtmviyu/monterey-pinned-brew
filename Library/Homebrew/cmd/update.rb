# typed: strict
# frozen_string_literal: true

require "abstract_command"
require "shell_command"

module Homebrew
  module Cmd
    class Update < AbstractCommand
      include ShellCommand

      # 选项需与 cmd/update.sh 中的 homebrew-update 同步。
      cmd_args do
        description <<~EOS
          Update only the `homebrew/cask` tap from its upstream Git repository.
        EOS
        switch "-f", "--force",
               description: "Accepted as a no-op; updates remain limited to Cask."
        switch "-q", "--quiet",
               description: "Make some output more quiet."
        switch "-v", "--verbose",
               description: "Print the directories checked and `git` operations performed."
        switch "-d", "--debug",
               description: "Display a trace of all shell commands as they are executed."
      end
    end
  end
end
