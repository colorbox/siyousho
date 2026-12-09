# frozen_string_literal: true

require 'pathname'
require_relative 'siyousho/version'
require_relative 'siyousho/error'
require_relative 'siyousho/instrumenter'
require_relative 'siyousho/page'
require_relative 'siyousho/document'
require_relative 'siyousho/html'
require_relative 'siyousho/report'
require_relative 'siyousho/recorder'
require_relative 'siyousho/minitest'

# Generates a specification document from Minitest system tests: a JSON file
# listing every statement with the screenshot taken before it, and an HTML
# page rendered from that JSON. After the run, a report over all the JSON
# files is written next to them: the list of specifications, the screens they
# pass through and the transitions between those screens (see Report).
#
# Nothing is recorded unless the test run asks for it (see Siyousho.enabled?):
#
#   SIYOUSHO=1 bin/rails test:system
#
#   class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
#     # Rails system tests are recorded without further setup.
#   end
#
#   class CheckoutTest < Minitest::Test
#     include Siyousho::Minitest # any other Capybara-driven test class
#   end
module Siyousho
  # The values of the SIYOUSHO environment variable that leave it off.
  OFF = ['', '0', 'false', 'no', 'off'].freeze

  class << self
    attr_writer :output_root

    # Turns the recording on or off, whatever the environment says.
    attr_writer :enabled

    # Whether tests are recorded. Off by default: a test run only writes the
    # documents and the report when the SIYOUSHO environment variable is set
    # (to anything but "", "0", "false", "no" or "off"), or after
    # Siyousho.enabled = true.
    def enabled?
      return @enabled unless @enabled.nil?

      !OFF.include?(ENV.fetch('SIYOUSHO', '').strip.downcase)
    end

    # Names the screen shown at a path: called with the path ("/users/1"), it
    # returns the name the report groups by ("users#show"), or nil for the
    # default name (see Page).
    #
    #   Siyousho.screen_resolver = ->(path) { 'user' if path.start_with?('/users/') }
    attr_accessor :screen_resolver

    # Directory the documents are written to. Defaults to
    # Rails.root/tmp/仕様書, or ./tmp/仕様書 outside Rails.
    def output_root
      @output_root ||= default_output_root
    end

    # Saves a screenshot of the current Capybara session to +path+.
    def take_screenshot(path)
      Capybara.current_session.save_screenshot(path.to_s)
    end

    # The page the current Capybara session is showing.
    def current_page
      session = Capybara.current_session
      Page.at(session.current_url, session.title, resolver: screen_resolver)
    end

    private

    def default_output_root
      base = defined?(Rails.root) && Rails.root ? Pathname(Rails.root) : Pathname.pwd
      base.join('tmp', '仕様書')
    end
  end
end

if defined?(ActiveSupport.on_load)
  ActiveSupport.on_load(:action_dispatch_system_test_case) { include Siyousho::Minitest }
end
