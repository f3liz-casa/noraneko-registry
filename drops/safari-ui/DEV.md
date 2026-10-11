# safari-ui を触るときの開発メモ

この drop の UI(上段のツールバー、タブ列、信号と Marionette 印の位置)を変えるときの手順と、
詰まった点のまとめです。

## 0. 先に確認すること

- パスの綴りは `03_개발_및_IT_프로젝트`(韓国語の「프로젝트」)です。`プロジェクト` と書くと、
  別の場所にファイルができます(実際に二度やりました)。
- Ruby のスクリプトは、ロケールを UTF-8 にして走らせます:
  `export LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8`
  (付けないと、日本語の drop.toml で `US-ASCII` のエラーになります)。
- deno は `/Users/nyanrus/.local/bin/mise exec -- deno …` で呼びます(PATH に無い)。

## 1. ファイルの場所

作業のルート: `/Users/nyanrus/Downloads/gemini/03_개발_및_IT_프로젝트/repos/noraneko-registry`

```
drops/safari-ui/
  drop.toml                         宣言(権限、版、commands、chrome_style)
  src/safari-ui/ops/safari-ui.tsubaki   logic と view、setup の style(生の CSS)
  src/safari-ui/ops/Style.tsubaki       見た目(データ。CSS は殻が作る)
  src/safari-ui/strings.toml            文言(en / ja)
  tests/list.calls, list.out            golden テスト(効果の筋)
  dev/install-bidi.js                   開発用の入れ直しスクリプト(drop には入らない)
```

## 2. 変えたら回す順番

```sh
cd "/Users/nyanrus/Downloads/gemini/03_개발_및_IT_프로젝트/repos/noraneko-registry"
export LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8
S=_stage/safari-ui

# 検査(宣言と使っている効果が合うか。setup の style を読むには .tsb も渡す)
ruby -E UTF-8:UTF-8 scripts/check-drop.rb drops/safari-ui $S/_deps/std-tsubaki-runtime/ops.tsb $S/_dist/safari-ui/ops.tsb

# 組み直し(--dev で版に四つ目が付き、同じ版のまま中身が変わる事故を防ぐ)
ruby -E UTF-8:UTF-8 scripts/build.rb --dev drops/safari-ui

# golden を取り直す(差分を読んでから。効果が変わっていないことを確かめる)
ruby -E UTF-8:UTF-8 scripts/drop-test.rb drops/safari-ui $S/_deps/std-tsubaki-runtime/ops.tsb $S/_dist/safari-ui/ops.tsb --record

# 棚に反映する(build.rb は棚を書かない。shelf.rb を忘れると、古い版が配られ続ける)
ruby -E UTF-8:UTF-8 scripts/shelf.rb
```

版は、組み直すたびに `1.x.0.<数字>` の四つ目が変わります。drop.toml の `version` も
一つずつ上げておくと、どの版を入れたか見分けやすくなります。

## 3. ブラウザに入れ直す

1. Marionette 付きで起動する(下の「4」)。
2. 入れ直す:
   ```sh
   cd "/Users/nyanrus/Downloads/gemini/03_개발_및_IT_프로젝트/repos/noraneko"
   /Users/nyanrus/.local/bin/mise exec -- deno run -A /Users/nyanrus/Downloads/gemini/03_개발_및_IT_프로젝트/repos/noraneko-registry/drops/safari-ui/dev/install-bidi.js
   ```
   設定の頁を開いて「新しいのを、ねこにいれる」→「許して、ねこにいれる」を押します。
   押す文言が違うと、ボタンが見つからずに何もしません。
3. 確かめる: ログ(`_dist` の起動ログ)に `installed safari-ui@… <版>` が出ること。

**BiDi のセッションは、途中で止まると残ります。** 次の接続で
`Maximum number of active sessions` が出たら、ブラウザを起動し直してください。
スクリプトは `session.end` を必ず呼ぶ形(finally)にしてあります。

## 4. Marionette で見る(撮る・測る)

起動(dev プロファイルに `marionette.port 2829` が入っている前提):

```sh
cd "/Users/nyanrus/Downloads/gemini/03_개발_및_IT_프로젝트/repos/noraneko"
PROF="$PWD/_dist/profile/test"
for p in $(pgrep -f "Noraneko.app/Contents/MacOS/noraneko --profile"); do kill $p; done; sleep 6
MOZ_MARIONETTE=1 nohup "$PWD/_dist/bin/noraneko/Noraneko.app/Contents/MacOS/noraneko" \
  --profile "$PROF" --remote-debugging-port 5180 --remote-allow-system-access --marionette &
```

窓の撮影と、chrome の JS の実行は、Marionette の補助スクリプトで行います:

```sh
cd "/Users/nyanrus/Downloads/gemini/03_개발_및_IT_프로젝트/repos/noraneko/browser-features/chrome/features/tabbrowser/tests/headless"
echo 'return "ok"' | SHOT=/path/to/win.png python3 marionette-eval.py     # 窓を撮る
echo 'return document.title' | python3 marionette-eval.py                # chrome で JS を実行
```

