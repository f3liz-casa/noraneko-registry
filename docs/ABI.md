<!-- このファイルは scripts/docs.rb が abi/v1.json から書いた。手で直さず、元を直して `ruby scripts/docs.rb` -->
# ABI 1.0: drop に許すこと

殻が drop に許していることの、ただ一つの表。ここから四つが読む: 殻(実行時に断る)、build(手元で断る・印を押す)、店の画面(入れる人に出す日本語)、docs。手で二度書かない。

## permissions

drop.toml に書いて、入れる人の画面に出る許可。`ja` が画面に出る字。

| 名前 | 形 | 画面に出る字 | 注 |
|---|---|---|---|
| `prefs` | names | あなたの設定のうち、ここに挙げたものを読み書きします: {names} | 自分の名前空間(noraneko.&lt;drop の名前&gt;.*)は、書かなくても読み書きできる。それ以外は名指しだけ。 |
| `current_url` | flag | いま見ているタブの URL を知ります |  |
| `open_url` | flag | web のページを、新しいタブで開きます |  |
| `web_frame` | flag | ページを読み込む窓を、この drop が置いた場所に置きます |  |
| `chrome_style` | flag | 自分が置いたもの以外の、ブラウザの見た目も変えます |  |
| `keys` | names | キーボードの {names} を、この drop が受け取ります | 宣言した組み合わせだけ。view が他の &lt;key&gt; を書いたら、その一つだけ置かない。 |
| `commands` | names | ブラウザの、この命令を実行します: {names} | 表(下の commands)に有って、かつここに挙げた名前だけ。どちらか片方でも欠けたら実行しない。 |
| `browser_pages` | names | ブラウザ自身のこのページを、置いた窓に読み込みます: {names} | 名指しだけ。任意の chrome: / about: は開かない。web_frame も要る(窓を置くので)。 |
| `tabs` | level | **read**: 開いているタブのこと(題・固定・音・選ばれているか)を読んで、開いた/閉じた/選ばれたを知ります<br>**write**: 開いているタブのことを読んで、タブを選ぶ・仕舞う(タブ帯から隠す)・また見せることができます | 段は並んでいる順に強い(read の次が write)。増やすのは一つずつ -- その effect を使う drop が出るときに、その effect と一緒に。先に表にだけ載せると、入れる人の画面に裏づけの無い行が出る。"write" にも、閉じるのと動かすのは入っていない(閉じるのは命令の表のほう)。URL は current_url も書いた drop にだけ渡す(Ask("url") と同じ線)。 |
| `tab_marks` | flag | タブに、この drop の目印を付けます(その目印で、タブの見た目を変えられます) | 目印の名前は殻が決める(data-nora-&lt;uuid&gt;-&lt;名前&gt;)ので、他の drop や Firefox 自身の覚書を踏むことが起きない。 |
| `tab_values` | flag | タブに、この drop の覚書を残します(閉じて開き直しても、そのタブに付いてきます) | SessionStore の per-tab value。鍵は殻が nora.&lt;uuid&gt;.&lt;鍵&gt; にする。読み戻す鍵は setup() の tab_values に並べる。 |
| `window_values` | flag | この窓に、この drop の覚書を残します(窓を閉じて戻しても、その窓に付いてきます) | SessionStore の per-window value。鍵は殻が nora.&lt;uuid&gt;.&lt;鍵&gt; にする。読み戻す鍵は setup() の window_values に並べる。タブの覚書と分けてあるのは置き場所が別だから -- 窓のほうは「その窓で何を開いていたか」のような、タブ一枚に属さないことのため。 |
| `prompt` | flag | 字を打つ小さな欄を出して、そのあいだキーボードの焦点を受け取ります |  |
| `menu` | names | ブラウザのこの menu に、行を混ぜます: {names} | 名指しだけ。混ぜるのは末尾で、本体の行は動かさない。 |

## effects

logic が返せる effect。要る permission が無ければ殻が断る。

