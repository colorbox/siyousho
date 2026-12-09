# frozen_string_literal: true

require 'test_helper'

# The page a step is on, as read from the browser's URL and title, and the
# name of its screen.
class TestPage < Minitest::Test
  # Stands in for Rails.application.routes: knows "METHOD path" => route.
  class FakeRoutes
    attr_reader :asked

    def initialize(routes)
      @routes = routes
      @asked = []
    end

    def recognize_path(path, method:)
      @asked << [method, path]
      @routes.fetch("#{method.to_s.upcase} #{path}") { raise ArgumentError, "No route matches #{path.inspect}" }
    end
  end

  def page(url, title = 'Title', **)
    Siyousho::Page.at(url, title, **)
  end

  # --- Path --------------------------------------------------------------------

  def test_path_is_the_path_of_the_url_without_query_and_fragment
    assert_equal '/users/1/edit', page('http://127.0.0.1:3000/users/1/edit').path
    assert_equal '/users', page('https://example.com/users?page=2&q=a#list').path
    assert_equal '/', page('http://example.com').path
    assert_equal '/', page('http://example.com/?x=1').path
    assert_equal '/注文/1', page('http://example.com/注文/1').path
  end

  def test_browser_that_is_not_on_a_web_page_has_no_page
    ['about:blank', 'data:,', 'chrome://version/', 'file:///tmp/x.html', '', nil].each do |url|
      assert_equal Siyousho::Page.new(path: nil, title: nil, screen: nil), page(url), url.inspect
    end
  end

  def test_title_is_kept_as_the_browser_reports_it
    assert_equal '注文 <1>', page('http://example.com/', '注文 <1>').title
    assert_equal '', page('http://example.com/', '').title
    assert_equal '', page('http://example.com/', nil).title
  end

  # --- Screen ------------------------------------------------------------------

  def test_screen_is_the_path_without_rails
    refute defined?(Rails), 'this test assumes Rails is not loaded'
    assert_equal '/users/1', page('http://example.com/users/1?tab=a').screen
  end

  def test_screen_is_the_rails_route_of_the_path
    routes = FakeRoutes.new('GET /users/1' => { controller: 'users', action: 'show', id: '1' },
                            'GET /admin/users' => { controller: 'admin/users', action: 'index' })
    assert_equal 'users#show', Siyousho::Screen.name_for('/users/1', routes: routes)
    assert_equal 'admin/users#index', Siyousho::Screen.name_for('/admin/users', routes: routes)
  end

  def test_page_without_a_get_route_is_the_route_of_another_method
    routes = FakeRoutes.new('POST /orders' => { controller: 'orders', action: 'create' })
    assert_equal 'orders#create', Siyousho::Screen.name_for('/orders', routes: routes)
    assert_equal [[:get, '/orders'], [:post, '/orders']], routes.asked
  end

  def test_path_without_a_route_is_its_own_screen
    assert_equal '/rails/info', Siyousho::Screen.name_for('/rails/info', routes: FakeRoutes.new({}))
  end

  def test_resolver_names_the_screen_and_falls_back_to_the_default_with_nil
    resolver = ->(path) { 'user' if path.start_with?('/users/') }
    assert_equal 'user', page('http://example.com/users/1', resolver: resolver).screen
    assert_equal '/about', page('http://example.com/about', resolver: resolver).screen
    assert_equal 'home', page('http://example.com/', resolver: ->(_path) { :home }).screen
  end

  # --- The current session ---------------------------------------------------------

  def test_current_page_reads_the_capybara_session_and_uses_the_configured_resolver
    run = FixtureRunner.run('current_page')
    assert_predicate run.status, :success?, run.output
    assert_includes run.output, 'default: ["/fixture", "Fixture", "/fixture"]'
    assert_includes run.output, 'resolver: ["/fixture", "Fixture", "screen of /fixture"]'
  end
end