測るときの定番:

```js
// 要素の位置と大きさ
const r = document.getElementById("nora-safari-ui").getBoundingClientRect();
// 信号の箱(高さのある方を取る。高さ 0 の箱もあるので注意)
const b = [...document.querySelectorAll(".titlebar-buttonbox-container")].map(e => e.getBoundingClientRect()).filter(x => x.height > 0)[0];
// 位置の基準になっている先祖(transform / contain / will-change が無いか)
```

**撮った画像は、Read ツールで開いて見る**のが早いです(座標は、撮った画像の縮尺に注意)。
画面の写真(ユーザーのスクショ)は、Retina で約 2 倍です。

## 5. 見た目の決め方(この UI で分かったこと)

- **上段の高さと信号の位置**: `safari-ui.tsubaki` の `PRESETS` にまとめてある。
  `narrow`(前の高さ)と `safari`(Safari の高さ)を切り替える。`PRESET` の一行を変える。
  信号の箱の上端は、`上段の高さ/2 - 7`(信号の高さ 14 の半分)。
- **Firefox のバーを隠す**: ツールバーを畳む(collapse)と、中の信号の箱も一緒に消える。
  そのため、`#TabsToolbar, #nav-bar` を `visibility: hidden; height: 0;` で見えなくする。
  信号の箱だけは `visibility: visible !important` で見えたままにする。
- **位置は絶対座標で書く**: 相対の値(`top: -20px` など)は、基準が環境で変わるので外れる。
  基準を窓にするには、先祖の `contain` / `will-change` / `transform` を消す
  (`body { contain: none }`、`#urlbar { contain: none; will-change: auto }`)。
  そのうえで、`position: fixed; top: …; left: …`(窓の左上からの座標)。

- **全画面の信号**: macOS の全画面では Firefox が信号の箱を消し(`display: none`)、本物の信号は
  上の黒いバーが降りたときだけ OS が描く(Marionette の撮影には写らない)。降りた量は、窓の
  `MacFullscreenMenubarRevealUpdate`(0 〜 32px、降りる間に何度も来る)で分かる。この drop は
  `Watch(fullscreen = ["state", "reveal"])` で聞いて、左の余白を 0 → 68px にする(`left_pad`、
  終わり際に少し行き過ぎて戻る)。本体のツールバーの押し下げは `own_fullscreen_reveal` で止めている。
  確かめるときは、窓に CustomEvent を送るとよい(本物のマウスが要らない):
  `window.dispatchEvent(new CustomEvent("MacFullscreenMenubarRevealUpdate", {detail: 16}))`

## 6. Tsubaki の文法で詰まった点

`TODO(lang)` として残していたもの。今の状態:

- `:text_align => :center` は、いまの tsubakic で解析できる(古い版の話だった)。`:center` のまま書く。
- `100%` は書けないまま。`%` は剰余の演算子なので、前置きの数に付けると `a % b` と区別できない。`100pct` と書く。
- `-20px` と `0px - 20px` は、std-tsubaki-runtime に `-(Len, Len)` と `-(0, Len)` を足した
  (前置きの `-` は parser が `0 - x` に畳むので、0 から引くときだけ符号替えとして受ける)。
  ただし **次の std-tsubaki-runtime の版から**。それまでは `-20 * px` と書く。
  単位がちがうものは `Calc` になって、殻が `calc(100vw - 20px)` と印字する(`min` / `max` も同じ。
  `vw` `vh` `vmin` `vmax` の名前もある)。ただし 0 以外の数から長さは引けない(`5 - 3px` は error)。
- 単位は `数 * px`(std の `Len`)。計算もできる: `46em * 1.26`、`100pct`、`100vw - 20px`、`min(80vw, 1100px)`(単位がちがえば `calc()` になる)。
- 状態の更新は `AppState(s; hover = true)` と書く(s を写して、書いた項目だけ変える)。全項目を並べない。

## 7. 罠のまとめ

- **Marionette の印(赤いロボット)**: Marionette を付けて起動すると、URL 欄の中に
  `#remote-control-box` が出ます。通常の起動では出ません。
  見た目の確認では、これが写り込むことを忘れずに。
- **ブラウザの窓が出ない・古い版のまま**: 棚(`shelf.rb`)を回し忘れている。
  入れ直しのボタンを押すまで、ブラウザは新しい版を入れません。
- **drop-test の NameError**: `scripts/drop-test.rb:76` の案内文の変数の誤り。判定は正しいので無視してよい。
- **check-drop の「宣言していて使っていない」**: `chrome_style` は、setup の style を読むのに
  `.tsb` を渡したときだけ分かる。`check-drop.rb` に `.tsb` を付けて実行する。
- **変更の取り消し**: 試しに入れた CSS は、`document.getElementById("…").remove()` で外せる。
  drop の CSS は、入れ直すか外すと消える。

## 8. まだ残っていること

