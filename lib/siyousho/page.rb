# frozen_string_literal: true

module Siyousho
  # The page a browser is showing: the path of its URL, its title and the
  # name of the screen it is. All three are nil when the browser is not on a
  # web page (before the first visit, for instance).
  #
  # The screen is what the report groups steps by. By default it is the Rails
  # route of the path ("users#show" for /users/1 and for /users/2) and, where
  # there is no Rails application or no such route, the path itself. Set
  # Siyousho.screen_resolver to name screens differently.
  Page = Struct.new(:path, :title, :screen, keyword_init: true) do
    # +url+ and +title+ are what the browser reports. +resolver+ is called
    # with the path and returns the screen's name, or nil for the default.
    def self.at(url, title, resolver: nil)
      path = path_of(url)
      return new unless path

      new(path: path, title: title.to_s, screen: (resolver&.call(path) || Screen.name_for(path)).to_s)
    end

    # The path of an http(s) URL, without query and fragment.
    def self.path_of(url)
      match = %r{\Ahttps?://[^/?#]*([^?#]*)}i.match(url.to_s)
      return unless match

      match[1].empty? ? '/' : match[1]
    end
  end

  # The default names of screens.
  module Screen
    # A page is not always the result of a GET: a form that is rendered again
    # by `create` is shown at the path of the POST.
    METHODS = %i[get post patch put delete].freeze

    # "controller#action" of the Rails route for +path+, or +path+ itself.
    # +routes+ is a route set (Rails.application.routes).
    def self.name_for(path, routes: rails_routes)
      return path unless routes

      METHODS.each do |method|
        route = recognize(routes, path, method)
        return "#{route[:controller]}##{route[:action]}" if route && route[:controller] && route[:action]
      end
      path
    end

    def self.recognize(routes, path, method)
      routes.recognize_path(path, method: method)
    rescue StandardError
      nil
    end

    def self.rails_routes
      Rails.application&.routes if defined?(Rails.application)
    end
    private_class_method :recognize, :rails_routes
  end
end
