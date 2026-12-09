# frozen_string_literal: true

require_relative '../markup'

module Siyousho
  class Report
    # index.html: every specification, grouped by test class, with the
    # screens it passes through. A text field narrows the list down.
    class IndexPage
      include Markup

      FILE = 'index.html'

      # Hides the specifications that do not contain the text typed into the
      # filter, and the classes that have none left.
      SCRIPT = <<~JS
        (function () {
          var input = document.querySelector('.filter');
          if (!input) return;
          input.hidden = false;
          input.addEventListener('input', function () {
            var words = input.value.toLowerCase().split(/\\s+/).filter(Boolean);
            document.querySelectorAll('.group').forEach(function (group) {
              var shown = 0;
              group.querySelectorAll('.spec').forEach(function (spec) {
                var text = spec.textContent.toLowerCase();
                spec.hidden = !words.every(function (word) { return text.indexOf(word) !== -1; });
                if (!spec.hidden) shown += 1;
              });
              group.hidden = shown === 0;
            });
          });
        })();
      JS

      def initialize(catalog)
        @catalog = catalog
      end

      def to_html
        page(title: '仕様一覧', current: FILE, body: body, script: SCRIPT)
      end

      private

      def body
        ['<h1>仕様一覧</h1>',
         %(<p class="meta">#{summary}</p>),
         '<input class="filter" type="search" placeholder="仕様・画面・クラス名で絞り込み" aria-label="絞り込み" hidden>',
         *@catalog.specs.group_by(&:test_class).map { |test_class, specs| group(test_class, specs) }].join("\n")
      end

      def summary
        steps = @catalog.specs.sum { |spec| spec.steps.size }
        "#{@catalog.specs.size} 仕様 ・ #{@catalog.screens.size} 画面 ・ #{steps} ステップ"
      end

      def group(test_class, specs)
        [%(<section class="group">),
         %(<h2>#{h(test_class)}<span class="count">#{specs.size}</span></h2>),
         '<div class="grid">', *specs.map { |spec| card(spec) }, '</div>',
         '</section>'].join("\n")
      end

      def card(spec)
        href = h(url(spec.page_path))
        [%(<article class="spec card">),
         %(<a class="thumb" href="#{href}">#{thumbnail(spec)}</a>),
         %(<div class="body">),
         %(<a class="name" href="#{href}">#{h(spec_name(spec.test_name))}</a>),
         %(<p class="meta">#{spec.steps.size} ステップ</p>),
         screens(spec),
         '</div>',
         '</article>'].compact.join("\n")
      end

      def screens(spec)
        chain(spec.screens.map { |screen| screen_chip(screen) }) if spec.screens.any?
      end

      def thumbnail(spec)
        image = spec.thumbnail
        image ? %(<img src="#{h(url(image))}" alt="" loading="lazy">) : ''
      end
    end
  end
end
