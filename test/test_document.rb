# frozen_string_literal: true

require 'test_helper'

# The JSON document is what siyousho records about a test; everything else is
# rendered from it. These tests pin its content, its text handling and its
# on-disk format.
class TestDocument < Minitest::Test
  def document(test_class: 'PagesTest', test_name: 'test_x', steps: [])
    Siyousho::Document.new(test_class: test_class, test_name: test_name, steps: steps)
  end

  def step(label, image = 'test_x/0.png')
    Siyousho::Step.new(label: label, image: image)
  end

  def parsed(document)
    JSON.parse(document.to_json)
  end

  # The label of a one-step document after a trip through JSON.
  def stored_label(label)
    parsed(document(steps: [step(label)])).fetch('steps').fetch(0).fetch('label')
  end

  # --- Content -------------------------------------------------------------

  def test_holds_the_test_class_the_test_name_and_the_steps
    doc = document(test_class: 'PagesTest', test_name: 'test_signing_up',
                   steps: [step('visit root_path', 'test_signing_up/0.png'),
                           step('click_on "Sign up"', 'test_signing_up/1.png')])
    assert_equal({ 'test_class' => 'PagesTest',
                   'test_name' => 'test_signing_up',
                   'steps' => [{ 'label' => 'visit root_path', 'image' => 'test_signing_up/0.png' },
                               { 'label' => 'click_on "Sign up"', 'image' => 'test_signing_up/1.png' }] },
                 parsed(doc))
  end

  def test_keys_come_in_a_fixed_order
    data = parsed(document(steps: [step('visit root_path')]))
    assert_equal %w[test_class test_name steps], data.keys
    assert_equal %w[label image], data.fetch('steps').first.keys
  end

  def test_steps_keep_the_order_they_were_recorded_in
    steps = (0..11).map { |i| step("step #{i}", "test_x/#{i}.png") }
    data = parsed(document(steps: steps))
    assert_equal((0..11).map { |i| "step #{i}" }, data.fetch('steps').map { |s| s.fetch('label') })
    assert_equal((0..11).map { |i| "test_x/#{i}.png" }, data.fetch('steps').map { |s| s.fetch('image') })
  end

  def test_document_without_steps_has_an_empty_array
    assert_equal [], parsed(document(steps: [])).fetch('steps')
  end

  def test_step_without_a_screenshot_has_a_null_image
    doc = document(steps: [step('assert true', nil)])
    assert_equal [{ 'label' => 'assert true', 'image' => nil }], parsed(doc).fetch('steps')
    assert_includes doc.to_json, '"image": null'
  end

  def test_namespaced_class_names_are_kept_whole
    assert_equal 'Admin::UsersTest', parsed(document(test_class: 'Admin::UsersTest')).fetch('test_class')
  end

  def test_title_is_derived_from_the_class_and_the_test_name_and_not_stored
    doc = document(test_class: 'Admin::UsersTest', test_name: 'test_signing_up')
    assert_equal 'Admin::UsersTest#test_signing_up', doc.title
    refute parsed(doc).key?('title')
  end

  def test_names_that_are_not_strings_are_stored_as_strings
    data = parsed(document(test_class: TestDocument, test_name: :test_x))
    assert_equal %w[TestDocument test_x], data.values_at('test_class', 'test_name')
  end

  # --- Text is stored as written ---------------------------------------------

  def test_html_special_characters_are_not_escaped
    label = %(x = 'a' < "b" & c > d </script><b>)
    doc = document(test_class: 'A<B>', test_name: 'test_&', steps: [step(label, 'dir/<0>&.png')])
    assert_equal({ 'test_class' => 'A<B>', 'test_name' => 'test_&',
                   'steps' => [{ 'label' => label, 'image' => 'dir/<0>&.png' }] }, parsed(doc))
    refute_match(/&(lt|gt|amp|quot|#39);/, doc.to_json)
  end

  def test_multi_line_labels_keep_newlines_and_indentation
    label = "within('form') do\n  fill_in 'Email', with: 'a@example.com'\n\tclick_on 'Save'\nend"
    assert_equal label, stored_label(label)
  end

  def test_heredoc_labels_keep_their_body
    label = "text = <<~TEXT\n      multi\n      line\n    TEXT"
    assert_equal label, stored_label(label)
  end

  def test_quotes_and_backslashes_round_trip
    label = 'assert_match(/\A"it\'s"\n\\\\z/, "C:\\\\dir\\t")'
    assert_equal label, stored_label(label)
  end

  def test_control_characters_round_trip
    label = "a\u0000b\u0001c\e[0m\r\n\u007f"
    assert_equal label, stored_label(label)
  end

  def test_japanese_is_stored_as_utf8_text_and_not_as_escapes
    doc = document(test_class: '注文テスト', test_name: 'test_日本語のテスト名',
                   steps: [step('click_on "保存する"', 'test_日本語のテスト名/0.png')])
    json = doc.to_json
    assert_includes json, '"test_class": "注文テスト"'
    assert_includes json, '"test_name": "test_日本語のテスト名"'
    assert_includes json, 'click_on \"保存する\"'
    assert_includes json, '"image": "test_日本語のテスト名/0.png"'
    refute_match(/\\u\h{4}/, json)
  end

  def test_characters_outside_the_basic_plane_and_unicode_line_separators_round_trip
    label = "assert_text '😀 𠮷野家'\u2028# next\u2029"
    assert_equal label, stored_label(label)
  end

  # --- The JSON is always valid UTF-8 ------------------------------------------

  def test_json_is_utf8
    json = document(test_name: 'test_日本語', steps: [step('visit root_path')]).to_json
    assert_equal Encoding::UTF_8, json.encoding
    assert_predicate json, :valid_encoding?
  end

  def test_invalid_bytes_are_replaced_instead_of_failing
    label = "assert_text 'caf\xC3'".dup.force_encoding(Encoding::UTF_8)
    refute_predicate label, :valid_encoding?
    assert_equal "assert_text 'caf\uFFFD'", stored_label(label)
  end

  def test_text_in_other_encodings_is_converted
    assert_equal 'click_on "保存"', stored_label('click_on "保存"'.encode(Encoding::EUC_JP))
    assert_equal 'click_on "保存"', stored_label('click_on "保存"'.encode(Encoding::Windows_31J))
    assert_equal 'visit root_path', stored_label('visit root_path'.encode(Encoding::US_ASCII))
  end

  def test_binary_strings_holding_utf8_are_read_as_utf8
    assert_equal 'click_on "保存"', stored_label('click_on "保存"'.b)
  end

  def test_binary_strings_holding_other_bytes_are_made_valid
    assert_equal "attach \uFFFD\uFFFD", stored_label("attach \xFF\xFE".b)
  end

  def test_names_and_image_paths_are_made_valid_too
    broken = "x\xFF".dup.force_encoding(Encoding::UTF_8)
    doc = document(test_class: broken, test_name: broken, steps: [step('a = 1', broken)])
    assert_equal({ 'test_class' => "x\uFFFD", 'test_name' => "x\uFFFD",
                   'steps' => [{ 'label' => 'a = 1', 'image' => "x\uFFFD" }] }, parsed(doc))
  end

  # --- Format --------------------------------------------------------------------

  def test_format_is_indented_json_ending_with_a_newline
    doc = document(test_class: 'PagesTest', test_name: 'test_日本語',
                   steps: [step("visit root_path\nassert_text 'ようこそ'", 'test_日本語/0.png'), step('assert true', nil)])
    assert_equal <<~JSON, doc.to_json
      {
        "test_class": "PagesTest",
        "test_name": "test_日本語",
        "steps": [
          {
            "label": "visit root_path\\nassert_text 'ようこそ'",
            "image": "test_日本語/0.png"
          },
          {
            "label": "assert true",
            "image": null
          }
        ]
      }
    JSON
  end

  def test_same_document_gives_the_same_json
    build = -> { document(steps: [step('visit root_path'), step('assert true', nil)]).to_json }
    assert_equal build.call, build.call
  end

  def test_building_the_json_leaves_the_recorded_steps_alone
    label = "assert_text 'caf\xC3'".dup.force_encoding(Encoding::UTF_8).freeze
    steps = [step(label, 'test_x/0.png').freeze].freeze
    document(steps: steps).to_json
    assert_equal "assert_text 'caf\xC3'".b, steps.first.label.b
    assert_equal 'test_x/0.png', steps.first.image
  end

  # --- Reading ---------------------------------------------------------------------

  def test_from_json_gives_back_the_same_document
    original = document(test_class: 'Admin::UsersTest', test_name: 'test_日本語',
                        steps: [step("within('form') do\n  fill_in 'Email'\nend", 'test_日本語/0.png'),
                                step(%(assert_text "<b>it's</b>" & more), nil)])
    read = Siyousho::Document.from_json(original.to_json)
    assert_equal 'Admin::UsersTest', read.test_class
    assert_equal 'test_日本語', read.test_name
    assert_equal original.steps, read.steps
    assert_equal original.to_h, read.to_h
    assert_equal original.to_json, read.to_json
  end

  def test_from_json_accepts_compact_json_in_any_key_order
    json = '{"steps":[{"image":null,"label":"a = 1"}],"test_name":"test_x","test_class":"PagesTest"}'
    read = Siyousho::Document.from_json(json)
    assert_equal 'PagesTest#test_x', read.title
    assert_equal [Siyousho::Step.new(label: 'a = 1', image: nil)], read.steps
  end

  def test_from_json_ignores_unknown_keys
    json = '{"test_class":"PagesTest","test_name":"test_x","generator":"x",' \
           '"steps":[{"label":"a = 1","image":"test_x/0.png","duration":1.5}]}'
    read = Siyousho::Document.from_json(json)
    assert_equal({ 'test_class' => 'PagesTest', 'test_name' => 'test_x',
                   'steps' => [{ 'label' => 'a = 1', 'image' => 'test_x/0.png' }] }, read.to_h)
  end

  def test_from_json_rejects_text_that_is_not_json
    ['', 'not json', '{"test_class": "PagesTest"', '<html></html>', nil].each do |text|
      error = assert_raises(Siyousho::Error, text.inspect) { Siyousho::Document.from_json(text) }
      assert_match(/\Acannot parse the document: /, error.message)
    end
  end

  INVALID_DOCUMENTS = {
    '[]' => 'not a JSON object',
    '"text"' => 'not a JSON object',
    'null' => 'not a JSON object',
    '{}' => 'test_class must be a string',
    '{"test_class":null,"test_name":"t","steps":[]}' => 'test_class must be a string',
    '{"test_class":"C","steps":[]}' => 'test_name must be a string',
    '{"test_class":"C","test_name":1,"steps":[]}' => 'test_name must be a string',
    '{"test_class":"C","test_name":"t"}' => 'steps must be an array',
    '{"test_class":"C","test_name":"t","steps":{}}' => 'steps must be an array',
    '{"test_class":"C","test_name":"t","steps":["a = 1"]}' => 'a step must be an object',
    '{"test_class":"C","test_name":"t","steps":[{"image":"0.png"}]}' => 'label must be a string',
    '{"test_class":"C","test_name":"t","steps":[{"label":["a"],"image":null}]}' => 'label must be a string',
    '{"test_class":"C","test_name":"t","steps":[{"label":"a = 1","image":0}]}' => 'image must be a string or null'
  }.freeze

  def test_from_json_rejects_json_of_the_wrong_shape
    INVALID_DOCUMENTS.each do |json, problem|
      error = assert_raises(Siyousho::Error, json) { Siyousho::Document.from_json(json) }
      assert_equal "invalid document: #{problem}", error.message, json
    end
  end
end
