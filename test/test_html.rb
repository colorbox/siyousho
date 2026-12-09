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
                          { 'label' => "within('form') do\n  click_on 'Go'\nend", 'image' => 'test_x/1.png' },
                          { 'label' => 'assert true', 'image' => nil }])
    assert html.start_with?('<!DOCTYPE html>')
    assert_includes html, '<meta charset="utf-8">'
    assert_includes html, '<title>PagesTest#test_日本語</title>'
    assert_includes html, '<h1>日本語</h1>'
    assert_equal ['visit root_path', "within(&#39;form&#39;) do\n  click_on &#39;Go&#39;\nend", 'assert true'],
                 html.scan(%r{<pre><code>(.*?)</code></pre>}m).flatten
    assert_equal %w[step-1 step-2 step-3], html.scan(/<li class="step card" id="([^"]+)"/).flatten
    assert_equal ['test_%E6%97%A5%E6%9C%AC%E8%AA%9E/0.png', 'test_x/1.png'], html.scan(/<img src="([^"]+)"/).flatten
  end

  def test_shows_the_page_of_a_step_and_the_screens_of_the_test
    html = render(steps: [{ 'label' => 'visit root_path', 'image' => nil },
                          { 'label' => 'click_on "Sign up"', 'image' => nil,
                            'path' => '/', 'title' => 'Home', 'screen' => 'home#index' },
                          { 'label' => 'assert_text "Sign up"', 'image' => nil,
                            'path' => '/users/new', 'title' => '', 'screen' => 'users#new' }])
    assert_equal ['home#index', 'users#new', 'home#index', 'users#new'],
                 html.scan(%r{<a class="chip" href="\.\./screens\.html#screen-\h{12}">(.*?)</a>}).flatten,
                 'the screens of the test, then the screen of each step that is on a page'
    assert_equal ['/', '/users/new'], html.scan(%r{<span class="path">(.*?)</span>}).flatten
    assert_equal ['Home'], html.scan(%r{<span class="page-title">(.*?)</span>}).flatten
  end

  def test_links_to_the_report_at_the_output_root
    links = ->(html) { html.scan(/<a href="([^"]+)"(?: aria-current="page")?>/).flatten }
    assert_equal %w[../index.html ../screens.html ../transitions.html], links.call(render(test_class: 'PagesTest'))
    assert_equal %w[../../index.html ../../screens.html ../../transitions.html],
                 links.call(render(test_class: 'Admin::UsersTest'))
  end

  def test_escapes_html_special_characters
    html = render(test_class: 'A<B>', test_name: 'test_&',
                  steps: [{ 'label' => %(x = 'a' < "b" & <b>c</b>), 'image' => 'dir/"<0>#1.png',
                            'path' => '/<p>', 'title' => '<i>t</i>', 'screen' => '<s>' }])
    assert_includes html, '<title>A&lt;B&gt;#test_&amp;</title>'
    assert_includes html, '<code>x = &#39;a&#39; &lt; &quot;b&quot; &amp; &lt;b&gt;c&lt;/b&gt;</code>'
    assert_includes html, '<img src="dir/%22%3C0%3E%231.png"'
    assert_includes html, '<span class="path">/&lt;p&gt;</span><span class="page-title">&lt;i&gt;t&lt;/i&gt;</span>'
    assert_includes html, '>&lt;s&gt;</a>'
    refute_match(/<(b|i|s|p class="x")>/, html)
  end
end
