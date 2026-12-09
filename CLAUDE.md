# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

Siyousho (仕様書) is a Ruby gem that generates specification documents with screenshots from Minitest system tests. It only does so in a test run that asks for it (`SIYOUSHO=1`); any other run is left untouched. For each test it takes a screenshot before every top-level statement of the test body, writes a JSON document listing the statements with their screenshots and the page they were taken on, and renders an HTML page from that JSON. After the run it writes a report over all the JSON documents: the list of specifications, the specifications by screen and the diagram of the transitions between the screens.

## Commands

### Testing
```bash
# Run the gem's unit and integration tests (default Ruby from .ruby-version)
rake test

# Run a specific test file / method
bundle exec ruby -Ilib:test test/test_instrumenter.rb
bundle exec ruby -Ilib:test test/test_instrumenter.rb -n test_single_statement_is_one_step

# Run the tests with the newest version of every dependency, as CI does
# (nothing pinned, no committed lockfile: the latest Minitest and Prism).
# This bundle has no RuboCop; it is only for `rake test`.
BUNDLE_GEMFILE=gemfiles/latest.gemfile bundle install
BUNDLE_GEMFILE=gemfiles/latest.gemfile bundle exec rake test

# Run the dummy Rails app's tests against this checkout (needs Chrome), with
# SIYOUSHO=1 so that the gem records.
# Installs the latest Rails and verifies that siyousho produced a document
# with screenshots for every system test and nothing for other tests.
rake integration

# The same with another Rails / Minitest. CI does not run these; use them to
# check an older version by hand. Rails 7.2 needs MINITEST_VERSION=5. Delete
# the lockfile when switching.
rm -f test/dummy_rails_app/Gemfile.lock
RAILS_VERSION=8.0 MINITEST_VERSION=5 rake integration

# In the dummy app itself
cd test/dummy_rails_app && SIYOUSHO=1 bin/rails test:all
```

### CI
`.github/workflows/main.yml` tests a single combination on purpose: the latest stable Ruby (`ruby-version: ruby`), the latest Minitest (`gemfiles/latest.gemfile`) and, for the dummy app, the latest Rails. Do not add version matrices; the older versions the gemspec allows (Ruby 3.3, Minitest 5.25) are not tested in CI.

It runs on pull requests, on pushes to `main`, and by hand on any branch:
```bash
gh workflow run main.yml --ref <branch>
gh run watch
```
Every job uses the latest Ruby, RuboCop included: the runner image only carries the latest patch release of each series, so the exact version in `.ruby-version` (for local development) may not be installable there. Write `run:` commands that contain ` #` as block scalars (`run: |`); in a plain scalar YAML takes the rest of the line as a comment.

### Dependency updates
Dependabot (`.github/dependabot.yml`) opens a pull request every week for each outdated gem of `Gemfile.lock` and each outdated action of the workflows. A release is only proposed one day after it was published (`cooldown: default-days: 1`). `.github/workflows/dependabot-merge.yml` merges such a pull request as soon as the `Ruby` workflow has succeeded on it; nobody has to review it. A pull request whose CI fails stays open for a person.
- Gem updates only change `Gemfile.lock` (`versioning-strategy: lockfile-only`). The requirements in the gemspec and the Gemfile are never changed by Dependabot.
- The dummy app and `gemfiles/latest.gemfile` have no lockfile, so there is nothing to update there.
- The merge workflow is triggered by `workflow_run` and names the CI workflow (`Ruby`); rename both together. It only merges while the run was started by Dependabot, so pushing to a Dependabot branch by hand turns the automatic merge off for that pull request.
- A merge made by the workflow does not start the CI run on `main` (GitHub does not start workflows for events caused by the workflow token).

### Code Quality
```bash
rake rubocop              # lint (single-quoted strings; test/fixtures and the dummy app are excluded)
rake rubocop:autocorrect  # safe autocorrect
```

### Building & Installation
```bash
rake build          # build the gem into pkg/
rake install:local  # install it locally
```

### Releasing
`.github/workflows/release.yml` publishes a version when its tag is pushed (`git tag vX.Y.Z && git push origin vX.Y.Z`). The release commit, already on `main`, has to contain the new `lib/siyousho/version.rb`, the `Gemfile.lock` updated by `bundle install` (CI installs in frozen mode) and a `## [X.Y.Z] - YYYY-MM-DD` section in `CHANGELOG.md`, which becomes the release notes.
- `prepare` refuses a tag that is not `v<VERSION>`, is not on `main` or has no CHANGELOG section, and builds the gem; `test` calls `main.yml`; `publish` pushes the built gem to rubygems.org (trusted publishing, environment `release`, no stored API key) and creates the GitHub release.
- `gh workflow run release.yml` is a dry run: `prepare` and `test` only.
- Never push a `v*` tag to try the workflow out; a version cannot be removed from rubygems.org and pushed again.

