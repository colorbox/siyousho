# frozen_string_literal: true

# Prints Siyousho.current_page for the fake session, with the default screen
# names and with a resolver.
require_relative 'fixture_env'

puts "default: #{Siyousho.current_page.to_a.inspect}"
Siyousho.screen_resolver = ->(path) { "screen of #{path}" }
puts "resolver: #{Siyousho.current_page.to_a.inspect}"
