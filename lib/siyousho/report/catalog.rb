# frozen_string_literal: true

require_relative '../document'

module Siyousho
  class Report
    # What the report pages show, worked out from the documents: the
    # specifications (one per document), the screens their steps were on and
    # the transitions between those screens.
    #
    # A step belongs to the screen its screenshot shows, which is the page
    # before the statement ran. When the next step is on another screen, the
    # statement in between is what caused the transition.
    class Catalog
      # One document and where its files are, relative to the output root.
      Spec = Struct.new(:document, :path, keyword_init: true) do
        def test_class = document.test_class
        def test_name = document.test_name
        def steps = document.steps
        def screens = document.screens

        # The HTML page of the test.
        def page_path = path.sub(/\.json\z/, '.html')

        # +image+ is relative to the document, like Step#image.
        def image_path(image)
          directory = File.dirname(path)
          directory == '.' ? image : "#{directory}/#{image}"
        end

        # The screenshot that stands for the test in a list: its last one.
        def thumbnail
          image = steps.reverse_each.find(&:image)&.image
          image && image_path(image)
        end
      end

      # Consecutive steps of one spec on the same screen. +index+ is the
      # index of the first of them among the steps of the spec.
      Visit = Struct.new(:spec, :index, :steps, keyword_init: true) do
        def screen = steps.first.screen
      end

      # One statement that led from a screen to another: step +index+ of
      # +spec+ (the last step on the screen that was left).
      Trigger = Struct.new(:spec, :index, :label, keyword_init: true)

      Transition = Struct.new(:from, :to, :triggers, keyword_init: true)

      # A screen and every visit to it.
      Screen = Struct.new(:name, :visits, keyword_init: true) do
        def specs = visits.map(&:spec).uniq
        def paths = values(:path)
        def titles = values(:title)

        # The first screenshot taken on the screen.
        def image_path
          visits.each do |visit|
            step = visit.steps.find(&:image)
            return visit.spec.image_path(step.image) if step
          end
          nil
        end

        private

        def values(key)
          visits.flat_map { |visit| visit.steps.map(&key) }.compact.reject(&:empty?).uniq
        end
      end

      attr_reader :specs, :screens, :transitions

      # +documents+ maps the path of each JSON file, relative to the output
      # root ("PagesTest/test_x.json"), to its Document.
      def initialize(documents)
        @specs = documents.map { |path, document| Spec.new(document: document, path: path) }
                          .sort_by { |spec| [spec.test_class, spec.test_name] }
        visits = @specs.to_h { |spec| [spec, visits_of(spec)] }
        @screens = screens_of(visits.values.flatten)
        @transitions = transitions_of(visits.values)
      end

      # The names of the screens that some spec starts on.
      def entries
        specs.filter_map { |spec| spec.screens.first }.uniq
      end

      def transitions_from(name) = transitions.select { |transition| transition.from == name }
      def transitions_to(name) = transitions.select { |transition| transition.to == name }

      private

      def visits_of(spec)
        spec.steps.each_with_index.chunk_while { |(a, _), (b, _)| a.screen == b.screen }.filter_map do |run|
          next unless run.first.first.screen

          Visit.new(spec: spec, index: run.first.last, steps: run.map(&:first))
        end
      end

      def screens_of(visits)
        visits.group_by(&:screen).map { |name, of_screen| Screen.new(name: name, visits: of_screen) }
              .sort_by(&:name)
      end

      def transitions_of(visits_by_spec)
        changes = visits_by_spec.flat_map { |visits| visits.each_cons(2).to_a }
        changes = changes.reject { |from, to| from.screen == to.screen }
        changes.group_by { |pair| pair.map(&:screen) }.sort.map { |screens, pairs| transition(screens, pairs) }
      end

      def transition((from, to), pairs)
        Transition.new(from: from, to: to, triggers: pairs.map { |_, arrival| trigger(arrival) })
      end

      # The step before the first one on the new screen.
      def trigger(visit)
        index = visit.index - 1
        Trigger.new(spec: visit.spec, index: index, label: visit.spec.steps[index].label)
      end
    end
  end
end
