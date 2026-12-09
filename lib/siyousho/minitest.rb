# frozen_string_literal: true

require 'minitest'
require_relative 'instrumenter'
require_relative 'recorder'
require_relative 'report'

module Siyousho
  # Include into a Minitest test class to record a document for each of its
  # tests. Rails system tests get it automatically (see lib/siyousho.rb).
  #
  # Including it changes nothing by itself: tests are only recorded, and the
  # report only written, in a run for which Siyousho.enabled? is true.
  module Minitest
    def self.included(base)
      base.prepend(Run)
      report_after_run
    end

    # Once per process: when all tests have run, write the report over every
    # document below the output root, if this run recorded. The report is an extra, so a failure to
    # write it is a warning and does not change the result of the test run.
    def self.report_after_run
      return if @report_after_run

      @report_after_run = true
      ::Minitest.after_run do
        Report.generate if Siyousho.enabled?
      rescue StandardError => e
        warn "siyousho: the report was not written: #{e.message} (#{e.class})"
      end
    end
    private_class_method :report_after_run

    # Wraps Minitest::Test#run: for this run the test method is replaced by
    # its instrumented body, and the document is written afterwards. A run
    # that does not record is Minitest's own, untouched.
    module Run
      def run
        return super unless Siyousho.enabled?

        @siyousho_recorder = Recorder.new(test_class_name: self.class.name || 'AnonymousTest',
                                          test_name: name, root: Siyousho.output_root)
        @siyousho_recorder.prepare
        replace_test_method_with_instrumented_body
        super
      ensure
        @siyousho_recorder&.finish(skipped: skipped?)
      end

      private

      # Instrumentation happens inside the replaced method, so that a source
      # that cannot be instrumented is reported as an error of that test.
      def replace_test_method_with_instrumented_body
        original = method(name)
        define_singleton_method(name) do
          instrumented = Instrumenter.instrument(original)
          instance_eval(instrumented.code, instrumented.file, instrumented.line)
        end
      end

      def __siyousho_step__(label)
        @siyousho_recorder.step(label)
      end
    end
  end
end
