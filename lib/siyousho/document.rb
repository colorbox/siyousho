# frozen_string_literal: true

require 'json'
require_relative 'error'

module Siyousho
  # One recorded step: the statement's source text, the screenshot path
  # relative to the document, and the page the browser was showing when the
  # screenshot was taken, i.e. before the statement ran (see Page).
  Step = Struct.new(:label, :image, :path, :title, :screen, keyword_init: true)

  # The record of one test: which test it was and the steps it went through.
  # It is stored as JSON, and every other output (see Html) is made from that
  # JSON rather than from the recorder's state.
  #
  #   {
  #     "test_class": "PagesTest",
  #     "test_name": "test_signing_up",
  #     "steps": [
  #       { "label": "visit root_path", "image": "test_signing_up/0.png",
  #         "path": null, "title": null, "screen": null },
  #       { "label": "click_on 'Sign up'", "image": "test_signing_up/1.png",
  #         "path": "/", "title": "Home", "screen": "home#index" }
  #     ]
  #   }
  #
  # Text is stored as written (no HTML escaping) and always as valid UTF-8.
  # +image+ is relative to the directory of the JSON file, or null. +path+,
  # +title+ and +screen+ are null when the browser was not showing a page;
  # documents written before they existed read as if they were all null.
  class Document
    # The keys of a step that can be null, in the order they are written.
    OPTIONAL = %w[image path title screen].freeze

    attr_reader :test_class, :test_name, :steps

    # Reads a document written by #to_json. Unknown keys are ignored.
    def self.from_json(json)
      data = JSON.parse(json)
      raise Error, 'invalid document: not a JSON object' unless data.is_a?(Hash)

      new(test_class: string(data, 'test_class'), test_name: string(data, 'test_name'), steps: steps_from(data))
    rescue JSON::ParserError, TypeError => e
      raise Error, "cannot parse the document: #{e.message}"
    end

    def self.steps_from(data)
      steps = data['steps']
      raise Error, 'invalid document: steps must be an array' unless steps.is_a?(Array)

      steps.map do |step|
        raise Error, 'invalid document: a step must be an object' unless step.is_a?(Hash)

        Step.new(label: string(step, 'label'),
                 **OPTIONAL.to_h { |key| [key.to_sym, string(step, key, optional: true)] })
      end
    end

    def self.string(hash, key, optional: false)
      value = hash[key]
      return value if value.is_a?(String) || (optional && value.nil?)

      raise Error, "invalid document: #{key} must be a string#{' or null' if optional}"
    end
    private_class_method :steps_from, :string

    def initialize(test_class:, test_name:, steps:)
      @test_class = utf8(test_class)
      @test_name = utf8(test_name)
      @steps = steps.map do |step|
        Step.new(label: utf8(step.label), **OPTIONAL.to_h { |key| [key.to_sym, step[key] && utf8(step[key])] })
      end
    end

    def title
      "#{test_class}##{test_name}"
    end

    # The screens the test passed through, in order: "a", "b", "a" for a test
    # that went from a to b and back.
    def screens
      steps.filter_map(&:screen).chunk_while { |a, b| a == b }.map(&:first)
    end

    def to_h
      { 'test_class' => test_class, 'test_name' => test_name,
        'steps' => steps.map { |step| { 'label' => step.label, **OPTIONAL.to_h { |key| [key, step[key]] } } } }
    end

    def to_json(*)
      "#{JSON.pretty_generate(to_h)}\n"
    end

    private

    # JSON has to be valid UTF-8, but a label is source text and can be in
    # the encoding of its file, or hold bytes that are not valid at all.
    def utf8(text)
      text = text.to_s
      text = if text.encoding == Encoding::BINARY
               text.dup.force_encoding(Encoding::UTF_8)
             else
               text.encode(Encoding::UTF_8, invalid: :replace, undef: :replace)
             end
      text.scrub
    end
  end
end
