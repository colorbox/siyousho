# frozen_string_literal: true

require 'erb'
require_relative 'document'

module Siyousho
  # Renders the HTML page of one test from its JSON document. The JSON text is
  # the only input, so the page never shows anything the JSON does not hold.
  class Html
    STYLE = <<~CSS
      body { font-family: sans-serif; margin: 2rem; }
      h2 code { white-space: pre-wrap; }
      img { max-width: 1000px; width: auto; height: auto; border: 1px solid #ccc; }
    CSS

    # +json+ is the text of a document (see Document#to_json).
    def self.render(json)
      new(Document.from_json(json)).to_html
    end

    private_class_method :new

    def initialize(document)
      @document = document
    end

    def to_html
      <<~HTML
        <!DOCTYPE html>
        <html>
        <head>
        <meta charset="utf-8">
        <title>#{h(@document.title)}</title>
        <style>
        #{STYLE.chomp}
        </style>
        </head>
        <body>
        <h1>#{h(@document.title)}</h1>
        #{@document.steps.each_with_index.map { |step, index| section(step, index) }.join("\n")}
        </body>
        </html>
      HTML
    end

    private

    def section(step, index)
      html = "<section>\n<h2><code>#{h(step.label)}</code></h2>\n"
      html << %(<img src="#{h(step.image)}" alt="step #{index + 1}">\n) if step.image
      html << '</section>'
    end

    def h(text)
      ERB::Util.html_escape(text.to_s)
    end
  end
end
