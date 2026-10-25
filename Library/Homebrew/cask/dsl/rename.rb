# typed: strict
# frozen_string_literal: true

module Cask
  class DSL
    # Applies the Cask's source filename normalisation after extraction.
    class Rename
      sig { returns(String) }
      attr_reader :from, :to

      sig { params(from: String, to: String).void }
      def initialize(from, to)
        [from, to].each do |path|
          path = Pathname(path)
          if path.absolute? || path.each_filename.any?("..")
            raise ArgumentError, "'rename' requires paths within the staged Cask"
          end
        end

        @from = from
        @to = to
      end

      sig { params(staged_path: Pathname).void }
      def perform_rename(staged_path)
        return unless staged_path.exist?

        matching_files = if from.include?("*")
          staged_path.glob(from)
        else
          [staged_path.join(from)].select(&:exist?)
        end
        source_file = matching_files.first
        return if source_file.nil?

        if source_file.relative_path_from(staged_path).each_filename.any?("..")
          raise ArgumentError, "'rename' requires paths within the staged Cask"
        end

        target_file = staged_path.join(to)
        [source_file, target_file].each do |path|
          path.dirname.ascend do |parent|
            break if parent == staged_path

            raise ArgumentError, "'rename' path contains a symlink" if parent.symlink?
          end
        end
        target_file.dirname.mkpath
        source_file.rename(target_file.to_s) if source_file.exist?
      end

      sig { returns(T::Hash[Symbol, String]) }
      def pairs
        { from:, to: }
      end
    end
  end
end
