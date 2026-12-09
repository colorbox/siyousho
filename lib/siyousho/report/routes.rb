# frozen_string_literal: true

module Siyousho
  class Report
    class Graph
      # Draws the transitions between placed screens as SVG paths. A
      # transition to the next column or the one before is a curve between
      # the facing sides of the two boxes; any other goes around the boxes.
      class Routes
        # Vertical distance between two transitions that go around the
        # bottom of the diagram.
        LANE = 14
        # Transitions in opposite directions between the same two screens
        # are drawn this far above and below the middle of the boxes.
        OFFSET = 7
        RADIUS = 8

        # +bottom+ is the y below which nothing is placed.
        def initialize(bottom)
          @bottom = bottom
          @lanes = 0
        end

        # The height the transitions drawn so far need below +bottom+.
        def depth
          @lanes.positive? ? (@lanes * LANE) + Graph::ROW_GAP : 0
        end

        # The `d` of the path from the box of +from+ to the box of +to+.
        def between(from, to)
          case to.column - from.column
          when 1 then curve(from.right, from.center_y - OFFSET, to.x, to.center_y - OFFSET)
          when -1 then curve(from.x, from.center_y + OFFSET, to.right, to.center_y + OFFSET)
          when 0 then beside(from, to)
          else around(from, to)
          end
        end

        private

        def curve(from_x, from_y, to_x, to_y)
          bend = (to_x - from_x) / 2.0
          "M#{n from_x} #{n from_y} C#{n from_x + bend} #{n from_y} #{n to_x - bend} #{n to_y} #{n to_x} #{n to_y}"
        end

        # Two screens of the same column: out of and into their right sides.
        def beside(from, to)
          shift = from.y < to.y ? OFFSET : -OFFSET
          bend = from.right + (Graph::COLUMN_GAP / 2.0)
          from_y = from.center_y + shift
          to_y = to.center_y - shift
          "M#{n from.right} #{n from_y} C#{n bend} #{n from_y} #{n bend} #{n to_y} #{n to.right} #{n to_y}"
        end

        # Back over more than one column: down the gap on the left of +from+,
        # along its own lane below the diagram and up the gap on the right of
        # +to+, so that it crosses no box.
        def around(from, to)
          @lanes += 1
          lane = @bottom + Graph::ROW_GAP + (@lanes * LANE)
          out = from.x - (Graph::COLUMN_GAP / 4.0) - (@lanes * 3 % 12)
          back = to.right + (Graph::COLUMN_GAP / 4.0) + (@lanes * 3 % 12)
          rounded([[from.x, from.center_y + OFFSET], [out, from.center_y + OFFSET], [out, lane],
                   [back, lane], [back, to.center_y + OFFSET], [to.right, to.center_y + OFFSET]])
        end

        # A path through +points+ with rounded corners.
        def rounded(points)
          path = "M#{point points.first}"
          points.each_cons(3) do |before, corner, after|
            path << " L#{point toward(corner, before)} Q#{point corner} #{point toward(corner, after)}"
          end
          path << " L#{point points.last}"
        end

        # The point RADIUS away from +from+ in the direction of +to+, or
        # halfway when they are closer than that.
        def toward(from, to)
          length = Math.hypot(to[0] - from[0], to[1] - from[1])
          ratio = length.zero? ? 0 : [RADIUS, length / 2].min / length
          [from[0] + ((to[0] - from[0]) * ratio), from[1] + ((to[1] - from[1]) * ratio)]
        end

        def point(pair) = "#{n pair[0]} #{n pair[1]}"

        def n(number) = number.round(1).to_s.delete_suffix('.0')
      end
    end
  end
end