| effect | 引数 | 要る permission | 何をする |
|---|---|---|---|
| `SetPref` | `name`, `value` | `prefs` | 設定を書く |
| `OpenURL` | `url` | `open_url` | web の URL をタブで開く(http/https だけ) |
| `Ask` | `fields`, `action` | なし | 事実を訊く(要る permission は facts の側) |
| `Measure` | `selector`, `action` | なし | 自分が置いたものの大きさを測る |
| `OpenPopup` | `selector`, `x`, `y` | なし | 自分が置いた menupopup を開く |
| `ReloadFrame` | `selector` | `web_frame` | 自分が置いた窓を読み込み直す |
| `DoCommand` | `name` | `commands` | ブラウザの命令を一つ実行する |
| `Log` | `text` | なし | console に一行 |
| `SetTabAttr` | `tab`, `name`, `value` | `tab_marks` | タブに、この drop の目印を一つ付ける |
| `ClearTabAttr` | `tab`, `name` | `tab_marks` | その目印を外す |
| `SetTabValue` | `tab`, `key`, `value` | `tab_values` | タブに、この drop の覚書を一つ残す |
| `ClearTabValue` | `tab`, `key` | `tab_values` | その覚書を消す |
| `Prompt` | `tab`, `action`, `value`, `placeholder` | `prompt` | そのタブの名札のところに、字を打つ欄を出す |
| `HideTab` | `tab` | `tabs` (write) | そのタブを、タブ帯から仕舞う |
| `ShowTab` | `tab` | `tabs` (write) | 仕舞ったタブを、また見せる |
| `SelectTab` | `tab` | `tabs` (write) | そのタブを選ぶ |
| `SetWindowValue` | `key`, `value` | `window_values` | この窓に、この drop の覚書を一つ残す |
| `ClearWindowValue` | `key` | `window_values` | その覚書を消す |

## facts

`Ask` で訊ける事実。

| fact | 要る permission | 何か |
|---|---|---|
| `uuid` | なし | 新しい uuid を一つ |
| `url` | `current_url` | いま見ているタブの URL |
| `tabs` | `tabs` | この窓の、開いているタブの一覧 |
| `tab` | `tabs` | いま選ばれているタブ |

## tab

一枚のタブが、logic にどう見えるか。`id` は殻がこの窓のために鋳た不透明な字で、そのタブそのものを指す(linkedPanel は使わない -- あれは再起動のたびに作り直されるので、名前が別のタブに落ちる)。`url` は current_url も宣言した drop にだけ入る(それ以外は空の字)。`values` は、その drop 自身の覚書だけ(setup() の tab_values に並べた鍵)。

| 名前 | 中身 |
|---|---|
| `fields` | `id`, `index`, `title`, `url`, `pinned`, `selected`, `hidden`, `muted`, `discarded`, `group`, `container`, `values` |

## tab_events

setup() の watch = Watch(tabs = [...]) に並べられる出来事。殻が窓のタブの並びで聞いて、TabsChanged(kind, tab, tabs) という一つの action にして渡す。

| 名前 | 中身 |
|---|---|
| `open` | `event`: TabOpen<br>`ja`: タブが開いた |
| `close` | `event`: TabClose<br>`ja`: タブが閉じる |
| `select` | `event`: TabSelect<br>`ja`: タブが選ばれた |
| `move` | `event`: TabMove<br>`ja`: タブが動いた |
| `attr` | `event`: TabAttrModified<br>`ja`: タブの題などが変わった |
| `restore` | `event`: SSTabRestored<br>`ja`: タブが前回から戻ってきた |
| `dblclick` | `event`: dblclick<br>`ja`: タブが二度押しされた<br>`note`: browser.tabs.closeTabByDblclick が立っているときは渡さない -- そのときは、その手つきの意味を、もう決めた人が居る。 |

## menus

`at: "menu"` で行を混ぜられる、本体の menupopup。行は末尾に足す(MenuSectionLayout は、どの section にも属さない子を途中で見つけると投げる。末尾の一続きだけが空いている)。`about` は、その menu が何についての menu か -- "tab" なら、右クリックされたタブの目印が host に写って、その行から起きる action に tab が入る。

| 名前 | 中身 |
|---|---|
| `tabContextMenu` | `ja`: タブの右クリック<br>`id`: tabContextMenu<br>`about`: tab |

## mark_attr

タブの目印の、本当の名前。drop は短い名前で書き(SetTabAttr(tab, "name", …))、長いほうにするのは殻。生の CSS(setup().style)の中の {attr} と {var} も、殻がこの接頭辞に書き換える -- drop は自分の uuid を一度も綴らない。

| 名前 | 中身 |
|---|---|
| `prefix` | data-nora-&lt;uuid&gt;- |
| `token` | {attr} |
| `var_note` | 目印は二つの顔で置かれる: 選ぶための属性({attr}name)と、**字を出すための変数**({var}name。CSS の文字列として、殻が引用符を付ける)。attr() は、その擬似要素が乗っている要素の属性しか読めないので、タブに付けた目印を子孫(.tab-label::before)から出すには変数のほうが要る。 |
| `var_prefix` | --nora-&lt;uuid&gt;- |
| `var_token` | {var} |
| `tab_holder` | data-nora-tab |

