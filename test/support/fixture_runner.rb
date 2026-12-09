# frozen_string_literal: true

require 'fileutils'
require 'json'
require 'open3'
require 'tmpdir'

# Runs a fixture test file (test/fixtures/<name>.rb) in a child process, with
# the gem on the load path and SIYOUSHO_TEST_ROOT pointing at a temporary
# directory, and exposes the output and the generated JSON documents. The run
# records (SIYOUSHO=1) unless +env+ says otherwise.
module FixtureRunner
  REPO_ROOT = File.expand_path('../..', __dir__)

  # The outcome of one fixture run.
  Run = Struct.new(:output, :status, :root, keyword_init: true) do
    def json_path(test_class, test_name)
      File.join(output_root, *test_class.split('::'), "#{test_name}.json")
    end

    def html_path(test_class, test_name)
      File.join(output_root, *test_class.split('::'), "#{test_name}.html")
    end

    def images_dir(test_class, test_name)
      File.join(output_root, *test_class.split('::'), test_name)
    end

    def document?(test_class, test_name)
      File.exist?(json_path(test_class, test_name))
    end

    def json(test_class, test_name)
      File.read(json_path(test_class, test_name), encoding: Encoding::UTF_8)
    end

    # The parsed JSON document of a test.
    def document(test_class, test_name)
      JSON.parse(json(test_class, test_name))
    end

    # [[label, image], ...] in document order.
    def steps(test_class, test_name)
      document(test_class, test_name).fetch('steps').map { |step| step.values_at('label', 'image') }
    end

    def labels(test_class, test_name)
      steps(test_class, test_name).map(&:first)
    end

    # Every file of the given kind below the output root, relative to it.
    def files(extension)
      Dir.glob("**/*.#{extension}", base: output_root).map { |file| file.unicode_normalize(:nfc) }.sort
    end

    def summary
      output[/\d+ runs, \d+ assertions, \d+ failures, \d+ errors, \d+ skips/]
    end

    private

    def output_root
      File.join(root, 'tmp', '仕様書')
    end
  end

  # Runs the fixture once per process and keeps its output directory until exit.
  def self.run(name, env: {})
    (@runs ||= {})[[name, env]] ||= begin
      root = Dir.mktmpdir('siyousho')
      at_exit { FileUtils.rm_rf(root) }
      output, status = Open3.capture2e(
        { 'SIYOUSHO_TEST_ROOT' => root, 'SIYOUSHO' => '1' }.merge(env),
        RbConfig.ruby, '-Ilib', "test/fixtures/#{name}.rb", chdir: REPO_ROOT
      )
      Run.new(output: output, status: status, root: root)
    end
  end

  # Line number of the first line of the fixture containing +text+.
  def self.line_of(name, text)
    File.readlines(File.join(REPO_ROOT, 'test', 'fixtures', "#{name}.rb")).index { |line| line.include?(text) } + 1
  end
end
