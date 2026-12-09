# siyousho テスト設計

目的: gem の機能（テストの各文の前にスクリーンショットを撮り、仕様書を生成する。2026-11-20 以降は JSON を記録し、そこから HTML を生成する。§8）を
テストで担保し、安心してリファクタリングできる状態にする。その上で CI を整備する。

## 1. 現状の実測結果（2026-10-28）

`lib/siyousho.rb` の挙動を、Rails.root と Capybara セッションをスタブした子プロセスと、
ダミー Rails アプリで実測した。

| # | 事象 | 結果 | 影響 |
|---|---|---|---|
| F-1 | 本文が 1 文だけのテスト | `NoMethodError: undefined method 'location' for nil` | テストがエラーになる |
| F-2 | 本文が空のテスト | `NoMethodError: undefined method 'children' for nil` | 同上 |
| F-3 | ソースにアポストロフィ（`"it's"`）を含む | 差し込みコードが `'...'` で囲まれるため `SyntaxError` | 同上 |
| F-4 | ステップに `<` `>` `&` を含む | エスケープされず HTML に出力 | HTML が壊れる |
| F-5 | ブラウザを使わない `ActiveSupport::TestCase` のテストが同じプロセスにある | 全文の前で `save_screenshot` が呼ばれ `rack-test requires a rack application` でエラー | 実アプリでは system test 以外が全滅する |
| F-6 | `require "siyousho"` を Minitest 読み込み前に行う | `NameError`（`Runnable`） | 読み込み順に依存 |
| F-7 | `<meta charset>` がない | 日本語のタイトル・ラベルがブラウザで文字化けし得る | 表示 |
| F-8 | 複数行の文（`do ... end`）のラベル | Unparser による正規化で `{ |i,| ... }` に変形 | 仕様書としての可読性 |
| F-9 | 同名テストが複数クラスにある | 出力ファイル名がメソッド名のみなので上書き | 仕様書の欠落 |
| F-10 | 文間のコメント、日本語テスト名、ローカル変数の引き継ぎ | 期待通り | - |

F-1〜F-4, F-6, F-7 は修正対象の不具合。F-5, F-8, F-9 は仕様の決定が必要（§4）。

## 2. テストの層構成

| 層 | 対象 | 実行形態 | 速度 | 備考 |
|---|---|---|---|---|
| L1 ユニット | HTML 生成、ソース解析と差し込み（純粋関数） | 同一プロセス | 速い | gem を `siyousho/document`, `siyousho/instrumenter`（パッチを当てない）と `siyousho/minitest`（パッチ）に分割し、前者だけを読み込む |
| L2 機能 | Minitest への統合（`run` の差し替え、ライフサイクル、結果集計） | 子プロセスで fixture を実行し、出力と文書を検証 | 1 ケース 0.2 秒程度 | 既存の `test/fixtures/instrumented_run.rb` 方式を汎用ハーネス化。Rails 非依存で `test "..." do` 形式も模倣する |
| L3 E2E | 実 Rails + 実 Chrome | ダミーアプリの system test | 遅い | 最新 Rails × gem がサポートする Ruby。Minitest.after_run で文書を検証（既存） |

方針:
- 期待挙動は「ユーザーから見える出力」（文書の内容・ファイル配置・テスト結果の集計）で書き、
  内部実装（Minitest の内部 API）に依存させない。
- 不具合修正と仕様変更はテストを先に書いてから行う（1 件 = 1 コミット）。

## 3. テスト観点一覧

優先度: P1 = 機能の中核・必須、P2 = 品質・堅牢性、P3 = あれば良い。
状態: OK = 現状満たす、BUG = 要修正、DEC = 仕様決定待ち（§4）、NEW = 追加確認。

### A. ソース解析と差し込み（L1 を中心に、L2 で確認）