- タブのドラッグでの並べ替え(語彙に無い)。
- Safari の翻訳アイコン(対応する命令が無い)。
- ページメニューの三項目(妨害要素を隠す / 拡張機能の説明 / 通知)。対応する命令が無いので、薄く出しているだけ。
- お気に入りは Apple / Bing / Google の固定の三つ(Safari のお気に入りを読む手段が無い)。
- 候補を矢印キーで選ぶ操作。
- 窓が非アクティブのときの、灰色の信号。
- 実機で確かめること: 全画面の遷移の見え方、窓のドラッグ(上段の空いたところ)。

片づいたもの: URL の変化に追随するアドレス欄(`TabsChanged`)、黄と緑の丸の命令(`minimize-window` / `toggle-fullscreen`)、
共有(`share-page`)、タブ概観(`open-firefox-view`)、本物のアドレスバーでの Enter と候補(`UrlbarEnter` / `UrlbarSuggest`)。

## アプリメニュー(一番左の「Noraneko」)

`start` が `AppMenu(mac_menu(), "AppMenuHit")` を出して、Safari の並びに組み直す(本体の項目も並べる)。
押された項目は `AppMenuHit(id)` で戻り、`MAC_COMMANDS` の命令を実行する。仕組みは `std-actor` の
`src/lib/macMenu.ts` の頭の説明と、noraneko 側の `native/macos-app-menu/`(Swift の dylib)を読む。

- **dylib が要る**: `native/macos-app-menu/build.sh` で作る。開発では、起動のとき環境変数で渡す:
  `NORANEKO_APP_MENU_DYLIB="…/noraneko/native/macos-app-menu/libnoraneko_menu.dylib"`。
  無ければ(または macOS でなければ)、何も起きない。配るときは、本体の GreD に `libnoraneko_menu.dylib` として置く。
- **ctypes の callback は使えない**(macOS 本体から呼ばれると落ちる)。押された項目は、本体の Share の枠
  (隠しウィンドウの `menu_referralsPage`)を通って、JS の `command` リスナーに届く。
- **アイコン**: `NSMenuItem.image` は、この本体のメニューでは描かれない。dylib が、タイトルの頭に SF Symbol を
  埋め込んでいる(`symbol` を付けた項目)。
- **「プロファイルを作成…」**: 本体のプロファイル機能(`SelectableProfileService`)が有効なときだけ動く。
  `--profile <パス>` で起動する開発環境では、無効なので動かない(`profiles.ini` に載るプロファイルなら動くはず)。
- x86_64 の dylib は macOS 13 以上(arm64 は 11 以上)。

## 見た目の書き方(HTML と CSS を一か所で、文字列なしで)

- **基本は、その場で書く**: `div((display = :flex, gap = 4px, on_click = Tool("x")), [kids])`。先頭の NamedTuple に、
  CSS・属性・イベントを名前で並べる(`std` の `h` / `div` / `span` / `button` / `img` / `input`)。振り分けは殻
  (`std-actor/src/lib/unify.ts`): `on_*` はイベント、abi の props の名前は属性、それ以外は CSS(width / height / flex は CSS)。
  値が `nothing` の名前は、書かなかったのと同じ。
- **疑似クラス**: `hover = (background_color = Theme.hover,)`(`active`、`focus`、`focus_visible`、`focus_within` も)。
  Style の Dict の中でも、`:hover => Dict(…)` と、引用符なしで書ける(値が style のときだけ疑似クラスになる)。
- **名前をつけて使い回す見た目**(条件で変わる、何度も出る)だけ、`Style.tsubaki` に書いて `Dict("style" => Style.x())`。
- **値は型で**: キーワードは `:flex_end`(`_` は `-` になる)、複合の値は並び(`[1px, :solid, rgba(255, 255, 255, 0.1)]`、
  `[:opacity, 0.12s, :ease]`)、関数は `rgba` / `rgb` / `minmax` / `rotate` / `brightness` / `linear_gradient`(`Fn`)。
  数の `0` は、`px` が付く(`0px`)。どうしても足りない所だけ、文字列で書ける(`"…"`)が、`url(` は殻が断る。
- **CSS の名前は、abi/v1.json の `css`**(動いている Firefox から取った表)。綴りの間違いは、殻が警告して落とし、
  ビルドで `css-snapshot` が止める。`--x` の変数は通る。表に足りなければ、Firefox から取り直す
  (`Object.getOwnPropertyNames(Object.getPrototypeOf(document.documentElement.style))`)。
- **書き換えの安全網**: `tests/css.snapshot`(golden の style を、殻の `rule()` と `unify()` に通した、CSS・属性・
  イベントの一覧)。build が毎回 `--check` する。見た目が変わるのが意図なら、
  `deno run -A scripts/css-snapshot.ts drops/safari-ui/tests/list.out --record` で取り直す(差分を読んでから)。
- **Tsubaki の言語で、まだ書けないもの**: `; kw...`(任意の名前のキーワード引数)、`Dict(d..., :a => 1)`、`f(; d...)`、`s[4:end]`。
  `kw...` が入れば、`div(kids; display = :flex)` の形も、同じ殻で作れる。
