# frozen_string_literal: true

require 'fileutils'
require 'pathname'
require_relative 'document'
require_relative 'html'

module Siyousho
  # Collects the steps of one test, takes a screenshot for each of them and
  # writes the document when the test finishes: first as JSON, then the HTML
  # page rendered from that JSON. One instance per test run.
  #
  # Output layout, relative to +root+:
  #   <TestClass>/<test_name>.json
  #   <TestClass>/<test_name>.html
  #   <TestClass>/<test_name>/0.png, 1.png, ...
  class Recorder
    UNSAFE_CHARS = %r{[/\\:*?"<>|\x00-\x1f]}

    attr_reader :steps, :json_path, :html_path, :images_dir

    # +screenshot+ is called with the path to save each screenshot to, and
    # +page+ returns the page (see Page) the browser is showing.
    def initialize(test_class_name:, test_name:, root:,
                   screenshot: Siyousho.method(:take_screenshot), page: Siyousho.method(:current_page))
      @test_class_name = test_class_name
      @test_name = test_name
      @screenshot = screenshot
      @page = page
      base = Pathname(root).join(*test_class_name.to_s.split('::').map { |part| sanitize(part) })
      @json_path = base.join("#{sanitize(test_name)}.json")
      @html_path = base.join("#{sanitize(test_name)}.html")
      @images_dir = base.join(sanitize(test_name))
      @steps = []
    end

    # Removes the output of a previous run of the same test.
    def prepare
      FileUtils.rm_rf([@json_path, @html_path, @images_dir])
    end

    # Takes a screenshot and records +label+ as the next step, together with
    # the page the screenshot shows.
    def step(label)
      FileUtils.mkdir_p(@images_dir)
      image = @images_dir.join("#{@steps.size}.png")
      @screenshot.call(image)
      page = @page.call
      @steps << Step.new(label: label, image: "#{@images_dir.basename}/#{image.basename}",
                         path: page.path, title: page.title, screen: page.screen)
    end

    # Writes the document, unless the test was skipped or recorded no steps.
    # The HTML is rendered from the JSON text, not from the recorded steps.
    def finish(skipped: false)
      if skipped
        FileUtils.rm_rf(@images_dir)
        return
      end
      return if @steps.empty?

      json = Document.new(test_class: @test_class_name, test_name: @test_name, steps: @steps).to_json
      FileUtils.mkdir_p(@json_path.dirname)
      File.write(@json_path, json)
      File.write(@html_path, Html.render(json))
    end

    private

    def sanitize(name)
      name.to_s.gsub(UNSAFE_CHARS, '_')
    end
  end
end
