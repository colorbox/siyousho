# frozen_string_literal: true

require_relative 'document'
require_relative 'markup'

module Siyousho
  # Renders the HTML page of one test from its JSON document. The JSON text is
  # the only input, so the page never shows anything the JSON does not hold.
  # The page links to the report (see Report) at the output root.
  class Html
    include Markup

    # +json+ is the text of a document (see Document#to_json).
    def self.render(json)
      new(Document.from_json(json)).to_html
    end

    private_class_method :new

    def initialize(document)
      @document = document
      # The page is in the directory of its class: A::B is two levels down.
      @root = '../' * document.test_class.split('::').size
    end

    def to_html
      page(title: @document.title, root: @root, body: body)
    end

    private

    def body
      [heading,
       '<ol class="steps">',
       *@document.steps.each_with_index.map { |step, index| section(step, index + 1) },
       '</ol>'].join("\n")
    end

    def heading
      screens = @document.screens.map { |screen| screen_chip(screen, root: @root) }
      [%(<p class="crumb">#{h(@document.test_class)}</p>),
       %(<h1>#{h(spec_name(@document.test_name))}</h1>),
       %(<p class="meta">#{@document.steps.size} ステップ</p>),
       (chain(screens) if screens.any?)].compact.join("\n")
    end

    def section(step, number)
      [%(<li class="step card" id="step-#{number}">),
       '<div>',
       %(<div class="step-head"><span class="num">#{number}</span><pre><code>#{h(step.label)}</code></pre></div>),
       (where(step) if step.screen),
       '</div>',
       (image(step.image, number) if step.image),
       '</li>'].compact.join("\n")
    end

    # The page the screenshot shows: its screen, its path and its title.
    def where(step)
      parts = [screen_chip(step.screen, root: @root)]
      parts << %(<span class="path">#{h(step.path)}</span>) if step.path
      parts << %(<span class="page-title">#{h(step.title)}</span>) unless step.title.to_s.empty?
      %(<p class="where">#{parts.join}</p>)
    end

    def image(path, number)
      %(<a class="shot" href="#{h(url(path))}"><img src="#{h(url(path))}" alt="step #{number}" loading="lazy"></a>)
    end
  end
end