| ID | 観点 | 期待挙動 | 優先 | 状態 |
|---|---|---|---|---|
| A1 | `def test_x` 形式、複数文 | 各トップレベル文の直前にスクリーンショットが 1 回 | P1 | OK |
| A2 | Rails の `test "..." do` ブロック形式 | 同上 | P1 | OK |
| A3 | 本文が 1 文 | 1 ステップとして扱う | P1 | BUG (F-1) |
| A4 | 本文が空 | ステップなし、文書なし、テストは成功 | P1 | BUG (F-2) |
| A5 | ローカル変数が文をまたいで参照できる | `a = 1` の次の文で `a` が使える | P1 | OK |
| A6 | `self` のメソッド・setup で定義したインスタンス変数が使える | `assert_*`, `visit`, `@user` が解決する | P1 | OK |
| A7 | 複数行の文（ブロック、メソッドチェーン） | トップレベル 1 文 = 1 ステップ。ブロック内部は差し込まない | P2 | OK |
| A8 | 文間のコメント・空行 | 壊れない。コメントはステップにならない | P2 | OK |
| A9 | ソースにシングルクォート／アポストロフィ | 正しく動く | P1 | BUG (F-3) |
| A10 | ヒアドキュメントを含む文 | 1 ステップとして動く | P3 | NEW |
| A11 | endless def、1 行の `{ }` ブロック | 動くか、明確なエラーで制限を示す | P3 | NEW |
| A12 | ソースが取得できない／パースできない（新文法など） | そのテストだけがエラーとして報告され、他のテストは続行 | P2 | NEW |

### B. ステップのラベル（L1）

| ID | 観点 | 期待挙動 | 優先 | 状態 |
|---|---|---|---|---|
| B1 | ラベルの形式 | 決定事項 D-2。推奨は「書かれたままのソース」 | P1 | DEC |
| B2 | HTML 特殊文字 | `<` `>` `&` `"` がエスケープされる | P1 | BUG (F-4) |
| B3 | 複数行ラベル | 改行を保った表示（`<pre>` 等） | P2 | DEC (D-2 に従属) |

### C. スクリーンショット（L1 スタブ + L3）

| ID | 観点 | 期待挙動 | 優先 | 状態 |
|---|---|---|---|---|
| C1 | 呼び出しと保存先 | 文ごとに `Capybara.current_session.save_screenshot` が 1 回、テスト別ディレクトリに連番 `N.png` | P1 | OK |
| C2 | HTML からの参照 | HTML と同じ階層からの相対パス | P1 | OK |
| C3 | 撮影できない（ドライバ非対応、セッション未起動） | 決定事項 D-4 | P1 | DEC |
| C4 | 前回実行の残骸 | テスト開始時にそのテストの出力ディレクトリを空にする | P2 | DEC (D-5) |

### D. 文書生成（L1）

| ID | 観点 | 期待挙動 | 優先 | 状態 |
|---|---|---|---|---|
| D1 | ステップが 0 件 | HTML を書かない | P1 | OK |
| D2 | 構造 | title = テスト名、ステップ順に見出し + 画像 | P1 | OK |
| D3 | 画像なしステップ | 見出しのみ | P2 | OK |
| D4 | 文字コード | `<meta charset="utf-8">` を出力。日本語が化けない | P1 | BUG (F-7) |
| D5 | 出力先 | `Rails.root/tmp/仕様書/` | P1 | OK |
| D6 | ファイル名 | 決定事項 D-3（クラス名を含める、記号をサニタイズ） | P1 | DEC (F-9) |
| D7 | 日本語テスト名 | ファイル名・タイトルに使える | P1 | OK |

### E. Minitest ライフサイクル統合（L2）

| ID | 観点 | 期待挙動 | 優先 | 状態 |
|---|---|---|---|---|
| E1 | フックの順序 | before_setup → setup → after_setup → 本文 → before_teardown → teardown → after_teardown の順で、文書は teardown 段階で書かれる | P1 | OK |
| E2 | 失敗するテスト | 失敗した文の直前までのステップで文書が生成され、結果は failure | P1 | OK |
| E3 | 例外で落ちるテスト | 同上、結果は error | P1 | OK |
| E4 | skip | 決定事項 D-6 | P3 | DEC |
| E5 | 結果集計 | runs/assertions/failures/errors/skips がパッチなしの Minitest と一致 | P1 | OK |
| E6 | テスト間の独立 | 複数テスト・複数クラスでステップが混ざらない | P1 | OK |
| E7 | 計測の適用範囲 | ブラウザを使わないテストが同居しても壊れない | P1 | DEC (F-5) |
| E8 | スレッド並列（`parallelize_me!`） | 状態がテストインスタンスごとに分離されている | P3 | DEC |
| E9 | Minitest 5.25 / 5.26 / 5.27 / 6.0 / 6.1 | 同一挙動 | P1 | CI は最新のみ（§5.1）。旧版は 2026-11-20 に手元で確認 |
| E10 | Rails のプロセス並列（workers） | 各ワーカーが自分のテストの文書を書く | P2 | NEW (L3) |

