# frozen_string_literal: true

require 'test_helper'
require 'tmpdir'

# The report over all documents. What it works out from them (the screens,
# the transitions and where they are laid out) is tested on the catalog and
# the graph; the pages themselves only for their structure and escaping.
class TestReport < Minitest::Test
  # [label, screen] pairs; a nil screen is a step that is not on a page.
  def json(test_class, test_name, steps)
    Siyousho::Document.new(
      test_class: test_class, test_name: test_name,
      steps: steps.each_with_index.map do |(label, screen), index|
        Siyousho::Step.new(label: label, image: "#{test_name}/#{index}.png", screen: screen,
                           path: screen && "/#{screen}", title: screen && "Title of #{screen}")
      end
    ).to_json
  end

  # Two tests through home, the sign-up form and the dashboard, and one on a
  # page of its own.
  def jsons
    { 'PagesTest/test_signing_up.json' =>
        json('PagesTest', 'test_signing_up',
             [['visit root_path', nil], ['click_on "Sign up"', 'home'], ['fill_in "Email"', 'users#new'],
              ['click_on "Create"', 'users#new'], ['assert_text "Welcome"', 'dashboard']]),
      'PagesTest/test_going_back.json' =>
        json('PagesTest', 'test_going_back',
             [['visit sign_up_path', nil], ['click_on "Home"', 'users#new'], ['click_on "Sign up"', 'home'],
              ['assert_text "Sign up"', 'users#new']]),
      'Admin/UsersTest/test_listing.json' =>
        json('Admin::UsersTest', 'test_listing', [['visit admin_users_path', nil], ['assert_text "Users"', 'admin']]) }
  end

  def catalog(sources = jsons)
    Siyousho::Report::Catalog.new(sources.transform_values { |text| Siyousho::Document.from_json(text) })
  end

  def render(sources = jsons)
    Siyousho::Report.render(sources)
  end

  # --- Catalog -----------------------------------------------------------------

  def test_specs_are_the_documents_ordered_by_class_and_name
    assert_equal([%w[Admin::UsersTest test_listing], %w[PagesTest test_going_back], %w[PagesTest test_signing_up]],
                 catalog.specs.map { |spec| [spec.test_class, spec.test_name] })
  end

  def test_spec_paths_are_relative_to_the_output_root
    spec = catalog.specs.first
    assert_equal 'Admin/UsersTest/test_listing.html', spec.page_path
    assert_equal 'Admin/UsersTest/test_listing/1.png', spec.thumbnail, 'the last screenshot stands for the test'
    top_level = catalog('test_x.json' => json('', 'test_x', [['a = 1', 'home']])).specs.first
    assert_equal %w[test_x.html test_x/0.png], [top_level.page_path, top_level.thumbnail]
  end

  def test_screens_are_every_screen_a_step_is_on_ordered_by_name
    assert_equal %w[admin dashboard home users#new], catalog.screens.map(&:name)
  end

  def test_screen_knows_the_steps_of_each_spec_that_ran_on_it
    screen = catalog.screens.find { |candidate| candidate.name == 'users#new' }
    assert_equal([['test_going_back', 1, ['click_on "Home"']],
                  ['test_going_back', 3, ['assert_text "Sign up"']],
                  ['test_signing_up', 2, ['fill_in "Email"', 'click_on "Create"']]],
                 screen.visits.map { |visit| [visit.spec.test_name, visit.index, visit.steps.map(&:label)] })
    assert_equal %w[test_going_back test_signing_up], screen.specs.map(&:test_name)
    assert_equal ['/users#new'], screen.paths
    assert_equal ['Title of users#new'], screen.titles
    assert_equal 'PagesTest/test_going_back/1.png', screen.image_path
  end

  def test_steps_that_are_not_on_a_page_belong_to_no_screen
    steps = catalog.screens.flat_map(&:visits).flat_map(&:steps)
    assert_equal 8, steps.size
    refute_includes steps.map(&:label), 'visit root_path'
  end

  def test_transitions_are_the_changes_of_screen_with_the_statement_before_the_change
    assert_equal [['home', 'users#new', [['test_going_back', 2, 'click_on "Sign up"'],
                                         ['test_signing_up', 1, 'click_on "Sign up"']]],
                  ['users#new', 'dashboard', [['test_signing_up', 3, 'click_on "Create"']]],
                  ['users#new', 'home', [['test_going_back', 1, 'click_on "Home"']]]],
                 (catalog.transitions.map do |transition|
                   [transition.from, transition.to,
                    transition.triggers.map { |trigger| [trigger.spec.test_name, trigger.index, trigger.label] }]
                 end)
    assert_equal %w[home], catalog.transitions_to('users#new').map(&:from)
    assert_equal %w[dashboard home], catalog.transitions_from('users#new').map(&:to)
  end

  def test_steps_off_the_page_between_two_screens_do_not_hide_the_transition
    found = catalog('T/test_x.json' => json('T', 'test_x', [%w[a one], ['b', nil], %w[c two], ['d', nil],
                                                            %w[e two]])).transitions
    assert_equal([%w[one two]], found.map { |transition| [transition.from, transition.to] })
    assert_equal([[1, 'b']], found.first.triggers.map { |trigger| [trigger.index, trigger.label] })
  end

  def test_entries_are_the_screens_that_specs_start_on
    assert_equal ['admin', 'users#new', 'home'], catalog.entries
  end

  def test_documents_without_pages_give_specs_without_screens
    old = '{"test_class":"T","test_name":"test_old","steps":[{"label":"a = 1","image":"test_old/0.png"}]}'
    found = catalog('T/test_old.json' => old)
    assert_equal 1, found.specs.size
    assert_empty found.screens
    assert_empty found.transitions
    assert_empty found.entries
  end

  # --- Graph -------------------------------------------------------------------

  def graph(names, pairs, entries: [])
    Siyousho::Report::Graph.new(names, pairs, entries: entries)
  end

  def columns(graph)
    graph.nodes.group_by(&:column).sort.map { |_, nodes| nodes.sort_by(&:y).map(&:name) }
  end

  def test_screens_are_placed_in_columns_by_their_distance_from_where_the_flow_starts
    laid_out = graph(%w[a b c d e], [%w[a b], %w[a c], %w[b d], %w[c d], %w[d a]])
    assert_equal [%w[a e], %w[b c], %w[d]], columns(laid_out)
  end

  def test_screens_that_are_only_on_cycles_start_from_an_entry
    assert_equal [%w[b], %w[c], %w[a]], columns(graph(%w[a b c], [%w[a b], %w[b c], %w[c a]], entries: %w[b]))
    assert_equal [%w[a], %w[b], %w[c]], columns(graph(%w[a b c], [%w[a b], %w[b c], %w[c a]]))
  end

  def test_screens_of_a_column_are_ordered_like_the_screens_that_lead_to_them
    laid_out = graph(%w[a b x y], [%w[a y], %w[b x]])
    assert_equal [%w[a b], %w[y x]], columns(laid_out)
  end

  def test_boxes_do_not_overlap_and_fit_into_the_diagram
    laid_out = graph(%w[a b c d e 日本語の長い画面名], [%w[a b], %w[a c], %w[b d], %w[c d], %w[d a], %w[c 日本語の長い画面名]])
    laid_out.nodes.combination(2) do |one, other|
      apart = one.right <= other.x || other.right <= one.x || one.bottom <= other.y || other.bottom <= one.y
      assert apart, "#{one.name} and #{other.name} overlap"
    end
    laid_out.nodes.each do |node|
      assert_operator node.right, :<=, laid_out.width, node.name
      assert_operator node.bottom, :<=, laid_out.height, node.name
    end
    wide = laid_out.node('日本語の長い画面名')
    assert_operator wide.width, :>, laid_out.node('a').width
  end

  def test_every_transition_is_a_path_between_its_two_boxes
    laid_out = graph(%w[a b c d], [%w[a b], %w[b a], %w[b c], %w[c a], %w[a d], %w[d b], %w[a a]])
    assert_equal([%w[a b], %w[b a], %w[b c], %w[c a], %w[a d], %w[d b]], laid_out.edges.map do |edge|
      [edge.from, edge.to]
    end)
    laid_out.edges.each do |edge|
      numbers = edge.path.scan(/-?\d+(?:\.\d+)?/).map(&:to_f)
      from = laid_out.node(edge.from)
      to = laid_out.node(edge.to)
      assert_match(/\AM[\d. ]+ [CL]/, edge.path)
      assert_includes [from.x, from.right], numbers[0], "#{edge.from} -> #{edge.to} starts at a side of #{edge.from}"
      assert_includes [to.x, to.right], numbers[-2], "#{edge.from} -> #{edge.to} ends at a side of #{edge.to}"
      assert_operator numbers.each_slice(2).map(&:last).max, :<=, laid_out.height
    end
  end

  def test_transitions_in_both_directions_are_drawn_apart
    laid_out = graph(%w[a b], [%w[a b], %w[b a]])
    assert_equal 2, laid_out.edges.map(&:path).uniq.size
  end

  def test_graph_without_screens_is_empty
    empty = graph([], [])
    assert_empty empty.nodes
    assert_empty empty.edges
  end

  # --- Pages -------------------------------------------------------------------

  def test_renders_the_three_pages
    pages = render
    assert_equal %w[index.html screens.html transitions.html], pages.keys
    pages.each do |file, html|
      assert html.start_with?('<!DOCTYPE html>'), file
      assert_includes html, '<meta charset="utf-8">', file
      assert_equal [file], html.scan(/<a href="([^"]+)" aria-current="page">/).flatten, file
    end
  end

  def test_index_lists_every_spec_by_class_with_a_link_and_its_screens
    html = render.fetch('index.html')
    assert_equal ['Admin::UsersTest', 'PagesTest'], html.scan(/<h2>(.*?)<span/).flatten
    assert_equal [['Admin/UsersTest/test_listing.html', 'listing'], ['PagesTest/test_going_back.html', 'going back'],
                  ['PagesTest/test_signing_up.html', 'signing up']],
                 html.scan(%r{<a class="name" href="([^"]+)">(.*?)</a>})
    assert_includes html, '<img src="PagesTest/test_signing_up/4.png"'
    assert_includes html, '3 仕様 ・ 4 画面 ・ 11 ステップ'
    assert_equal %w[admin users#new home users#new home users#new dashboard],
                 html.scan(%r{class="chip"[^>]*>(.*?)</a>}).flatten
  end

  def test_screens_page_has_a_section_per_screen_with_the_statements_that_run_on_it
    html = render.fetch('screens.html')
    assert_equal %w[admin dashboard home users#new], html.scan(%r{<h2>(.*?)</h2>}).flatten
    section = html[%r{<section class="screen card" id="screen-\h{12}">\n<h2>users#new.*?</section>}m]
    assert_equal [['PagesTest/test_going_back.html#step-2', 'PagesTest › going back'],
                  ['PagesTest/test_signing_up.html#step-3', 'PagesTest › signing up']],
                 section.scan(%r{<li><a href="([^"]+)">(.*?)</a>})
    assert_equal [['2', 'click_on &quot;Home&quot;'], ['4', 'assert_text &quot;Sign up&quot;'],
                  ['3', 'fill_in &quot;Email&quot;'], ['4', 'click_on &quot;Create&quot;']],
                 section.scan(%r{<li value="(\d+)"><pre><code>(.*?)</code></pre></li>})
    assert_includes section, '<img src="PagesTest/test_going_back/1.png"'
    assert_equal %w[home dashboard home], section.scan(%r{<a class="chip" href="screens[^>]*>(.*?)</a>}).flatten
  end

  def test_transitions_page_draws_every_screen_and_transition_and_lists_their_specs
    html = render.fetch('transitions.html')
    nodes = html.scan(%r{<g class="node[^"]*" data-select="(screen-\h{12})".*?<text[^>]*>(.*?)</text>}).to_h
    edges = html.scan(/<g class="edge" data-select="(transition-\h{12})"/).flatten
    assert_equal %w[admin users#new dashboard home], nodes.values
    assert_equal 3, edges.uniq.size
    assert_equal ['all', *nodes.keys.sort, *edges.sort], html.scan(/<section data-panel="([^"]+)"/).flatten.sort
    panel = html[%r{<section data-panel="#{edges.first}">.*?</section>}m]
    assert_equal ['PagesTest/test_going_back.html#step-3', 'PagesTest/test_signing_up.html#step-2'],
                 panel.scan(/<li><a href="([^"]+)"/).flatten
    assert_equal ['click_on &quot;Sign up&quot;'] * 2, panel.scan(%r{<pre class="trigger"><code>(.*?)</code>}).flatten
  end

  def test_anchors_of_a_screen_are_the_same_on_every_page
    page = Siyousho::Html.render(jsons.fetch('PagesTest/test_signing_up.json'))
    anchor = page[/screens\.html#(screen-\h{12})">users#new</, 1]
    assert_includes render.fetch('screens.html'), %(<section class="screen card" id="#{anchor}">\n<h2>users#new</h2>)
    assert_includes render.fetch('screens.html'), %(href="transitions.html##{anchor}")
    assert_match(/data-select="#{anchor}".*?>users#new</, render.fetch('transitions.html'))
  end

  def test_pages_without_screens_say_so
    old = { 'T/test_old.json' => '{"test_class":"T","test_name":"test_old","steps":[{"label":"a = 1"}]}' }
    pages = render(old)
    assert_includes pages.fetch('index.html'), 'T/test_old.html'
    assert_includes pages.fetch('screens.html'), '画面の記録がありません'
    assert_includes pages.fetch('transitions.html'), '画面の記録がありません'
    refute_includes pages.fetch('transitions.html'), '<svg'
  end

  def test_names_are_escaped_and_file_paths_are_urls
    source = { 'A_B/test_a#b 50%.json' =>
                 json('A<B>', 'test_a#b 50%', [['x = "<b>"', '<i>one</i>'], ['y = 1 & 2', 'two&']]) }
    pages = render(source)
    pages.each_value do |html|
      refute_match(/<(b|i)>/, html)
      assert_includes html, 'A_B/test_a%23b%2050%25.html'
    end
    assert_includes pages.fetch('index.html'), 'A&lt;B&gt;'
    assert_includes pages.fetch('index.html'), '<img src="A_B/test_a%23b%2050%25/1.png"'
    assert_includes pages.fetch('screens.html'), '<h2>&lt;i&gt;one&lt;/i&gt;</h2>'
    assert_includes pages.fetch('transitions.html'), '<code>x = &quot;&lt;b&gt;&quot;</code>'
  end

  # --- Files ---------------------------------------------------------------------

  def with_root(sources)
    Dir.mktmpdir('siyousho') do |dir|
      root = Pathname(dir)
      sources.each do |path, text|
        root.join(path).dirname.mkpath
        root.join(path).write(text)
      end
      yield root
    end
  end

  def test_generate_writes_the_pages_rendered_from_the_json_files_into_the_root
    with_root(jsons) do |root|
      written = Siyousho::Report.generate(root)
      assert_equal %w[index.html screens.html transitions.html].map { |file| root.join(file) }, written
      render.each { |file, html| assert_equal html, root.join(file).read, file }
    end
  end

  def test_generate_uses_the_output_root_by_default
    with_root(jsons) do |root|
      Siyousho.output_root = root
      Siyousho::Report.generate
      assert_path_exists root.join('index.html')
    end
  ensure
    Siyousho.output_root = nil
  end

  def test_generate_writes_nothing_without_documents
    with_root({}) do |root|
      assert_empty Siyousho::Report.generate(root)
      assert_empty root.children
    end
    assert_empty Siyousho::Report.generate(File.join(Dir.tmpdir, 'siyousho-no-such-directory'))
  end

  def test_files_that_are_not_documents_are_left_out_with_a_warning
    sources = jsons.merge('package.json' => '{"name":"x"}', 'PagesTest/broken.json' => '{')
    with_root(sources) do |root|
      _out, err = capture_io { Siyousho::Report.generate(root) }
      assert_equal render.fetch('index.html'), root.join('index.html').read
      assert_match(/siyousho: package\.json is not in the report: invalid document: test_class must be a string/, err)
      assert_match(%r{siyousho: PagesTest/broken\.json is not in the report: cannot parse the document}, err)
    end
  end
end
