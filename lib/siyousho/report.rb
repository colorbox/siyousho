# frozen_string_literal: true

require 'fileutils'
require 'pathname'
require_relative 'document'
require_relative 'error'
require_relative 'report/catalog'
require_relative 'report/index_page'
require_relative 'report/screens_page'
require_relative 'report/transitions_page'

module Siyousho
  # The report over all the documents of an output root, written to the root
  # itself:
  #
  #   index.html        every specification, grouped by test class
  #   screens.html      the specifications by the screen they pass through
  #   transitions.html  the diagram of the transitions between the screens,
  #                     next to the specifications
  #
  # Like the page of a test (see Html), it is made from the JSON files and
  # from nothing else, so it can be written again at any time:
  #
  #   Siyousho::Report.generate
  #
  # Tests that include Siyousho::Minitest do this when the run is over. The
  # report covers every JSON file that is there, also those of tests that
  # were not part of the last run.
  class Report
    PAGES = [IndexPage, ScreensPage, TransitionsPage].freeze

    # Writes the report for the documents below +root+ and returns the paths
    # of its pages. Nothing is written when there is no document. Files that
    # are not documents are skipped with a warning.
    def self.generate(root = Siyousho.output_root)
      root = Pathname(root)
      jsons = Dir.glob('**/*.json', base: root.to_s).sort.to_h do |path|
        [path, root.join(path).read(encoding: Encoding::UTF_8)]
      end
      render(jsons).map do |file, html|
        root.join(file).tap { |path| path.write(html) }
      end
    end

    # The pages as { file name => HTML } for +jsons+, which maps the path of
    # each JSON file relative to the output root ("PagesTest/test_x.json") to
    # its text.
    def self.render(jsons)
      documents = jsons.each_with_object({}) do |(path, json), read|
        read[path] = Document.from_json(json)
      rescue Error => e
        warn "siyousho: #{path} is not in the report: #{e.message}"
      end
      return {} if documents.empty?

      catalog = Catalog.new(documents)
      PAGES.to_h { |page| [page::FILE, page.new(catalog).to_html] }
    end
  end
end