### F. 読み込みと依存（L2 / CI）

| ID | 観点 | 期待挙動 | 優先 | 状態 |
|---|---|---|---|---|
| F1 | `require "siyousho"` 単体 | Minitest を自分で require し、順序に依存しない | P2 | BUG (F-6) |
| F2 | Rails / Capybara がない環境 | 読み込みは成功し、使用時にだけ必要 | P2 | OK |
| F3 | gemspec の依存宣言 | 決定事項 D-7（minitest の対応範囲を宣言） | P2 | DEC |
| F4 | `gem build` | ビルドでき、ビルドした gem から require できる | P2 | NEW (CI) |

### G. E2E（L3、ダミー Rails アプリ）

| ID | 観点 | 期待挙動 | 優先 | 状態 |
|---|---|---|---|---|
| G1 | 実ブラウザの PNG | 有効な PNG が各ステップに存在 | P1 | OK |
| G2 | フォーム操作 | click / fill_in の各ステップが記録される | P1 | OK |
| G3 | 日本語のテスト名 | Rails の `test "日本語" do` で文書が生成される | P1 | NEW |
| G4 | `within` 等の複数行ステップ | 1 ステップとして記録される | P2 | NEW |
| G5 | 非 system test の同居 | モデル／コントローラのテストを含む `bin/rails test:all` が通る | P1 | NEW (E7 決定後) |
| G6 | バージョン | 最新の Rails × 最新の Ruby × 最新の Minitest（§5.1） | P1 | OK |

## 4. 決定が必要な事項（推奨つき）

| ID | 事項 | 選択肢 | 推奨 |
|---|---|---|---|
| D-1 | 計測の適用範囲（E7） | (a) 全 Minitest テスト（現状） (b) `ActionDispatch::SystemTestCase` には自動適用、それ以外は `include Siyousho::Minitest` でオプトイン (c) 常にオプトイン | (b)。Rails では何もせず動き、実アプリの他のテストを壊さない |
| D-2 | ステップラベル（B1） | (a) Unparser で正規化（現状） (b) 書かれたままのソース | (b)。仕様書として読みやすく、Unparser 依存と Ruby 4.0 の警告もなくなる |
| D-3 | 出力ファイル名（D6） | (a) `tmp/仕様書/<テスト名>.html`（現状） (b) `tmp/仕様書/<クラス名>/<テスト名>.html` と `<クラス名>/<テスト名>/N.png` | (b)。衝突しない。`/` などはサニタイズ |
| D-4 | 撮影失敗時（C3） | (a) テストをエラーにする (b) 画像なしステップとして続行 | (a)。D-1 で適用範囲を絞れば失敗は設定ミスであり、黙って欠けるより良い |
| D-5 | 残骸の掃除（C4） | (a) 放置 (b) テスト開始時にそのテストの出力を削除 | (b) |
| D-6 | skip（E4） | (a) skip までのステップで文書を作る (b) skip したテストは文書を作らない | (b) |
| D-7 | gemspec（F3） | minitest を runtime 依存として `>= 5.25, < 7` を宣言するか | 宣言する。パッチ対象の範囲を利用者に明示できる |
| D-8 | ファイル分割（L1） | `siyousho/document`, `siyousho/instrumenter`, `siyousho/minitest` に分ける | 分ける。ユニットテストの前提 |
| D-9 | RuboCop | 設定を `single_quotes` に変更し自動修正する | 変更する。コードの実態に合わせ、lint ジョブを緑にする |

## 5. CI 整備案

| ジョブ | 内容 | 状態 |
|---|---|---|
| build | Ruby 3.3 / 3.4 / 4.0 × Minitest 6.0 / 5.27 / 5.26 で `rake test`（L1 + L2） | あり |
| lint | RuboCop | あり（D-9 で緑にする） |
| package | `rake build` → ビルドした gem を install → `ruby -e 'require "siyousho"'`（F4） | 追加 |
| integration | ダミーアプリ。D-1 の後は `bin/rails test:all` にして G5 も検証。生成物を artifact 化 | あり（変更） |
| （任意） | integration を Minitest 5.27 でも実行（既存アプリ相当） | 検討 |

### 5.1 CI の組み合わせ（2026-11-20）

上の整備案から変更し、CI は「最新の Ruby × 最新の Minitest × 最新の Rails」の 1 パターンだけを実行する。ジョブは 4 つである。