## tags

`vbox`, `hbox`, `box`, `stack`, `deck`, `spacer`, `separator`, `splitter`, `groupbox`, `caption`, `scrollbox`, `arrowscrollbox`, `resizer`, `dropmarker`, `label`, `description`, `image`, `toolbarbutton`, `toolbarseparator`, `toolbaritem`, `tabbox`, `tabs`, `tab`, `tabpanels`, `tabpanel`, `listbox`, `listitem`, `richlistbox`, `richlistitem`, `tree`, `treecols`, `treecol`, `treechildren`, `menupopup`, `panel`, `tooltip`, `menu`, `menuitem`, `menuseparator`, `menulist`, `button`, `checkbox`, `radio`, `radiogroup`, `input`, `textarea`, `select`, `option`, `div`, `span`, `p`, `a`, `img`, `ul`, `ol`, `li`, `dl`, `dt`, `dd`, `h1`, `h2`, `h3`, `h4`, `h5`, `h6`, `hr`, `br`, `pre`, `code`, `kbd`, `small`, `strong`, `em`, `b`, `i`, `u`, `s`, `sub`, `sup`, `table`, `thead`, `tbody`, `tfoot`, `tr`, `th`, `td`, `form`, `fieldset`, `legend`, `details`, `summary`, `figure`, `figcaption`, `header`, `footer`, `main`, `nav`, `section`, `article`, `aside`, `progress`, `meter`, `canvas`, `svg`, `path`, `circle`, `rect`, `line`, `g`, `text`

## web_frame_tag

`browser`

## settings_page

`chrome://noraneko-settings/`

## toolbar_areas

`at: "toolbar"` で置ける場所。CustomizableUI の area の名前そのもの。ここに無い名前は nav-bar に落とす。

| 名前 | 中身 |
|---|---|
| `nav-bar` | アドレスバーの並び |
| `TabsToolbar` | タブの並び |
| `PersonalToolbar` | ブックマークバー |
| `widget-overflow-fixed-list` | はみ出したものの引き出し |

## commands

| 名前 | 中身 |
|---|---|
| `back` | 戻る |
| `forward` | 進む |
| `reload` | 読み込み直す |
| `force-reload` | キャッシュを使わずに読み込み直す |
| `stop` | 読み込みをやめる |
| `open-home-page` | ホームを開く |
| `open-new-tab` | 新しいタブ |
| `duplicate-tab` | このタブを複製する |
| `close-tab` | このタブを閉じる |
| `close-other-tabs` | ほかのタブを全部閉じる |
| `close-tabs-to-start` | 左のタブを全部閉じる |
| `close-tabs-to-end` | 右のタブを全部閉じる |
| `reload-all-tabs` | 全部のタブを読み込み直す |
| `restore-last-tab` | 閉じたタブを戻す |
| `show-next-tab` | 次のタブへ |
| `show-previous-tab` | 前のタブへ |
| `show-previously-selected-tab` | さっきまで見ていたタブへ |
| `show-all-tabs-panel` | タブの一覧を出す |
| `scroll-to-selected-tab` | 選んでいるタブが先頭に来るまで、タブ帯をスクロールする |
| `show-playing-tab` | 音の鳴っているタブへ(押すたびに次へ回る) |
| `mute-current-tab` | このタブの音を消す / 戻す |
| `restore-last-window` | 閉じた窓を戻す |
| `restore-last-session` | 前回のセッションを戻す |
| `zoom-in` | 大きくする |
| `zoom-out` | 小さくする |
| `reset-zoom` | 大きさを戻す |
| `enter-into-customize-mode` | ツールバーを組み替える |
| `enter-into-offline-mode` | オフラインにする / 戻す |
| `bookmark-this-page` | このページをブックマークする |
| `open-bookmark-add-tool` | 開いているタブを全部ブックマークする |
| `open-bookmarks-manager` | ブックマークの整理 |
| `toggle-bookmark-toolbar` | ブックマークバーを出す / 隠す |
| `show-bookmark-sidebar` | ブックマークをサイドバーに出す |
| `search-history` | 履歴を探す |
| `manage-history` | 履歴の整理 |
| `show-history-sidebar` | 履歴をサイドバーに出す |
| `forget-history` | 履歴を消す(窓を出す) |
| `quick-forget-history` | 履歴をすぐ消す |
| `save-page` | ページを保存する |
| `print-page` | 印刷する |
| `show-source-of-page` | ソースを見る |
| `show-page-info` | ページの情報 |
| `send-with-mail` | リンクをメールで送る |
| `open-screen-capture` | スクリーンショットを撮る |
| `search-in-this-page` | このページの中を探す |
| `show-next-search-result` | 次を探す |
| `show-previous-search-result` | 前を探す |
| `search-the-web` | ウェブを検索する |
| `show-synced-tabs-sidebar` | 同期したタブをサイドバーに出す |
| `reverse-sidebar` | サイドバーを左右で入れ替える |
| `hide-sidebar` | サイドバーを閉じる |
| `open-general-preferences` | 設定を開く |
| `open-privacy-preferences` | 設定のプライバシーを開く |
| `open-containers-preferences` | 設定のコンテナーを開く |
| `open-search-preferences` | 設定の検索を開く |
| `open-sync-preferences` | 設定の同期を開く |
| `open-addons-manager` | アドオンマネージャを開く |
| `open-downloads` | ダウンロードの履歴を開く |
| `open-task-manager` | プロセスの一覧を開く |
| `open-migration-wizard` | ほかのブラウザから移行する |