### Default Task (runs tests and RuboCop)
```bash
rake
```

## Architecture

### Core Components (lib/siyousho/)

- **instrumenter.rb** `Siyousho::Instrumenter`: parses the source of a test method (via `method_source`) with Prism and rewrites its body so that `__siyousho_step__("<statement source>")` precedes every top-level statement. Everything between statements (comments, heredoc bodies) is kept and statements stay on their original lines, so the result can be evaluated with the original file and line. Rejects bodies with `rescue`/`ensure` and sources that cannot be read or parsed with `Siyousho::Error`.
- **recorder.rb** `Siyousho::Recorder`: one per test run. Cleans the test's previous output, takes a screenshot per step (`Siyousho.take_screenshot`, i.e. `Capybara.current_session.save_screenshot`) and then reads the page it shows (`Siyousho.current_page`), and on `finish` writes the JSON document and then the HTML rendered from that JSON text, unless the test was skipped or had no steps.
- **page.rb** `Siyousho::Page` (`path`, `title`, `screen`; all nil when the browser is not on an http(s) page) and `Siyousho::Screen.name_for(path)`, the default screen name: `controller#action` of the Rails route (GET first, then POST/PATCH/PUT/DELETE), else the path. `Siyousho.screen_resolver` overrides it (nil = default).
- **document.rb** `Siyousho::Document`: the record of one test and the only thing that is serialized. `to_json` writes `test_class`, `test_name` and `steps[{label, image, path, title, screen}]` as pretty-printed JSON; text is stored as written (no HTML escaping) and always as valid UTF-8 (other encodings are transcoded, invalid bytes become U+FFFD). `from_json` reads it back (missing `path`/`title`/`screen` are nil, so older documents still load) and rejects anything of another shape with `Siyousho::Error`.
- **markup.rb** `Siyousho::Markup`: what every HTML page shares (escaping, URL-encoding of file paths, the navigation, the CSS, `screen_anchor`). Pages are single files with inline CSS/JS and no external resources.
- **html.rb** `Siyousho::Html`: `Html.render(json)` renders the page of a test (UTF-8, escaped labels, one `<li id="step-N">` per step with its screen). It only accepts JSON text, so the HTML can never contain something the JSON does not.
- **report.rb** `Siyousho::Report`: `Report.render({relative json path => json text})` returns `index.html`, `screens.html` and `transitions.html`; `Report.generate(root)` reads every `**/*.json` below the root (non-documents are skipped with a warning) and writes them there. Like `Html`, it takes JSON text only.
  - **report/catalog.rb** `Catalog`: the model the pages are rendered from. Specs, screens (visits = consecutive steps of a spec on one screen) and transitions (two consecutive visits on different screens; the trigger is the step before the new screen).
  - **report/graph.rb**, **report/routes.rb** `Graph`: lays the diagram out without dependencies. Column = BFS distance from the screens nothing leads to; edges to an adjacent column are curves, others go around below the boxes.
  - **report/index_page.rb**, **screens_page.rb**, **transitions_page.rb**: one class per page. The JavaScript is progressive enhancement only (filter; selecting a screen/transition, kept in the URL fragment).
- **minitest.rb** `Siyousho::Minitest`: the opt-in module. `include` prepends `Run`, whose `run` replaces the test method with its instrumented body for that run (`define_singleton_method` + `instance_eval(code, file, line)`) and calls `super`, so Minitest's own setup/teardown/reporting is untouched. When `Siyousho.enabled?` is false, `run` is only `super` (no recorder, no instrumentation, nothing deleted). The first `include` registers one `Minitest.after_run` that calls `Report.generate` if enabled; a failure there is a warning, never a test failure.
- **siyousho.rb**: `Siyousho.enabled?` (off by default; on when the `SIYOUSHO` environment variable is set to anything but `""`, `0`, `false`, `no`, `off`, or after `Siyousho.enabled = true/false`, which wins over the variable), `Siyousho.output_root` (default `Rails.root/tmp/仕様書`, else `./tmp/仕様書`), `Siyousho.screen_resolver` and the Rails hook: `ActiveSupport.on_load(:action_dispatch_system_test_case) { include Siyousho::Minitest }`.