| ジョブ | Ruby | 依存 | 内容 |
|---|---|---|---|
| build（L1 + L2） | 最新の安定版（`ruby-version: ruby`） | `gemfiles/latest.gemfile`（固定なし。最新の Minitest と Prism） | `rake test` |
| lint | 最新の安定版 | 本体の Gemfile | RuboCop |
| package | 最新の安定版 | 本体の Gemfile | ビルドした gem を Bundler の外で install して require |
| integration（L3） | 最新の安定版 | ダミーアプリの Gemfile（固定なし。最新の Rails と Minitest） | `bin/rails test:all` |

経緯と判断:
- 一度は Ruby 3.3 / 3.4 / 4.0 × Minitest 5.25〜6.1 × Prism 1.x / 2.x、Rails 7.2 / 8.0 / 8.1 × Minitest 5.x / 6.x、
  Ruby head、Rails edge まで広げた（43 ジョブ）が、組み合わせが多すぎるため最新の 1 パターンに絞った。
- 広げた時点の組み合わせは、手元にない Ruby 3.3 と head を除き、Ruby 3.4.7 と 4.0.10 で成功を確認している。以後、gemspec が許す古いバージョン
  （Ruby 3.3、Minitest 5.25〜6.0、Prism 1.x、Rails 7.2 / 8.0）は CI では検証されない。
- バージョンは固定しない。`ruby-version: ruby` と lockfile のない bundle により、新しい Ruby / Minitest / Prism / Rails が
  出ると次の実行から自動的にそれを使う。マトリクスの保守は不要になるが、新版が原因で CI が赤くなることはある。
- `gemfiles/latest.gemfile` には RuboCop を入れない（RuboCop が Prism を 1.x に固定するため）。lint は本体の Gemfile で行う。
- ダミーアプリの `RAILS_VERSION` / `MINITEST_VERSION` は、古い組み合わせを手元で確かめる手段として残した。

GitHub Actions での確認（2026-11-20、ubuntu-26.04、Ruby 4.0.10、Rails 8.1.4.1、Minitest 6.1.0）:
- `workflow_dispatch` を追加し、マージ前のブランチでも `gh workflow run main.yml --ref <branch>` で実行できるようにした。
  この方法で 4 ジョブすべての成功を確認した（integration の成果物 `siyousho-output` も上がる）。
- 実行して初めて分かった不具合が 2 つあった。どちらも手元の YAML の読み込み確認では見つからない。
  - lint: ランナーのイメージは各系列の最新パッチしか持たず、`.ruby-version` の 3.4.7 を入れられなかった。
    他のジョブと同じ最新の安定版に変えた。`.ruby-version` は手元の開発用として残す。
  - package: `run:` に素の YAML スカラーで書いた `ruby -e '... #{Siyousho::VERSION} ...'` は、` #` 以降がコメントになり
    シェルに渡る前に切れていた。ブロックスカラーに変えた。
- ジョブのトークンは `contents: read` に絞った。

## 6. 実装順序

1. 決定事項 D-1〜D-9 を確定する。
2. L1 の下地: ファイル分割（D-8）。挙動は変えない。
3. 現状 OK の観点を L1 / L2 で固定する（特性テスト）: A1 A2 A5〜A8, C1 C2, D1〜D3 D5 D7, E1〜E3 E5 E6, F2。
4. 不具合を 1 件ずつテスト先行で修正: A3, A4, A9, B2, D4, F1。
5. 仕様変更をテスト先行で実装: E7 (D-1), B1 (D-2), D6 (D-3), C3 (D-4), C4 (D-5), E4 (D-6), F3 (D-7)。
6. L3 を拡張: G3, G4, G5。CI に package ジョブ追加、lint を緑化（D-9）。
7. 安全網ができた後に `run` の差し替えを `prepend` + `super` に書き直し、状態をインスタンス単位にする（E8）。

## 7. 実装結果（2026-10-28）

決定事項 D-1〜D-9 はすべて推奨案で実装した。§3 の BUG はすべて修正、DEC はすべて決定どおり、NEW は
A10（ヒアドキュメント）、A11（endless def）、A12（読めない／パースできないソースはそのテストのエラー）、
F4（CI の package ジョブ）、G3〜G5 を実装した。E10（Rails のプロセス並列）は未検証。

計画からの差分:
- 旧挙動の特性テスト（§6 の 3）は省いた。承認された仕様変更でラベル・出力先・適用範囲が変わるため、
  新仕様に対するテストを直接書いた。
