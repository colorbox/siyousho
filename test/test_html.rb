# frozen_string_literal: true

require 'test_helper'

# The HTML page is a rendering of the JSON document, whose content is tested
# in test_document.rb. Only what the page itself adds is checked here.
class TestHtml < Minitest::Test
  def render(test_class: 'PagesTest', test_name: 'test_x', steps: [])
    Siyousho::Html.render(JSON.generate('test_class' => test_class, 'test_name' => test_name, 'steps' => steps))
  end

  def test_renders_the_title_and_each_step_with_its_screenshot
    html = render(test_name: 'test_日本語',
                  steps: [{ 'label' => 'visit root_path', 'image' => 'test_日本語/0.png' },
                          { 'label' => "within('form') do\n  click_on 'Go'\nend", 'image' => 'test_日本語/1.png' },
                          { 'label' => 'assert true', 'image' => nil }])
    assert html.start_with?('<!DOCTYPE html>')
    assert_includes html, '<meta charset="utf-8">'
    assert_includes html, '<title>PagesTest#test_日本語</title>'
    assert_equal ['visit root_path', "within(&#39;form&#39;) do\n  click_on &#39;Go&#39;\nend", 'assert true'],
                 html.scan(%r{<h2><code>(.*?)</code></h2>}m).flatten
    assert_equal ['test_日本語/0.png', 'test_日本語/1.png'], html.scan(/<img src="([^"]+)"/).flatten
  end

  def test_escapes_html_special_characters
    html = render(test_class: 'A<B>', test_name: 'test_&',
                  steps: [{ 'label' => %(x = 'a' < "b" & <b>c</b>), 'image' => 'dir/"<0>.png' }])
    assert_includes html, '<title>A&lt;B&gt;#test_&amp;</title>'
    assert_includes html, '<code>x = &#39;a&#39; &lt; &quot;b&quot; &amp; &lt;b&gt;c&lt;/b&gt;</code>'
    assert_includes html, '<img src="dir/&quot;&lt;0&gt;.png"'
    refute_includes html, '<b>'
  end
end