## browser_pages

`<browser>` に `page => "bookmarks"` と書いたとき、殻が読み込む先。ここに無い名前は読み込まない。http でない先は remote にしない(chrome の文書は、その窓では開けない)。

| 名前 | 中身 |
|---|---|
| `bookmarks` | `ja`: ブックマーク<br>`url`: chrome://browser/content/places/bookmarksSidebar.xhtml |
| `history` | `ja`: 履歴<br>`url`: chrome://browser/content/places/historySidebar.xhtml |
| `downloads` | `ja`: ダウンロード<br>`url`: about:downloads |
| `library` | `ja`: ライブラリ<br>`url`: chrome://browser/content/places/places.xhtml |
| `synced-tabs` | `ja`: 同期したタブ<br>`url`: chrome://browser/content/syncedtabs/sidebar.xhtml |

## key_tag

`key`

## key_combo

押しかたは一つの字で書く("Accel+Alt+Z")。keycode / key / modifiers に綴り直すのは殻。Accel は、どこでも同じ指(Windows と Linux では Ctrl、macOS では Cmd)。

| 名前 | 中身 |
|---|---|
| `modifiers` | `accel`: accel<br>`ctrl`: control<br>`control`: control<br>`alt`: alt<br>`option`: alt<br>`shift`: shift<br>`meta`: meta<br>`cmd`: meta |
| `named` | `f1`: VK_F1<br>`f2`: VK_F2<br>`f3`: VK_F3<br>`f4`: VK_F4<br>`f5`: VK_F5<br>`f6`: VK_F6<br>`f7`: VK_F7<br>`f8`: VK_F8<br>`f9`: VK_F9<br>`f10`: VK_F10<br>`f11`: VK_F11<br>`f12`: VK_F12<br>`enter`: VK_RETURN<br>`return`: VK_RETURN<br>`escape`: VK_ESCAPE<br>`esc`: VK_ESCAPE<br>`space`: VK_SPACE<br>`tab`: VK_TAB<br>`delete`: VK_DELETE<br>`backspace`: VK_BACK<br>`insert`: VK_INSERT<br>`home`: VK_HOME<br>`end`: VK_END<br>`pageup`: VK_PAGE_UP<br>`pagedown`: VK_PAGE_DOWN<br>`up`: VK_UP<br>`down`: VK_DOWN<br>`left`: VK_LEFT<br>`right`: VK_RIGHT |

## props

view が書ける属性。ここに無いものは落として console に一行。`style` はデータ(style.ts が印字する)、`on:*` は行事、どちらもこの表の外。

| 名前 | 中身 |
|---|---|
| `any` | `id`, `class`, `hidden`, `disabled`, `collapsed`, `key`, `label`, `value`, `tooltiptext`, `title`, `image`, `src`, `href`, `alt`, `flex`, `align`, `pack`, `orient`, `dir`, `crop`, `type`, `placeholder`, `width`, `height`, `minwidth`, `minheight`, `maxwidth`, `maxheight`, `checked`, `selected`, `context`, `accesskey`, `acceltext`, `colspan`, `rowspan` |
| `prefixes` | `aria-` |
| `url_valued` | `src`, `href`, `image` |
| `url_schemes` | `https:`, `http:`, `resource:`, `moz-extension:`, `page-icon:` |
| `url_prefixes` | `chrome://global/skin/`, `chrome://browser/skin/` |