- 構文解析を parser gem から Prism に切り替えた（Ruby 3.4 以降の文法に対応し、警告も消える）。
  ヒアドキュメントの本文は文の位置情報に含まれないため、Instrumenter が明示的に取り込む。
- `run` の差し替えは `prepend` + `super` 方式で実装し、状態はテストインスタンスに持つ（E8 も解消）。

## 8. JSON 文書を経由する出力（2026-11-20）

HTML を Recorder の状態から直接生成するのをやめ、テストの記録を JSON として書き出し、その JSON テキストから
HTML を生成する構成にした。

```
Recorder --(Document#to_json)--> <test_name>.json --(Html.render(json))--> <test_name>.html
```

- `Siyousho::Document` が記録そのもので、シリアライズされるのはこれだけである。キーは `test_class`、`test_name`、
  `steps[{label, image}]`。タイトルは保存せず、2 つの名前から導出する。
- `Siyousho::Html.render` は JSON テキストだけを受け取る（`new` は private）。HTML に出る情報は必ず JSON にあり、
  「JSON を検証すれば記録内容を検証したことになる」が構造的に成り立つ。
- ラベルは書かれたままの文字列で保存する。HTML エスケープは表示の都合なので `Html` 側だけが行う。
- JSON は常に妥当な UTF-8 とする。ソースのエンコーディングが UTF-8 以外なら変換し、不正なバイトは U+FFFD に置き換える。
  json gem のバージョンによって不正な文字列の扱い（例外／警告）が違うため、gem 側で正規化して差をなくした。

### テストの重心

記録内容に関する期待はすべて JSON に対して書き、HTML のテストは最小限にする。

| 対象 | テスト | 件数 | 観点 |
|---|---|---|---|
| JSON（L1） | `test/test_document.rb` | 29 | 内容（キーと順序、ステップ順、0 件、画像なし、名前空間、タイトルを保存しない）、文字列の忠実性（HTML 特殊文字を変換しない、複数行、ヒアドキュメント、引用符とバックスラッシュ、制御文字、日本語を `\uXXXX` にしない、BMP 外と U+2028/2029）、UTF-8（不正バイト、EUC-JP / Windows-31J / US-ASCII、バイナリ文字列、名前と画像パス）、書式（整形済みテキストの完全一致、末尾改行、決定性、入力を変更しない）、読み込み（往復、キー順や空白に依存しない、未知のキーを無視、JSON でない入力と形の違う 13 通りを `Siyousho::Error` で拒否） |
| JSON（L1、ファイル） | `test/test_recorder.rb` | 15 のうち JSON 関連 10 | 配置、サニタイズされたパスと JSON 内の本来の名前、`finish` 後の内容の完全一致、画像が JSON の隣に実在する、`Encoding.default_external` が US-ASCII でも UTF-8 で書く、ステップなし／skip では書かない、前回の JSON を消す、撮影に失敗したステップは含めない |
| JSON（L2） | `test/test_minitest_integration.rb` | 既存の全ケース | ハーネス（`fixture_runner.rb`）が HTML ではなく JSON を読むようにした。加えて、JSON が書かれるテストの完全な一覧、全 JSON がテスト名と実在する画像だけを指すこと、JSON から参照されない画像が残らないこと |
| JSON（L3） | ダミーアプリの `Minitest.after_run` | 全 system test | 生成された JSON が手書きの期待値と完全一致すること、各ステップに有効な PNG があること（§9） |
| HTML（L1） | `test/test_html.rb` | 2 | JSON から題名・UTF-8 宣言・ラベル・画像が順に出ること、HTML 特殊文字のエスケープ |
| HTML（L1〜L3） | 上記の各テスト内 | 各 1 | HTML ファイルが JSON ファイルから生成したものと一致すること（L1、L2）、存在すること（L3） |

これに伴い §3 の観点は次のように読み替える。B2（HTML 特殊文字）は「JSON では変換しない」と「HTML ではエスケープする」に
分かれ、後者だけが HTML のテストに残る。B3、C2、D1〜D4、D7 は JSON に対する期待になった。

テスト自体の検証として、実装に 9 種類の誤りを入れて失敗することを確認した（`scrub` の削除、バイナリ文字列の扱い、
整形の省略、`ascii_only`、タイトルの保存、`image` の型検査の削除、前回の JSON を消さない、サニタイズ後の名前を保存、
HTML エスケープの削除）。`scrub` の削除だけは当初検出できず、バイナリ文字列中の不正バイトのテストを追加した。

