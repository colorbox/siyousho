require "json"
require "test_helper"

# Temporary. After every test Capybara 3.40.0 clears the browser's cookies with
# the CDP command Storage.clearDataForOrigin and the origin "*", which Chrome
# 158 rejects ("* is not a valid URL"), so every system test ends with an
# error in its teardown: https://github.com/teamcapybara/capybara/issues/2865
# Clear the cookies with another command instead. This does nothing once
# Capybara stops sending "*"; remove it when a release has the fix.
Capybara::Selenium::Driver::ChromeDriver.prepend(Module.new do
  private

  def execute_cdp(cmd, params = {})
    return super unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

    super("Storage.clearCookies")
  end
end)

# After the run, check what siyousho wrote for every system test that passed:
# - the JSON document is exactly the one in test/expected/, which mirrors the
#   output directory (<TestClass>/<test_name>.json). The expected documents
#   are written by hand from the test bodies: one step per top-level
#   statement, in order, with the statement's source text as the label;
# - every step has a real screenshot and no other screenshot is left over;
# - the HTML page made from the JSON exists;
# that the report (index.html, screens.html, transitions.html) was written and
# its index links to the page of every one of these tests;
# and that nothing was written for tests that are not system tests.
# This makes `SIYOUSHO=1 bin/rails test:all` double as the integration check
# for the gem: the process exits non-zero if anything is wrong. siyousho only
# records when it is asked to, so a run without SIYOUSHO=1 fails here as well.
#
# siyousho writes the report in a Minitest.after_run of its own, and these
# blocks run last registered first. This one has to come after the report,
# so it is registered here, before ActionDispatch::SystemTestCase is loaded
# (which is when siyousho registers its block).
Minitest.after_run do
  abort "siyousho output check failed: nothing was recorded, run with SIYOUSHO=1" unless Siyousho.enabled?

  dir = Rails.root.join("tmp", "仕様書")
  expected_dir = Rails.root.join("test", "expected")
  png_magic = "\x89PNG\r\n\x1a\n".b
  first_difference = lambda do |expected, actual|
    expected, actual = expected.lines, actual.lines
    index = (0...[expected.size, actual.size].max).find { |i| expected[i] != actual[i] }
    "line #{index + 1}\n      expected: #{expected[index].inspect}\n      actual:   #{actual[index].inspect}"
  end

  problems = ApplicationSystemTestCase::PASSED.filter_map do |test_class, test_name|
    relative = File.join(*test_class.split("::"), "#{test_name}.json")
    json = dir.join(relative)
    expected = expected_dir.join(relative)
    next "#{json}: not generated" unless json.exist?
    next "#{expected}: missing, every system test needs its expected document" unless expected.exist?

    actual_text = File.read(json, encoding: "UTF-8")
    expected_text = File.read(expected, encoding: "UTF-8")
    unless actual_text == expected_text
      next "#{json}: differs from #{expected} at #{first_difference.call(expected_text, actual_text)}"
    end

    images = JSON.parse(actual_text).fetch("steps").map { |step| step.fetch("image") }
    broken = images.reject do |image|
      path = json.dirname.join(image)
      path.file? && File.binread(path, png_magic.bytesize) == png_magic
    end
    next "#{json}: invalid screenshots #{broken.join(', ')}" if broken.any?

    images_dir = json.sub_ext("")
    extra = Dir.children(images_dir) - images.map { |image| File.basename(image) }
    next "#{images_dir}: screenshots that are not in the document: #{extra.join(', ')}" if extra.any?

    "#{json.sub_ext('.html')}: not generated" unless json.sub_ext(".html").exist?
  end
  problems << "#{dir.join('PlainTest')}: a non-system test was instrumented" if dir.join("PlainTest").exist?

  missing = %w[index.html screens.html transitions.html].reject { |file| dir.join(file).file? }
  problems.concat(missing.map { |file| "#{dir.join(file)}: not generated" })
  if missing.empty?
    index = dir.join("index.html").read(encoding: "UTF-8")
    ApplicationSystemTestCase::PASSED.each do |test_class, test_name|
      href = [*test_class.split("::"), "#{test_name}.html"].map { |part| ERB::Util.url_encode(part) }.join("/")
      problems << "#{dir.join('index.html')}: no link to #{href}" unless index.include?(%(href="#{href}"))
    end
    %w[screens.html transitions.html].each do |file|
      next if dir.join(file).read(encoding: "UTF-8").include?(">users#dashboard<")

      problems << "#{dir.join(file)}: the screen users#dashboard is missing"
    end
  end

  if problems.empty?
    puts "siyousho: checked #{ApplicationSystemTestCase::PASSED.size} document(s) in #{dir}"
  else
    abort "siyousho output check failed:\n  #{problems.join("\n  ")}"
  end
end

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  # siyousho instruments ActionDispatch::SystemTestCase when SIYOUSHO=1.
  driven_by :selenium, using: :headless_chrome, screen_size: [1400, 1400]

  # The tests that passed, for the check below.
  PASSED = []

  def after_teardown
    super
  ensure
    PASSED << [self.class.name, name] if passed?
  end
end
