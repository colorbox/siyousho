# frozen_string_literal: true

require 'test_helper'
require 'tmpdir'

class TestRecorder < Minitest::Test
  PNG_HEADER = "\x89PNG\r\n\x1a\n".b

  def setup
    @root = Pathname(Dir.mktmpdir('siyousho'))
    @shots = []
  end

  def teardown
    FileUtils.rm_rf(@root)
  end

  def recorder(test_class_name: 'PagesTest', test_name: 'test_x', screenshot: method(:fake_screenshot),
               page: -> { Siyousho::Page.new })
    Siyousho::Recorder.new(test_class_name: test_class_name, test_name: test_name, root: @root,
                           screenshot: screenshot, page: page)
  end

  # A step as it is stored when the browser is not on a page.
  def stored(label, image)
    { 'label' => label, 'image' => image, 'path' => nil, 'title' => nil, 'screen' => nil }
  end

  def fake_screenshot(path)
    @shots << path
    FileUtils.mkdir_p(File.dirname(path))
    File.binwrite(path, PNG_HEADER)
  end

  def document(rec)
    JSON.parse(rec.json_path.read)
  end

  def test_output_layout_is_class_directory_test_json_test_html_and_test_directory
    rec = recorder(test_class_name: 'Admin::UsersTest', test_name: 'test_signing_up')
    assert_equal @root.join('Admin', 'UsersTest', 'test_signing_up.json'), rec.json_path
    assert_equal @root.join('Admin', 'UsersTest', 'test_signing_up.html'), rec.html_path
    assert_equal @root.join('Admin', 'UsersTest', 'test_signing_up'), rec.images_dir
  end

  def test_sanitizes_unsafe_characters_in_paths_and_keeps_unicode
    rec = recorder(test_class_name: 'A:B', test_name: 'test_visit_/users?x=1 日本語')
    assert_equal @root.join('A_B', 'test_visit__users_x=1 日本語.json'), rec.json_path
    assert_equal @root.join('A_B', 'test_visit__users_x=1 日本語.html'), rec.html_path
    assert_equal @root.join('A_B', 'test_visit__users_x=1 日本語'), rec.images_dir
  end

  def test_json_keeps_the_real_names_and_refers_to_the_sanitized_image_directory
    rec = recorder(test_class_name: 'A:B', test_name: 'test_visit_/users?x=1 日本語')
    rec.step('visit "/users?x=1"')
    rec.finish
    assert_equal({ 'test_class' => 'A:B', 'test_name' => 'test_visit_/users?x=1 日本語',
                   'steps' => [stored('visit "/users?x=1"', 'test_visit__users_x=1 日本語/0.png')] },
                 document(rec))
  end

  def test_each_step_takes_a_numbered_screenshot_relative_to_the_document
    rec = recorder
    rec.step('visit root_path')
    rec.step('click_on "Go"')
    assert_equal [@root.join('PagesTest', 'test_x', '0.png'), @root.join('PagesTest', 'test_x', '1.png')], @shots
    assert_equal ['test_x/0.png', 'test_x/1.png'], rec.steps.map(&:image)
    assert_equal ['visit root_path', 'click_on "Go"'], rec.steps.map(&:label)
  end

  def test_finish_writes_the_json_document_of_the_test
    rec = recorder(test_class_name: 'Admin::UsersTest', test_name: 'test_signing_up')
    rec.step('visit root_path')
    rec.step("within('form') do\n  click_on \"Go\"\nend")
    rec.finish
    assert_equal({ 'test_class' => 'Admin::UsersTest', 'test_name' => 'test_signing_up',
                   'steps' => [stored('visit root_path', 'test_signing_up/0.png'),
                               stored("within('form') do\n  click_on \"Go\"\nend", 'test_signing_up/1.png')] },
                 document(rec))
  end

  def test_each_step_records_the_page_at_the_time_of_its_screenshot
    pages = [Siyousho::Page.new,
             Siyousho::Page.new(path: '/', title: 'Home', screen: 'home#index'),
             Siyousho::Page.new(path: '/users/new', title: '登録', screen: 'users#new')]
    asked = []
    rec = recorder(page: lambda {
      asked << @shots.size
      pages.shift
    })
    ['visit root_path', 'click_on "Sign up"', 'fill_in "Email", with: "a@example.com"'].each { |label| rec.step(label) }
    rec.finish
    assert_equal [1, 2, 3], asked, 'the page is read once per step, after the screenshot'
    assert_equal([[nil, nil, nil], ['/', 'Home', 'home#index'], ['/users/new', '登録', 'users#new']],
                 document(rec).fetch('steps').map { |step| step.values_at('path', 'title', 'screen') })
  end

  def test_step_whose_page_cannot_be_read_is_an_error_and_is_not_recorded
    rec = recorder(page: -> { raise 'no window' })
    error = assert_raises(RuntimeError) { rec.step('visit root_path') }
    assert_equal 'no window', error.message
    assert_empty rec.steps
  end

  def test_every_image_in_the_json_is_a_screenshot_next_to_the_json_file
    rec = recorder
    3.times { |i| rec.step("step #{i}") }
    rec.finish
    images = document(rec).fetch('steps').map { |step| step.fetch('image') }
    assert_equal ['test_x/0.png', 'test_x/1.png', 'test_x/2.png'], images
    images.each { |image| assert_equal PNG_HEADER, rec.json_path.dirname.join(image).binread }
  end

  def test_json_file_is_utf8_text
    rec = recorder(test_name: 'test_日本語')
    rec.step('click_on "保存する"')
    rec.finish
    bytes = rec.json_path.binread
    assert_predicate bytes.dup.force_encoding(Encoding::UTF_8), :valid_encoding?
    assert_includes bytes, '"test_name": "test_日本語"'.b
    assert_includes bytes, 'click_on \"保存する\"'.b
  end

  def test_json_is_written_even_with_a_non_utf8_default_encoding
    external = Encoding.default_external
    silence_warnings { Encoding.default_external = Encoding::US_ASCII }
    rec = recorder(test_name: 'test_日本語')
    rec.step('click_on "保存する"')
    rec.finish
    assert_equal 'test_日本語', JSON.parse(rec.json_path.read(encoding: Encoding::UTF_8)).fetch('test_name')
  ensure
    silence_warnings { Encoding.default_external = external }
  end

  def test_html_is_rendered_from_the_json_file
    rec = recorder
    rec.step('visit root_path')
    rec.finish
    assert_equal Siyousho::Html.render(rec.json_path.read), rec.html_path.read
  end

  def test_finish_without_steps_writes_nothing
    rec = recorder
    rec.finish
    refute_path_exists rec.json_path
    refute_path_exists rec.html_path
    refute_path_exists rec.images_dir
  end

  def test_finish_of_a_skipped_test_writes_nothing_and_discards_its_screenshots
    rec = recorder
    rec.step('skip "later"')
    rec.finish(skipped: true)
    refute_path_exists rec.json_path
    refute_path_exists rec.html_path
    refute_path_exists rec.images_dir
  end

  def test_prepare_removes_the_output_of_a_previous_run
    previous = recorder
    3.times { |i| previous.step("step #{i}") }
    previous.finish
    rec = recorder
    rec.prepare
    refute_path_exists rec.json_path
    refute_path_exists rec.html_path
    refute_path_exists rec.images_dir
    rec.step('only step')
    rec.finish
    assert_equal [stored('only step', 'test_x/0.png')], document(rec).fetch('steps')
    assert_equal(['0.png'], rec.images_dir.children.map { |path| path.basename.to_s })
  end

  def test_prepare_leaves_the_documents_of_other_tests
    other = recorder(test_name: 'test_y')
    other.step('visit root_path')
    other.finish
    recorder.prepare
    assert_path_exists other.json_path
    assert_path_exists other.html_path
    assert_path_exists other.images_dir.join('0.png')
  end

  def test_screenshot_errors_propagate
    rec = recorder(screenshot: ->(_path) { raise 'no driver' })
    error = assert_raises(RuntimeError) { rec.step('visit root_path') }
    assert_equal 'no driver', error.message
    assert_empty rec.steps
  end

  def test_step_whose_screenshot_failed_is_not_in_the_json
    calls = 0
    rec = recorder(screenshot: lambda { |path|
      raise 'no driver' if (calls += 1) == 2

      fake_screenshot(path)
    })
    rec.step('visit root_path')
    assert_raises(RuntimeError) { rec.step('click_on "Go"') }
    rec.finish
    assert_equal [stored('visit root_path', 'test_x/0.png')], document(rec).fetch('steps')
  end

  private

  def silence_warnings
    verbose = $VERBOSE
    $VERBOSE = nil
    yield
  ensure
    $VERBOSE = verbose
  end
end