## 9. 実ブラウザでの操作ごとの検証（2026-11-20）

§8 までの JSON のテストは、偽のブラウザと `a = 1` のような文で行っていた。実ブラウザを使う L3 は、JSON に空でない
ラベルと有効な PNG があることしか見ておらず、ステップが抜けても順序が入れ替わっても検出できなかった。
そこで L3 を次のように強化した。

### 期待する JSON との完全一致

- `test/dummy_rails_app/test/expected/<TestClass>/<test_name>.json` に、各 system test が生成すべき JSON を置く。
  出力ディレクトリと同じ配置である。
- 期待値は gem の出力を写さず、テスト本文から手で書く（トップレベルの文 1 つが 1 ステップ、ラベルは文のソース、
  画像は `<test_name>/N.png`）。初回は 9 文書 91 ステップを書き起こし、実行結果と一度で一致した。
- `Minitest.after_run` が、成功した system test ごとに次を検査する。期待値のファイルがあること、生成された JSON が
  テキストとして完全一致すること、各ステップの画像が有効な PNG であること、JSON にない画像が残っていないこと、
  HTML があること。違いがあれば最初に異なる行を表示して非 0 で終了する。
- 期待値から 1 ステップを消すと検査が失敗することを確認した。

### 操作の種類ごとのテスト

`test/system/browser_operations_test.rb` に、操作の種類ごとに 1 テストを置いた。ページは `orders`（フォーム）と
`playground`（ダイアログ、要素、ウィンドウ）で、このテストのためだけにある。

| テスト | 通す操作 |
|---|---|
| form controls | `visit` `fill_in`（input / textarea）`select` `unselect` `choose` `check` `uncheck` `attach_file` `click_on` `within_table` `assert_selector` |
| dialogs | `accept_confirm` `dismiss_confirm` `accept_alert` `accept_prompt(with:)`（すべてブロック付き）、戻り値をローカル変数に受けて次の文で使う |
| mouse and keyboard on found elements | `find(...).hover` `send_keys` `set` `click` `double_click` `right_click`、`find_field` `find_button` `first` `all`、`assert_text` `assert_no_text` |
| history and scripts | `click_on` `go_back` `go_forward` `refresh` `execute_script` `evaluate_script` `assert_current_path` `assert_title` |
| windows and frames | `within_frame` `window_opened_by` `within_window` `switch_to_window` `Window#close` |
| scopes and plain Ruby between operations | `within` `within_fieldset` `using_wait_time`、ローカル変数、`each` ブロック、後置 `if`、`assert_field` `has_button?` |

既存の `pages_test.rb`（`click_link` `click_button` と日本語のテスト名）と合わせて、9 テスト 91 ステップになる。
スクリーンショットの内容は自動では検証していない。送信直前の入力済みフォーム、切り替え先のウィンドウ、
ホバー中のメニューの 3 枚を目視で確認した。

### 見つかった制約

gem は文の前に必ずスクリーンショットを撮るため、撮影できない状態を次の文に持ち越すテストは、siyousho なしでは
成功するのに、siyousho ありではエラーになる。どちらも実ブラウザで再現し、撮影を無効にすると成功することを確認した。

| 書き方 | 起きること | 回避 |
|---|---|---|
| `click_button "Save"`（アラートが開く）の次の文で `accept_alert` | `accept_alert` の前の撮影で `Selenium::WebDriver::Error::UnexpectedAlertOpenError` | ブロック付きで 1 文にする |
| `switch_to_window popup` の後に `popup.close`、次の文で `switch_to_window windows.first` | 次の文の前の撮影で `Selenium::WebDriver::Error::NoSuchWindowError` | 先に別のウィンドウへ切り替えてから閉じる |

現状の仕様（D-4: 撮影の失敗はそのテストのエラー）どおりの挙動なので、gem は変更せず README の Notes に書いた。
撮影できないステップを画像なし（`image: null`）で記録して続行する、という仕様変更は選択肢として残る。

もう 1 点、失敗時に Rails が表示する再実行コマンドが `bin/rails test <gem>/lib/siyousho/minitest.rb:34` になる。
失敗箇所の表示（`[test/system/..._test.rb:60]`）は正しい。テストメソッドを `define_singleton_method` で差し替えて
いるため、Rails が参照する `source_location` が gem 内を指すことによる。未修正。

## 10. 画面の記録とレポート（2026-12-02）

JSON を入力にして、仕様の一覧を管理するレポートを生成する機能を追加した。

