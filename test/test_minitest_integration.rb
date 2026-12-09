# frozen_string_literal: true

require 'test_helper'

# Behaviour of Siyousho::Minitest, observed from outside: the fixture suite in
# test/fixtures/suite.rb runs in a child process and these tests inspect its
# output and the JSON documents it produced.
class TestMinitestIntegration < Minitest::Test
  PNG_HEADER = "\x89PNG\r\n\x1a\n".b
  INSTRUMENTED = 'InstrumentedTests'
  # The page of the fake session (test/fixtures/fixture_env.rb). Without
  # Rails, the screen is the path.
  FIXTURE_PAGE = { 'path' => '/fixture', 'title' => 'Fixture', 'screen' => '/fixture' }.freeze
  REPORT = %w[index.html screens.html transitions.html].freeze

  def suite
    FixtureRunner.run('suite')
  end

  # The same suite in a run that was not asked to record. A nil in the
  # environment of the child process removes the variable.
  def plain_suite
    FixtureRunner.run('suite', env: { 'SIYOUSHO' => nil })
  end

  def test_run_that_is_not_asked_to_record_writes_nothing_and_takes_no_screenshot
    assert_empty Dir.children(plain_suite.root), plain_suite.output
    assert_includes plain_suite.output, 'screenshots: 0'
  end

  # Without the instrumentation the two tests it rejects (a body with rescue,
  # a method defined by eval) pass, so only the test that raises is an error.
  def test_run_that_is_not_asked_to_record_is_the_plain_minitest_run
    assert_equal '13 runs, 13 assertions, 1 failures, 1 errors, 1 skips', plain_suite.summary, plain_suite.output
    assert_includes plain_suite.output,
                    'EVENTS: before_setup setup after_setup body before_teardown teardown after_teardown'
  end

  def test_values_of_the_environment_variable_that_mean_off_do_not_record
    run = FixtureRunner.run('suite', env: { 'SIYOUSHO' => '0' })
    assert_empty Dir.children(run.root), run.output
  end

  def test_results_are_reported_like_plain_minitest
    refute_predicate suite.status, :success?
    assert_equal '13 runs, 11 assertions, 1 failures, 3 errors, 1 skips', suite.summary, suite.output
  end

  def test_records_a_step_with_a_screenshot_before_every_statement
    steps = suite.steps(INSTRUMENTED, 'test_passes')
    assert_equal ['EVENTS << [name, :body]',
                  "greeting = \"\#{@greeting}, it's \#{1 + 1} < 3 & true\"",
                  "[1, 2].each do |i|\n      assert i.positive?\n    end",
                  "text = <<~TEXT\n      multi\n      line\n    TEXT",
                  'assert_equal "hello, it\'s 2 < 3 & true", greeting',
                  'assert_equal "multi\nline\n", text'], steps.map(&:first)
    assert_equal (0..5).map { |i| "test_passes/#{i}.png" }, steps.map(&:last)
    steps.map(&:last).each do |image|
      assert_equal PNG_HEADER,
                   File.binread(File.join(suite.images_dir(INSTRUMENTED, 'test_passes'), File.basename(image)))
    end
  end

  def test_json_document_is_the_whole_record_of_a_test
    assert_equal({ 'test_class' => 'InstrumentedTests',
                   'test_name' => 'test_fails_midway',
                   'steps' => [{ 'label' => 'a = 1', 'image' => 'test_fails_midway/0.png', **FIXTURE_PAGE },
                               { 'label' => 'assert_equal 2, a', 'image' => 'test_fails_midway/1.png',
                                 **FIXTURE_PAGE }] },
                 suite.document(INSTRUMENTED, 'test_fails_midway'))
  end

  def test_every_step_holds_the_page_of_the_session
    suite.files('json').each do |file|
      steps = suite.document(*file.delete_suffix('.json').split('/')).fetch('steps')
      assert_equal [FIXTURE_PAGE], steps.map { |step| step.slice('path', 'title', 'screen') }.uniq, file
    end
  end

  def test_json_documents_are_written_for_exactly_the_tests_that_recorded_steps
    assert_equal %w[InstrumentedTests/test_endless.json
                    InstrumentedTests/test_fails_midway.json
                    InstrumentedTests/test_passes.json
                    InstrumentedTests/test_raises_midway.json
                    InstrumentedTests/test_single_statement.json
                    InstrumentedTests/test_日本語のテスト名.json
                    OtherTests/test_passes.json
                    RailsStyleTests/test_visits_the_page.json], suite.files('json')
  end

  def test_every_json_document_names_its_test_and_only_existing_screenshots
    suite.files('json').each do |file|
      test_class, test_name = file.delete_suffix('.json').split('/')
      document = suite.document(test_class, test_name)
      assert_equal [test_class, test_name], document.values_at('test_class', 'test_name'), file
      refute_empty document.fetch('steps'), file
      document.fetch('steps').each_with_index do |step, index|
        assert_equal "#{test_name}/#{index}.png", step.fetch('image'), file
        assert_equal PNG_HEADER, File.binread(File.join(suite.images_dir(test_class, test_name), "#{index}.png"))
      end
    end
  end

  def test_no_screenshot_is_left_outside_the_json_documents
    recorded = suite.files('json').sum do |file|
      suite.document(*file.delete_suffix('.json').split('/')).fetch('steps').size
    end
    assert_equal recorded, suite.files('png').size
  end

  def test_html_page_is_rendered_from_each_json_document
    assert_equal suite.files('json').map { |file| file.sub(/\.json\z/, '.html') }, suite.files('html') - REPORT
    assert_equal Siyousho::Html.render(suite.json(INSTRUMENTED, 'test_passes')),
                 File.read(suite.html_path(INSTRUMENTED, 'test_passes'))
  end

  def test_report_over_all_json_documents_is_written_after_the_run
    assert_equal REPORT, suite.files('html') & REPORT
    jsons = suite.files('json').to_h { |file| [file, suite.json(*file.delete_suffix('.json').split('/'))] }
    Siyousho::Report.render(jsons).each do |file, html|
      assert_equal html, File.read(File.join(suite.root, 'tmp', '仕様書', file)), file
    end
  end

  def test_run_without_a_document_writes_no_report
    run = FixtureRunner.run('screenshot_failure', env: { 'SIYOUSHO_FIXTURE_FAIL_AT' => '1' })
    assert_equal '1 runs, 0 assertions, 0 failures, 1 errors, 0 skips', run.summary, run.output
    assert_empty run.files('html')
  end

  def test_setup_and_teardown_hooks_run_in_order_around_the_body
    assert_includes suite.output,
                    'EVENTS: before_setup setup after_setup body before_teardown teardown after_teardown'
  end

  def test_failing_test_keeps_the_steps_up_to_the_failure_and_reports_its_location
    assert_equal ['a = 1', 'assert_equal 2, a'], suite.labels(INSTRUMENTED, 'test_fails_midway')
    line = FixtureRunner.line_of('suite', 'assert_equal 2, a')
    assert_match(%r{InstrumentedTests#test_fails_midway \[test/fixtures/suite\.rb:#{line}\]}, suite.output)
  end

  def test_erroring_test_keeps_the_steps_up_to_the_error_and_reports_its_location
    assert_equal ['a = 1', "raise 'boom'"], suite.labels(INSTRUMENTED, 'test_raises_midway')
    line = FixtureRunner.line_of('suite', "raise 'boom'")
    assert_match(/RuntimeError: boom\n.*suite\.rb:#{line}/, suite.output)
  end

  def test_skipped_test_produces_no_document
    refute suite.document?(INSTRUMENTED, 'test_skipped')
    refute_path_exists suite.html_path(INSTRUMENTED, 'test_skipped')
    refute_path_exists suite.images_dir(INSTRUMENTED, 'test_skipped')
  end

  def test_single_statement_and_endless_definitions
    assert_equal ['assert true'], suite.labels(INSTRUMENTED, 'test_single_statement')
    assert_equal ['assert(true)'], suite.labels(INSTRUMENTED, 'test_endless')
  end

  def test_empty_test_passes_without_a_document
    refute suite.document?(INSTRUMENTED, 'test_empty')
    refute_match(/test_empty/, suite.output)
  end

  def test_japanese_test_names
    assert_equal ['a = 1', 'assert_equal 1, a'], suite.labels(INSTRUMENTED, 'test_日本語のテスト名')
    assert_includes suite.json(INSTRUMENTED, 'test_日本語のテスト名'), '"test_name": "test_日本語のテスト名"'
  end

  def test_unsupported_bodies_are_reported_as_errors_of_that_test_only
    assert_match(%r{InstrumentedTests#test_with_rescue:\n.*rescue/ensure clauses in a test body are not supported},
                 suite.output)
    assert_match(/InstrumentedTests#test_defined_by_eval:\n.*cannot read the source of test_defined_by_eval/,
                 suite.output)
  end

  def test_each_class_gets_its_own_directory
    assert_equal ['a = 2', 'assert_equal 2, a'], suite.labels('OtherTests', 'test_passes')
    assert_equal ['a = 1', 'assert_equal 1, a'], suite.labels(INSTRUMENTED, 'test_日本語のテスト名')
  end

  def test_rails_style_block_definitions
    assert_equal ["page = 'index'", "assert_equal 'index', page"],
                 suite.labels('RailsStyleTests', 'test_visits_the_page')
  end

  def test_classes_without_the_module_are_not_touched
    refute suite.document?('PlainTests', 'test_not_instrumented')
    assert_includes suite.output, 'screenshots: 19'
  end

  def test_screenshot_failure_is_an_error_and_keeps_the_earlier_steps
    run = FixtureRunner.run('screenshot_failure', env: { 'SIYOUSHO_FIXTURE_FAIL_AT' => '2' })
    assert_equal '1 runs, 0 assertions, 0 failures, 1 errors, 0 skips', run.summary, run.output
    assert_match(/RuntimeError: screenshot unavailable \(call 2\)/, run.output)
    assert_equal [['a = 1', 'test_steps/0.png']], run.steps('ScreenshotFailureTests', 'test_steps')
  end
end
