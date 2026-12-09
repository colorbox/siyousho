## [0.0.5] - 2026-12-09

### Changed

- **Breaking:** the documents and the report are only written when the test run asks for them: `SIYOUSHO=1 bin/rails test:system` (or `Siyousho.enabled = true`). An ordinary test run is no longer instrumented, takes no screenshots and writes nothing

## [0.0.4] - 2026-12-09

### Added

- A report over all the documents, written to the output root when the test run is over: `index.html` (every specification by test class), `screens.html` (the specifications by the screen they pass through, with the statements that run on each screen) and `transitions.html` (a diagram of the transitions between the screens next to the specifications; selecting a screen or a transition narrows the list down). `Siyousho::Report.generate` writes it again from the JSON files; `Siyousho::Report.render` returns the pages
- Every step of the JSON document records the page its screenshot shows: `path`, `title` and `screen` (`null` while the browser is not on a web page). The screen is the Rails route of the path (`users#show`), or the path itself; `Siyousho.screen_resolver` names screens differently
- `Siyousho::Document#screens`: the screens a test passes through, in order

### Changed

- The HTML page of a test has a new layout: navigation to the report, numbered steps with an anchor (`#step-N`), and the screen, path and title of each step
- Links and image sources in the HTML are URL-encoded, so tests whose names contain `#` or `%` get working links
- Documents written by earlier versions are still read; their steps have no page

## [0.0.3] - 2026-11-30

### Added

- Every test now also writes `tmp/仕様書/<TestClass>/<test_name>.json`: the test class, the test name and the steps (label and screenshot path) as UTF-8 JSON. The HTML page is rendered from this file instead of directly from the recorder (`Siyousho::Html.render(json)`); `Siyousho::Document.from_json` reads it back

### Changed (breaking)

- `Siyousho::Document` is the JSON record (`to_json`, `from_json`) and no longer renders HTML (`to_html` moved to `Siyousho::Html.render`)
- Instrumentation is opt-in: `include Siyousho::Minitest` into a test class. Rails system tests (`ActionDispatch::SystemTestCase`) are instrumented automatically; other tests in the same process are no longer touched (previously every Minitest test was, which broke any test without a Capybara session)
- Documents are written to `tmp/仕様書/<TestClass>/<test_name>.html` with screenshots in `tmp/仕様書/<TestClass>/<test_name>/`; the output of a previous run of the same test is removed first
- Step labels are the statement's source text as written (previously normalized by Unparser); the document declares UTF-8, escapes labels and keeps multi-line labels
- Skipped tests produce no document
- Failure and error locations point into the test file instead of an `eval`
- `Siyousho.output_root` configures the output directory
- Require Ruby 3.3 or later (Ruby 3.0, 3.1 and 3.2 are no longer supported)

### Fixed

- Tests with a single statement or an empty body no longer raise
- Statements containing single quotes no longer break the instrumented code
- Heredocs in a test body are handled
- `require 'siyousho'` no longer depends on Minitest having been loaded first
- Fix the `Minitest::Test#run` override for Minitest 5.25+, which removed the instance-level `with_info_handler`

### Dependencies

- Parse with Prism; `parser` and `unparser` are no longer dependencies
- Declare `minitest >= 5.25, < 7` and `method_source >= 1.0`
- CI: test one combination, the latest Ruby with the latest Minitest and, for the dummy Rails app, the latest Rails; run on pushes to `main`

### Releasing

- Releases are published by the `Release` workflow when a `vX.Y.Z` tag is pushed (rubygems.org through trusted publishing, and a GitHub release)

## [0.0.1] - 2023-09-24

- Initial release