```
Recorder --(Document#to_json)--> <test_name>.json --(Html.render(json))----------> <test_name>.html
                                        └── 全件 --(Report.render({path => json}))--> index.html / screens.html / transitions.html
```

### 決定事項

| ID | 事項 | 決定 | 理由 |
|---|---|---|---|
| D-10 | 「画面」の単位 | Rails のルート（`users#show`）。ルートがない・Rails でない場合はパス。`Siyousho.screen_resolver` で差し替え可能 | `/users/1` と `/users/2` を同じ画面にまとめるため。タイトルは全ページ共通のアプリが多く識別子に向かない |
| D-11 | 画面情報の記録場所 | 各ステップに `path` `title` `screen` を追加（ページ上にいなければ 3 つとも `null`） | レポートは JSON だけから作る（§8 の原則）。ルートの解決には Rails が要るので、記録時に行う |
| D-12 | ステップと画面の対応 | スクリーンショットと同じく「文の実行前」のページ | 画像と画面名が一致する。連続する 2 ステップの画面が違えば、間の文が遷移の原因になる |
| D-13 | GET 以外で表示されたページ | GET → POST → PATCH → PUT → DELETE の順で最初に一致したルート | ブラウザからは HTTP メソッドが分からない。`POST /orders` の結果画面を `orders#create` にできる。`GET /orders` もある場合は `orders#index` になる（README に記載） |
| D-14 | 生成のタイミング | `Siyousho::Minitest` を最初に include したときに `Minitest.after_run` を 1 つ登録し、出力先の全 JSON から生成。`Siyousho::Report.generate` で手動でも再生成できる | 一部のテストだけ実行しても、他のテストの仕様が一覧から消えない。Rails のプロセス並列での動作は未検証（E10 と同じ） |
| D-15 | レポート生成の失敗 | 警告を出すだけで、テスト結果は変えない | レポートは付随物であり、その不具合で利用者の CI を落とさない。撮影の失敗（D-4）とは扱いを変えた |
| D-16 | 画面情報が読めない場合 | そのテストのエラー（D-4 と同じ） | 撮影が成功した直後に読むので、失敗は撮影の失敗と同種 |
| D-17 | 遷移図の描画 | 依存なしの自前レイアウトで SVG を生成 | 単一ファイルでオフラインでも開ける。gem に JS ライブラリを同梱しない |
| D-18 | HTML 内のパス | セグメントごとに URL エンコードする | `test "User#name ..."` のようなテスト名のファイルにリンクできるようにする |

### テスト

§8 の方針（記録内容は JSON で検証し、HTML は最小限）を引き継ぐ。レポートは「JSON から何を導出するか」をモデルで検証し、ページは構造だけを見る。

| 対象 | テスト | 観点 |
|---|---|---|
| JSON（L1） | `test_document.rb` | `path` `title` `screen` の保存、キー順、null、空タイトルと null の区別、UTF-8 化、型の検査、画面情報のない旧文書の読み込み、`Document#screens` |
| 記録（L1） | `test_recorder.rb` | 各ステップが撮影の後に 1 回だけページを読むこと、読めなければエラーでそのステップは残らないこと |
| ページと画面名（L1） | `test_page.rb` | URL からのパス（クエリとフラグメントを除く、http(s) 以外は null）、タイトル、Rails ルートによる画面名（偽の route set）、GET 以外への fallback、ルートなし、resolver と nil の fallback。`Siyousho.current_page` は子プロセスで確認 |
| 導出（L1） | `test_report.rb` Catalog | 仕様の並び、ファイルパス、画面の一覧、画面ごとの訪問とステップ、ページ外のステップの扱い、遷移と原因の文、開始画面、画面情報のない文書 |
| 遷移図（L1） | `test_report.rb` Graph | 列の割り当て（循環のみの場合を含む）、列内の順序、箱が重ならず図に収まること、各矢印が正しい 2 つの箱の辺を結ぶこと、往復の矢印が重ならないこと |
| ページ（L1） | `test_report.rb` / `test_html.rb` | 3 ページの構造、リンクとアンカーがページ間で一致すること、エスケープと URL エンコード、画面がない場合の表示 |
| ファイル（L1） | `test_report.rb` | 出力先への書き出し、文書がなければ何も書かない、文書でない JSON は警告して除外 |
| 統合（L2） | `test_minitest_integration.rb` | 実行後にレポートが書かれ、JSON から生成したものと一致すること、文書がない実行では書かれないこと、全ステップが偽セッションのページを持つこと |
| E2E（L3） | ダミーアプリ | 期待 JSON（手書き）に 91 ステップ分の `path` `title` `screen` を追加し完全一致。レポート 3 ページの存在、一覧から全テストへのリンク、`users#dashboard` が画面別と遷移図にあること |

