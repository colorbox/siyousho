# Siyousho

Automatically generates specification documents (仕様書) with screenshots from your end-to-end tests.

For every test, Siyousho takes a screenshot before each statement of the test body, records the statements, their screenshots and the page they were taken on in a JSON file, and renders an HTML page from that JSON that lists the statements next to their screenshots.

When the run is over it writes a report over all of these files: the list of specifications, the specifications by screen, and a diagram of the transitions between the screens.

## Installation

Add the gem to the `test` group of your application's Gemfile:

```ruby
gem 'siyousho', group: :test
```

## Usage

### Rails

Require the gem from `test/test_helper.rb`:

```ruby
require 'siyousho'
```

Nothing changes for an ordinary test run. To write the documents, run your system tests with the `SIYOUSHO` environment variable set:

```
SIYOUSHO=1 bin/rails test:system
```

In such a run every system test (`ActionDispatch::SystemTestCase`) is instrumented; other kinds of tests are left alone. Without the variable (or with `SIYOUSHO=0`, `false`, `no`, `off` or an empty value) the tests run exactly as they do without the gem: no screenshots, no files.

Each test produces three things under `tmp/仕様書/<TestClass>/`:

- `<test_name>.json`: the record of the test
- `<test_name>.html`: the page rendered from that JSON
- `<test_name>/0.png, 1.png, ...`: the screenshots

and the report is written to `tmp/仕様書/` itself. Open `tmp/仕様書/index.html` to start.

### The report

| Page | Shows |
|---|---|
| `index.html` (仕様一覧) | Every specification (test), grouped by test class, with a thumbnail, the number of steps and the screens it passes through. A text field filters the list. |
| `screens.html` (画面別) | One section per screen: a screenshot, the specifications that pass through it with the statements they run there, and the screens it is reached from and leads to. |
| `transitions.html` (画面遷移図) | The diagram of the screens and the transitions between them, with the list of specifications below. Selecting a screen shows the specifications that pass through it; selecting an arrow shows the specifications that make that transition and the statement that does. |

The page of each test links to these three, and shows for every step the screen it is on.

