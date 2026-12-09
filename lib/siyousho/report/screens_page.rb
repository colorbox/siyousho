# frozen_string_literal: true

require_relative '../markup'

module Siyousho
  class Report
    # screens.html: one section per screen with what the specifications do
    # on it and where they come from and go to.
    class ScreensPage
      include Markup

      FILE = 'screens.html'

      def initialize(catalog)
        @catalog = catalog
      end

      def to_html
        page(title: '画面別', current: FILE, body: body)
      end

      private

      def body
        screens = @catalog.screens
        ['<h1>画面別</h1>',
         %(<p class="meta">#{screens.size} 画面。各画面で行う操作と確認を、仕様ごとにまとめています。</p>),
         (screens.empty? ? empty : contents(screens)),
         *screens.map { |screen| section(screen) }].join("\n")
      end

      def empty
        '<p>画面の記録がありません。</p>'
      end

      def contents(screens)
        items = screens.map do |screen|
          %(<li><a class="chip" href="##{screen_anchor(screen.name)}">#{h(screen.name)}</a></li>)
        end
        %(<ul class="chips">#{items.join}</ul>)
      end

      def section(screen)
        [%(<section class="screen card" id="#{screen_anchor(screen.name)}">),
         %(<h2>#{h(screen.name)}</h2>),
         %(<p class="meta">#{about(screen)}</p>),
         '<div class="screen-body">',
         "<div>#{image(screen)}</div>",
         '<div>', specs(screen), transitions(screen), '</div>',
         '</div>',
         '</section>'].join("\n")
      end

      # Titles and paths of the screen, and the link to the diagram.
      def about(screen)
        parts = (screen.titles + screen.paths - [screen.name]).map { |text| h(text) }
        parts << %(<a href="#{TransitionsPage::FILE}##{screen_anchor(screen.name)}">遷移図で見る</a>)
        parts.join(' ・ ')
      end

      def image(screen)
        path = screen.image_path
        return '' unless path

        %(<a class="shot" href="#{h(url(path))}"><img src="#{h(url(path))}" alt="#{h(screen.name)}" loading="lazy"></a>)
      end

      def specs(screen)
        by_spec = screen.visits.group_by(&:spec)
        ["<h3>この画面を通る仕様<span class=\"count\">#{by_spec.size}</span></h3>",
         '<ul class="spec-list">',
         *by_spec.map { |spec, visits| "<li>#{spec_link(spec, visits.first.index)}\n#{operations(visits)}</li>" },
         '</ul>'].join("\n")
      end

      def spec_link(spec, index)
        text = "#{h(spec.test_class)} › #{h(spec_name(spec.test_name))}"
        %(<a href="#{h(url(spec.page_path))}#step-#{index + 1}">#{text}</a>)
      end

      # The statements of a spec that ran on the screen, numbered as in the
      # spec.
      def operations(visits)
        items = visits.flat_map do |visit|
          visit.steps.each_with_index.map do |step, offset|
            %(<li value="#{visit.index + offset + 1}"><pre><code>#{h(step.label)}</code></pre></li>)
          end
        end
        %(<ol class="ops">\n#{items.join("\n")}\n</ol>)
      end

      def transitions(screen)
        from = @catalog.transitions_to(screen.name).map(&:from)
        to = @catalog.transitions_from(screen.name).map(&:to)
        html = +''
        html << "<h3>遷移元</h3>\n#{chips(from)}\n" if from.any?
        html << "<h3>遷移先</h3>\n#{chips(to)}\n" if to.any?
        html.chomp
      end

      def chips(names)
        %(<p class="chips loose">#{names.map { |name| screen_chip(name) }.join}</p>)
      end
    end
  end
end