期待 JSON の画面情報はテスト本文から書き起こし、初回の実行結果と一致した（新しいウィンドウへの切り替え、`go_back` / `go_forward`、
`POST /orders` の結果画面、スクリプトで変えたタイトルを含む）。

テスト自体の検証として実装に 15 種類の誤りを入れ、14 種類で失敗することを確認した。残る 1 つ（アンカーの算出方法の変更）は
全ページで一貫して変わるため挙動に差がなく、検出対象ではない。ページ内の JavaScript（絞り込み、画面・矢印の選択、
URL フラグメントからの復元）は自動テストの対象外で、ヘッドレス Chrome でイベントを発火させて手元で確認した。

### 既知の制約

- 最後の文の後のページは記録されない（スクリーンショットと同じ）。最後の文が起こした遷移は図に出ない。
- 非同期のナビゲーション（Turbo など）の直後は、次のステップがまだ前のページにいることがある。遷移の原因がその次の文になる。
- レポートは出力先にある全 JSON を対象にするため、削除したテストの文書は `tmp/仕様書` を消すまで残る。
- Rails のプロセス並列（workers）でレポートが親プロセスから全ワーカーの JSON を対象に 1 回書かれることは未検証。
- 遷移図は簡易レイアウトで、矢印の交差の最小化はしていない。

## 11. 指定したときだけ記録する（2026-12-09）

これまではテストを実行すると必ず仕様書を生成していた。通常のテスト実行を遅くしない・変えないために、
明示的に指定した実行でだけ記録するように変更した（破壊的変更）。

| ID | 事項 | 決定 | 理由 |
|---|---|---|---|
| D-19 | 既定の動作 | 記録しない。`SIYOUSHO=1` を付けた実行、または `Siyousho.enabled = true` のときだけ記録する | 毎回のスクリーンショットは遅く、計測は `rescue` を含むテストなどをエラーにする。普段のテストには影響させない |
| D-20 | 指定の方法 | 環境変数 `SIYOUSHO`（`""` `0` `false` `no` `off` は無効、大文字小文字と前後の空白は無視）。`Siyousho.enabled=` は環境変数より優先 | `--siyousho` のようなコマンドラインオプションも実装して試したが、Rails では使えなかった（下記） |
| D-21 | 無効時の `run` | `super` を呼ぶだけ。Recorder を作らず、計測もせず、前回の出力も消さない | gem を入れていない場合と同じ実行にする。前回生成した仕様書は残る |
| D-22 | 判定のタイミング | 各テストの `run` と `after_run` の時点で `Siyousho.enabled?` を見る | include の時点（クラス定義時）ではまだ設定が済んでいないことがある |
| D-23 | ダミーアプリの検査 | 記録していない実行は失敗にする | CI で `SIYOUSHO=1` を付け忘れると、何も検査せずに成功してしまう |

コマンドラインオプションを採らなかった理由: `Minitest.register_plugin` でオプションを追加する実装は、素の Minitest
（`ruby test/x.rb --siyousho`）では動いた。しかし Rails は Minitest が引数を解析し終えた後でテストファイル
（と `test_helper.rb`、つまり gem）を読み込むため、`bin/rails test:all --siyousho` は `invalid option` で終了した。
プラグインファイル（`lib/minitest/siyousho_plugin.rb`）にしても、Minitest 6 は自動探索をしないので読まれない。

### テスト

| 対象 | テスト | 観点 |
|---|---|---|
| 設定（L1） | `test_siyousho.rb` | 環境変数なしは無効、有効・無効になる値、`enabled=` が環境変数に勝つこと |
| 統合（L2） | `test_minitest_integration.rb` | 指定なしの実行では出力先に何も作られず撮影が 0 回であること、計測がないので結果が素の Minitest と同じになること（`rescue` を含むテストと eval で定義したテストが通る）、フックの順序、`SIYOUSHO=0` でも記録しないこと |
| E2E（L3） | ダミーアプリ | `SIYOUSHO=1` で従来どおり全検査が通ること。指定なしでは 10 件のテストが通り、出力先が作られず、検査が失敗を報告すること（手元で確認） |
