# frozen_string_literal: true

require_relative 'routes'

module Siyousho
  class Report
    # Lays out the screens and the transitions between them as a diagram
    # that reads from left to right: a screen is one column to the right of
    # the screen it is first reached from. Coordinates are SVG pixels.
    class Graph
      NODE_HEIGHT = 36
      COLUMN_GAP = 80
      ROW_GAP = 20
      MARGIN = 24

      Node = Struct.new(:name, :column, :x, :y, :width, keyword_init: true) do
        def height = NODE_HEIGHT
        def right = x + width
        def bottom = y + height
        def center_x = x + (width / 2.0)
        def center_y = y + (height / 2.0)
      end

      # +path+ is the `d` of an SVG path that ends at the box of +to+.
      Edge = Struct.new(:from, :to, :path, keyword_init: true)

      attr_reader :nodes, :edges, :width, :height

      # +names+ are the screens, +pairs+ the transitions as [from, to], and
      # +entries+ the screens to start from when every screen can be reached
      # from another one.
      def initialize(names, pairs, entries: [])
        @names = names
        @pairs = pairs.reject { |from, to| from == to }
        @entries = entries
        place(ordered(columns))
        routes = Routes.new(bottom)
        @edges = @pairs.map { |from, to| Edge.new(from: from, to: to, path: routes.between(node(from), node(to))) }
        @width = (@nodes.map(&:right).max || 0) + MARGIN
        @height = bottom + routes.depth + MARGIN
      end

      def node(name) = @by_name.fetch(name)

      private

      def successors(name) = @pairs.select { |from, _| from == name }.map(&:last)
      def predecessors(name) = @pairs.select { |_, to| to == name }.map(&:first)

      # The column of every screen: its distance from a screen nothing leads
      # to. Screens that are only on cycles start from an entry.
      def columns
        distance = {}
        walk(@names.select { |name| predecessors(name).empty? }, distance)
        (@entries + @names).each { |name| walk([name], distance) unless distance.key?(name) }
        distance
      end

      def walk(starts, distance)
        starts.each { |name| distance[name] = 0 }
        queue = starts.dup
        until queue.empty?
          name = queue.shift
          successors(name).each do |successor|
            next if distance.key?(successor)

            distance[successor] = distance[name] + 1
            queue << successor
          end
        end
      end

      # The screens of each column from top to bottom, close to the screens
      # that lead to them.
      def ordered(columns)
        groups = @names.group_by { |name| columns.fetch(name) }
        groups.keys.sort.each_with_object([]) do |column, result|
          previous = result.last || []
          result << groups[column].sort_by.with_index do |name, index|
            rows = predecessors(name).filter_map { |predecessor| previous.index(predecessor) }
            [rows.empty? ? previous.size : rows.sum.to_f / rows.size, index]
          end
        end
      end

      # Columns are as wide as their widest screen and centred vertically.
      def place(columns)
        tallest = columns.map { |names| column_height(names.size) }.max || 0
        x = MARGIN
        @nodes = columns.each_with_index.flat_map do |names, column|
          width = names.map { |name| text_width(name) }.max
          left = x
          x += width + COLUMN_GAP
          column_nodes(names, column, left, MARGIN + ((tallest - column_height(names.size)) / 2.0), width)
        end
        @by_name = @nodes.to_h { |node| [node.name, node] }
      end

      def column_nodes(names, column, left, top, width)
        names.each_with_index.map do |name, row|
          Node.new(name: name, column: column, x: left, y: top + (row * (NODE_HEIGHT + ROW_GAP)), width: width)
        end
      end

      def column_height(rows) = (rows * NODE_HEIGHT) + ((rows - 1) * ROW_GAP)

      def bottom = @nodes.map(&:bottom).max || MARGIN

      # An estimate, as the text is measured by the browser only.
      def text_width(name)
        [name.each_char.sum { |char| char.ascii_only? ? 7.6 : 13.5 } + 32, 96].max.ceil
      end
    end
  end
end