### Why an environment variable and not a command-line option
Rails loads the test files (and with them `test_helper.rb`, which requires the gem) only after Minitest has parsed its arguments, and Minitest 6 no longer discovers plugins on its own, so a `--siyousho` option would be rejected as invalid before the gem is loaded. Do not add one.

### Key Dependencies
- **prism**: parsing (supports current Ruby syntax; replaced `parser`/`unparser`)
- **method_source**: to extract a test method's source text
- **minitest** `>= 5.25, < 7`: the `run` integration relies on `Minitest::Test#run` calling `self.send(name)` inside its own hooks
- **Capybara** and **Rails**: expected in the host app, never required by the gem itself

### Output Structure
- `tmp/仕様書/<TestClass>/<test_name>.json` (the record)
- `tmp/仕様書/<TestClass>/<test_name>.html` (rendered from the JSON)
- `tmp/仕様書/<TestClass>/<test_name>/0.png, 1.png, ...`
- `tmp/仕様書/index.html`, `screens.html`, `transitions.html` (the report, from all the JSON files)
Namespaces become nested directories; unsafe filename characters are replaced with `_` (the JSON keeps the real names).

### Tests (test/)
- `test_instrumenter.rb`, `test_document.rb`, `test_recorder.rb`, `test_page.rb`, `test_html.rb`, `test_report.rb`: unit tests, in-process (requiring the gem no longer patches Minitest).
- `test_report.rb` tests what the report works out (catalog: screens, visits, transitions, triggers; graph: columns, no overlapping boxes, paths between the right boxes) on the model, and the pages only for structure, links and escaping.
- The JSON document is what the tests verify in depth (`test_document.rb`: content, text fidelity, UTF-8, exact format, reading and rejecting). `test_html.rb` is deliberately minimal (structure and escaping); add new expectations about recorded content to the JSON tests, not to the HTML ones.
- `test_minitest_integration.rb`: runs `test/fixtures/suite.rb` (and other fixtures) in a child process through `test/support/fixture_runner.rb` with a fake Capybara session, then inspects the output and the generated JSON documents. The runner sets `SIYOUSHO=1` unless the test passes another value (`'SIYOUSHO' => nil` removes it). Fixtures are the gem's test inputs and are excluded from RuboCop.
- Design, perspectives and decisions: `docs/test_design.md`.

### Dummy Rails App (test/dummy_rails_app)
A deliberately minimal Rails app (no database) used only to verify the gem end to end.
- By default it runs on the **latest released Rails**: the Gemfile has no version pins and `Gemfile.lock` is not committed. `RAILS_VERSION` (`8.0`, ..., or `edge` for Rails' main branch) and `MINITEST_VERSION` (`5`, `6`, `5.27`, ...) select other versions.
- CI runs it once, unpinned: the latest Ruby with the latest Rails and the latest Minitest.
- `test/application_system_test_case.rb` registers a `Minitest.after_run` check that fails the run if any system test did not produce a document with valid PNG screenshots, or if the non-system `PlainTest` was instrumented. It also fails when the run was not recording, so always run the app with `SIYOUSHO=1`.
- `test/system/pages_test.rb` is a small walk through the app; `test/system/browser_operations_test.rb` runs one test per family of browser operations (form controls, dialogs, mouse and keyboard, history and scripts, windows and frames, scopes and plain Ruby) against the `orders` and `playground` pages, which exist only for it.
- `test/expected/<TestClass>/<test_name>.json` is the JSON document each system test has to produce, written by hand from the test body (one step per top-level statement, label = its source text, image = `<test_name>/N.png`). When you add or change a system test, write or edit its expected document by hand as well; do not copy the generated file over it, or the check proves nothing.
- The check compares the document of every passed system test with its expected document, exactly. It also fails if a step's screenshot is not a valid PNG, if a screenshot is left over, if the HTML page is missing, or if the report is missing or its index does not link to every test.
- The check is registered before `ApplicationSystemTestCase` is defined on purpose: `Minitest.after_run` blocks run last registered first, and it has to run after the gem's block that writes the report.
- The views have no layout and no `<title>`, so the expected `title` is `""` everywhere except after `execute_script "document.title = ..."`.
- RuboCop excludes this directory; do not add gem-style lint fixes to it.
- `test/application_system_test_case.rb` carries a temporary patch for Capybara 3.40.0 with Chrome 158 (teamcapybara/capybara#2865: the session reset after every test fails). Remove it once a Capybara release has the fix.