A **screen** is the Rails route of the page: `/users/1` and `/users/2` are both `users#show`. A path without a route, and every path outside Rails, is a screen of its own. To name screens yourself, see [Configuration](#configuration).

A **transition** from one screen to another is recorded when two consecutive steps of a test are on different screens; the statement between them is what caused it.

The report is made from the JSON files alone and covers every file that is there, including those of tests that were not part of the last run (delete `tmp/仕様書` to start over). To write it again without running tests:

```ruby
Siyousho::Report.generate # or Siyousho::Report.generate('path/to/output')
```

### The JSON document

The JSON file is the source of the HTML page, and you can use it to build your own output:

```json
{
  "test_class": "CheckoutTest",
  "test_name": "test_checkout",
  "steps": [
    {
      "label": "visit '/cart'",
      "image": "test_checkout/0.png",
      "path": null,
      "title": null,
      "screen": null
    },
    {
      "label": "click_on 'Checkout'",
      "image": "test_checkout/1.png",
      "path": "/cart",
      "title": "Your cart",
      "screen": "carts#show"
    }
  ]
}
```

- `test_class` and `test_name` are the real names, even when the file names had characters replaced.
- `label` is the statement's source text as written. It is not HTML-escaped and can span several lines.
- `image` is relative to the directory of the JSON file. It is `null` for a step without a screenshot.
- `path`, `title` and `screen` describe the page the screenshot shows, which is the page *before* the statement runs: the path of its URL (without the query), its title and the name of its screen. All three are `null` while the browser is not on a web page, as before the first `visit`.
- The file is always valid UTF-8.

`Siyousho::Document.from_json(json)` reads such a file, `Siyousho::Html.render(json)` returns the HTML page for it and `Siyousho::Report.render('CheckoutTest/test_checkout.json' => json, ...)` returns the pages of the report.

### Other Minitest + Capybara tests

Include `Siyousho::Minitest` into any test class whose tests drive a Capybara session:

```ruby
class CheckoutTest < Minitest::Test
  include Siyousho::Minitest

  def test_checkout
    visit '/cart'
    click_on 'Checkout'
    assert_text 'Thank you'
  end
end
```

These tests are recorded in a run with `SIYOUSHO=1` as well.

### Configuration

```ruby
Siyousho.output_root = Rails.root.join('doc', 'specs') # default: Rails.root/tmp/仕様書

# Record whatever the SIYOUSHO environment variable says (true or false).
Siyousho.enabled = true

# Name the screens yourself: called with the path of a page, returns the name
# of its screen, or nil to keep the default name.
Siyousho.screen_resolver = lambda do |path|
  'article' if path.match?(%r{\A/\d{4}/\d{2}/[^/]+\z})
end
```

### Notes

- Each top-level statement of the test body is one step; statements inside blocks (`within ... do`) belong to the enclosing step. The label is the statement's source text.
- A failing test still produces a document with the steps up to the failure. Skipped tests produce no document.
- Test bodies with `rescue`/`ensure` clauses are not supported.
- The screenshot is taken before every statement, so the browser has to be able to take one at that point. A statement must not leave a dialog open or the current window closed for the next statement, or that test fails with the browser's error:
  - handle a dialog in the statement that opens it: `accept_confirm { click_on 'Delete' }`, not `click_on 'Delete'` followed by `accept_confirm`
  - switch to another window before closing one: `switch_to_window windows.first`, then `popup.close`
- The page of a step is read right after its screenshot. A statement that starts a navigation without waiting for it (a Turbo link, for instance) can leave the next step on the old page; the transition is then attributed to the statement after it.
- A page that is not the result of a GET is named after the first route that matches its path, trying GET first: a form rendered again by `create` at `POST /users` is `users#index` if that route exists, else `users#create`.
- Requires Ruby 3.3+ and Minitest 5.25 to 6.x.

## Development

After checking out the repo, run `bin/setup` to install dependencies. Then, run `rake test` to run the tests and `rake integration` to run the dummy Rails app's tests against your checkout (needs Chrome). You can also run `bin/console` for an interactive prompt that will allow you to experiment.

To install this gem onto your local machine, run `bundle exec rake install`.

### Releasing

A release is made by pushing a tag; the `Release` workflow (`.github/workflows/release.yml`) does the rest.

1. Update the version number in `lib/siyousho/version.rb`, run `bundle install` so that `Gemfile.lock` follows it, and rename `## [Unreleased]` in `CHANGELOG.md` to `## [X.Y.Z] - YYYY-MM-DD`.
2. Merge that into `main`.
3. Tag the commit and push the tag: `git tag vX.Y.Z && git push origin vX.Y.Z`.

The workflow stops unless the tag is the version in `version.rb`, the commit is on `main` and `CHANGELOG.md` has a section for the version. It then runs the CI jobs, pushes the gem to [rubygems.org](https://rubygems.org) and creates a GitHub release with that CHANGELOG section and the `.gem` file. Started by hand from the Actions tab, it is a dry run that does everything except publishing.

The gem is pushed through [trusted publishing](https://guides.rubygems.org/trusted-publishing/), so the repository holds no API key. This needs to be set up once on rubygems.org: add a GitHub Actions trusted publisher to the `siyousho` gem with the repository `colorbox/siyousho`, the workflow `release.yml` and the environment `release`.

## Contributing

Bug reports and pull requests are welcome on GitHub at https://github.com/colorbox/siyousho. This project is intended to be a safe, welcoming space for collaboration, and contributors are expected to adhere to the [code of conduct](https://github.com/colorbox/siyousho/blob/main/CODE_OF_CONDUCT.md).

## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).

## Code of Conduct

Everyone interacting in the Siyousho project's codebases, issue trackers, chat rooms and mailing lists is expected to follow the [code of conduct](https://github.com/colorbox/siyousho/blob/main/CODE_OF_CONDUCT.md).
