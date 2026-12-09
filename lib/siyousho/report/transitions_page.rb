# frozen_string_literal: true

require 'digest'
require_relative '../markup'
require_relative 'graph'

module Siyousho
  class Report
    # transitions.html: the diagram of the screens and the transitions
    # between them, next to the list of specifications. Selecting a screen
    # or a transition in the diagram narrows the list down to the
    # specifications that pass through it.
    class TransitionsPage
      include Markup

      FILE = 'transitions.html'

      # Without the script every list is shown, one after the other. With
      # it, only the list of the selected screen or transition is, and the
      # selection is kept in the fragment of the URL (which is how the other
      # pages link to a screen of the diagram).
      SCRIPT = <<~JS
        (function () {
          var panels = document.querySelectorAll('[data-panel]');
          var targets = document.querySelectorAll('[data-select]');
          var current = 'all';
          function select(key, remember) {
            var known = Array.prototype.some.call(panels, function (panel) { return panel.dataset.panel === key; });
            current = known ? key : 'all';
            panels.forEach(function (panel) { panel.hidden = panel.dataset.panel !== current; });
            targets.forEach(function (target) {
              target.classList.toggle('selected', target.dataset.select === current);
            });
            if (remember) history.replaceState(null, '', current === 'all' ? location.pathname : '#' + current);
          }
          targets.forEach(function (target) {
            function toggle(event) {
              event.stopPropagation();
              select(current === target.dataset.select ? 'all' : target.dataset.select, true);
            }
            target.addEventListener('click', toggle);
            target.addEventListener('keydown', function (event) {
              if (event.key !== 'Enter' && event.key !== ' ') return;
              event.preventDefault();
              toggle(event);
            });
          });
          var diagram = document.querySelector('.diagram');
          if (diagram) diagram.addEventListener('click', function () { select('all', true); });
          window.addEventListener('hashchange', function () { select(location.hash.slice(1), false); });
          select(location.hash.slice(1), false);
        })();
      JS

      def initialize(catalog)
        @catalog = catalog
      end

      def to_html
        page(title: '画面遷移図', current: FILE, body: body, script: SCRIPT)
      end

      private

      def body
        ['<h1>画面遷移図</h1>',
         '<p class="meta">画面を選ぶとその画面を通る仕様を、矢印を選ぶとその遷移を行う仕様を表示します。</p>',
         (@catalog.screens.empty? ? '<p>画面の記録がありません。</p>' : flow)].join("\n")
      end

      def flow
        [%(<div class="diagram card">\n#{diagram}\n</div>),
         '<div class="panels card">', all_specs, *@catalog.screens.map { |screen| screen_panel(screen) },
         *@catalog.transitions.map { |transition| transition_panel(transition) }, '</div>'].join("\n")
      end

      # --- The diagram -------------------------------------------------------

      def graph
        @graph ||= Graph.new(@catalog.screens.map(&:name), @catalog.transitions.map { |t| [t.from, t.to] },
                             entries: @catalog.entries)
      end

      def diagram
        size = %(viewBox="0 0 #{graph.width} #{graph.height}" width="#{graph.width}" height="#{graph.height}")
        [%(<svg #{size} role="group" aria-label="画面遷移図">),
         "<defs>#{marker('arrow')}#{marker('arrow-selected')}</defs>",
         *edges, *graph.nodes.map { |node| node(node) },
         '</svg>'].join("\n")
      end

      def marker(id)
        shape = 'viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto"'
        %(<marker id="#{id}" #{shape}><path d="M0 0L10 5L0 10z"/></marker>)
      end

      # Graph#edges are in the order of the transitions they were made from.
      def edges
        @catalog.transitions.zip(graph.edges).map { |transition, edge| edge(transition, edge) }
      end

      def edge(transition, edge)
        label = "#{transition.from} → #{transition.to}（#{transition.triggers.size} 件）"
        %(<g class="edge" data-select="#{transition_key(transition)}" tabindex="0" role="button">) +
          "<title>#{h(label)}</title>" +
          %(<path class="hit" d="#{edge.path}"/><path class="line" d="#{edge.path}"/></g>)
      end

      def node(node)
        entry = @catalog.entries.include?(node.name) ? ' entry' : ''
        %(<g class="node#{entry}" data-select="#{screen_anchor(node.name)}" tabindex="0" role="button">) +
          %(<rect x="#{node.x}" y="#{node.y}" width="#{node.width}" height="#{node.height}" rx="8"/>) +
          %(<text x="#{node.center_x}" y="#{node.center_y}">#{h(node.name)}</text></g>)
      end

      def transition_key(transition)
        "transition-#{Digest::SHA256.hexdigest("#{transition.from}\0#{transition.to}")[0, 12]}"
      end

      # --- The lists next to it ------------------------------------------------

      def all_specs
        panel('all', "<h2>すべての仕様#{count(@catalog.specs.size)}</h2>",
              @catalog.specs.map { |spec| "<li>#{spec_link(spec)}</li>" })
      end

      def screen_panel(screen)
        heading = "<h2>#{screen_chip(screen.name)} を通る仕様#{count(screen.specs.size)}</h2>"
        items = screen.visits.group_by(&:spec).map { |spec, visits| "<li>#{spec_link(spec, visits.first.index)}</li>" }
        panel(screen_anchor(screen.name), heading, items)
      end

      def transition_panel(transition)
        heading = chain([screen_chip(transition.from), screen_chip(transition.to)])
        panel(transition_key(transition), "#{heading}#{count(transition.triggers.size)}",
              transition.triggers.map { |trigger| trigger_item(trigger) })
      end

      # The spec and its statement that made the transition.
      def trigger_item(trigger)
        "<li>#{spec_link(trigger.spec, trigger.index)}\n" \
          "<pre class=\"trigger\"><code>#{h(trigger.label)}</code></pre></li>"
      end

      def panel(key, heading, items)
        [%(<section data-panel="#{key}">), %(<div class="panel-head">#{heading}</div>),
         '<ul class="spec-list">', *items, '</ul>', '</section>'].join("\n")
      end

      def count(number)
        %(<span class="count">#{number}</span>)
      end

      def spec_link(spec, index = nil)
        text = "#{h(spec.test_class)} › #{h(spec_name(spec.test_name))}"
        %(<a href="#{h(url(spec.page_path))}#{"#step-#{index + 1}" if index}">#{text}</a>)
      end
    end
  end
end
