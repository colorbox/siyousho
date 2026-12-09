# frozen_string_literal: true

require 'digest'
require 'erb'

module Siyousho
  # What the HTML pages have in common: escaping, the links between them and
  # the page around the content (navigation and style). Every page is a
  # single file without external resources.
  module Markup
    # The pages of the report, in the order of the navigation.
    NAVIGATION = { 'index.html' => '仕様一覧', 'screens.html' => '画面別', 'transitions.html' => '画面遷移図' }.freeze

    STYLE = <<~CSS
      :root {
        --bg: #f6f7f9; --surface: #fff; --text: #1c2330; --muted: #667085; --line: #dfe3ea;
        --accent: #2f6feb; --accent-soft: #e8f0fe; --code: #f1f3f7;
      }
      @media (prefers-color-scheme: dark) {
        :root {
          --bg: #14171c; --surface: #1c2027; --text: #e6e9ef; --muted: #98a2b3; --line: #2c323c;
          --accent: #6ea0ff; --accent-soft: #1f2c47; --code: #232832;
        }
      }
      * { box-sizing: border-box; }
      body { margin: 0; background: var(--bg); color: var(--text); line-height: 1.6;
             font-family: system-ui, -apple-system, "Hiragino Sans", "Noto Sans JP", sans-serif; }
      a { color: var(--accent); text-decoration: none; }
      a:hover { text-decoration: underline; }
      code, pre { font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; font-size: .875rem; }
      pre { margin: 0; white-space: pre-wrap; overflow-wrap: anywhere; }
      img { max-width: 100%; height: auto; }
      .top { position: sticky; top: 0; z-index: 1; background: var(--surface); border-bottom: 1px solid var(--line); }
      .top nav { max-width: 1200px; margin: 0 auto; padding: 0 1rem; display: flex; gap: .25rem; overflow-x: auto; }
      .top a { padding: .7rem .8rem; color: var(--muted); white-space: nowrap; border-bottom: 2px solid transparent; }
      .top a[aria-current] { color: var(--text); font-weight: 600; border-bottom-color: var(--accent); }
      main { max-width: 1200px; margin: 0 auto; padding: 1.5rem 1rem 4rem; }
      h1 { font-size: 1.5rem; line-height: 1.3; margin: 0 0 .25rem; overflow-wrap: anywhere; }
      h2 { font-size: 1.1rem; margin: 2rem 0 .75rem; overflow-wrap: anywhere; }
      h3 { font-size: .85rem; color: var(--muted); margin: 1rem 0 .4rem; }
      .crumb, .meta { color: var(--muted); margin: 0; font-size: .9rem; }
      .count { color: var(--muted); font-weight: 400; font-size: .85em; margin-left: .3em; }
      .chips { display: flex; flex-wrap: wrap; gap: .3rem 0; align-items: center; margin: .4rem 0 0; padding: 0;
               list-style: none; }
      ul.chips, .chips.loose { gap: .3rem; }
      .chip { display: inline-block; padding: 0 .55rem; border-radius: 999px; background: var(--accent-soft);
              color: var(--accent); font-size: .8rem; line-height: 1.7; overflow-wrap: anywhere; }
      .arrow { color: var(--muted); margin: 0 .3rem; }
      .hop { white-space: nowrap; }
      .card { background: var(--surface); border: 1px solid var(--line); border-radius: 10px; }
      .filter { width: 100%; max-width: 28rem; margin-top: 1rem; padding: .5rem .75rem; font: inherit;
                color: inherit; background: var(--surface); border: 1px solid var(--line); border-radius: 8px; }
      .grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(260px, 1fr)); gap: 1rem; }
      .spec { overflow: hidden; display: flex; flex-direction: column; }
      .spec .thumb { display: block; aspect-ratio: 16 / 10; background: var(--code);
                     border-bottom: 1px solid var(--line); }
      .spec .thumb img { width: 100%; height: 100%; object-fit: cover; object-position: top; display: block; }
      .spec .body { padding: .75rem .9rem .9rem; }
      .spec .name { font-weight: 600; overflow-wrap: anywhere; }
      .steps { list-style: none; margin: 1.5rem 0 0; padding: 0; display: grid; gap: 1rem; }
      .step { padding: 1rem; scroll-margin-top: 4rem; display: grid; gap: 1rem;
              grid-template-columns: minmax(0, 2fr) minmax(0, 3fr); align-items: start; }
      .step:target { border-color: var(--accent); box-shadow: 0 0 0 2px var(--accent-soft); }
      .step-head { display: flex; gap: .75rem; align-items: baseline; }
      .num { flex: none; min-width: 1.8rem; text-align: center; border-radius: 6px; background: var(--code);
             color: var(--muted); font-size: .8rem; font-variant-numeric: tabular-nums; }
      .where { display: flex; flex-wrap: wrap; gap: .5rem; align-items: center; margin: .5rem 0 0;
               color: var(--muted); font-size: .8rem; }
      .shot { display: block; }
      .shot img { display: block; border: 1px solid var(--line); border-radius: 6px; }
      .screen { padding: 1rem 1.25rem 1.25rem; margin-top: 1rem; scroll-margin-top: 4rem; }
      .screen h2 { margin-top: 0; }
      .screen-body { display: grid; grid-template-columns: minmax(0, 2fr) minmax(0, 3fr); gap: 1.25rem;
                     margin-top: .75rem; }
      .spec-list { list-style: none; margin: 0; padding: 0; display: grid; gap: .6rem; }
      .ops { margin: .3rem 0 0; padding: .5rem .5rem .5rem 2rem; background: var(--code); border-radius: 6px; }
      .ops li::marker { color: var(--muted); font-size: .75rem; }
      .trigger { margin-top: .3rem; padding: .4rem .6rem; background: var(--code); border-radius: 6px; }
      .diagram { overflow: auto; max-height: 70vh; margin-top: 1rem; padding: .5rem; }
      .diagram svg { display: block; margin: 0 auto; max-width: none; }
      .panels { margin-top: 1rem; padding: 1rem 1.25rem 1.25rem; display: grid; gap: 1.5rem; }
      .panel-head { display: flex; flex-wrap: wrap; gap: .5rem; align-items: center; margin-bottom: .75rem; }
      .panel-head > * { margin: 0; }
      .node, .edge { cursor: pointer; outline: none; }
      .node rect { fill: var(--surface); stroke: var(--line); stroke-width: 1.5; }
      .node.entry rect { stroke: var(--muted); }
      .node text { fill: var(--text); font-size: 13px; text-anchor: middle; dominant-baseline: central; }
      .node:hover rect, .node:focus-visible rect { stroke: var(--accent); }
      .node.selected rect { fill: var(--accent-soft); stroke: var(--accent); stroke-width: 2; }
      .edge path { fill: none; }
      .edge .hit { stroke: transparent; stroke-width: 14; }
      .edge .line { stroke: var(--muted); stroke-width: 1.5; marker-end: url(#arrow); }
      .edge:hover .line, .edge:focus-visible .line, .edge.selected .line {
        stroke: var(--accent); stroke-width: 2.5; marker-end: url(#arrow-selected); }
      #arrow path { fill: var(--muted); }
      #arrow-selected path { fill: var(--accent); }
      [hidden] { display: none !important; }
      @media (max-width: 800px) { .step, .screen-body { grid-template-columns: minmax(0, 1fr); } }
    CSS

    private

    def h(text)
      ERB::Util.html_escape(text.to_s)
    end

    # A relative file path as a URL: "A/test_x#y.html" has to become
    # "A/test_x%23y.html", or the browser reads "#y.html" as a fragment.
    def url(path)
      path.to_s.split('/', -1).map { |part| ERB::Util.url_encode(part) }.join('/')
    end

    # How a test is called in the pages: "signing up" for test_signing_up.
    def spec_name(test_name)
      name = test_name.to_s.delete_prefix('test_').tr('_', ' ').strip
      name.empty? ? test_name.to_s : name
    end

    # The id of a screen in screens.html and transitions.html. It depends on
    # the name only, so that a page can link to a screen without the report.
    def screen_anchor(name)
      "screen-#{Digest::SHA256.hexdigest(name.to_s)[0, 12]}"
    end

    # +root+ is the relative URL of the output root, '' or '../' and so on.
    def screen_chip(name, root: '')
      %(<a class="chip" href="#{root}screens.html##{screen_anchor(name)}">#{h(name)}</a>)
    end

    # +items+ are pieces of HTML; they are joined by arrows. An arrow stays
    # on the line of the item it points to.
    def chain(items)
      hops = items.each_with_index.map do |item, index|
        index.zero? ? item : %(<span class="hop"><span class="arrow">→</span>#{item}</span>)
      end
      %(<p class="chips">#{hops.join}</p>)
    end

    # A complete page. +body+ and +script+ are HTML and JavaScript; +current+
    # is the file name of the page when it is one of the report's.
    def page(title:, body:, root: '', current: nil, script: nil)
      <<~HTML
        <!DOCTYPE html>
        <html lang="ja">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>#{h(title)}</title>
        <style>
        #{STYLE.chomp}
        </style>
        </head>
        <body>
        <header class="top"><nav>
        #{navigation(root, current)}
        </nav></header>
        <main>
        #{body}
        </main>#{"\n<script>\n#{script.chomp}\n</script>" if script}
        </body>
        </html>
      HTML
    end

    def navigation(root, current)
      NAVIGATION.map do |file, label|
        %(<a href="#{root}#{file}"#{' aria-current="page"' if file == current}>#{label}</a>)
      end.join("\n")
    end
  end
end
