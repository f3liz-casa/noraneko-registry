# workspaces-next: 本番(実機の noraneko)で確かめること

golden は logic が出す effect を見るだけで、殻(`drops/std-actor`)が Firefox で本当にやることは
まだ一度も動かしていない。次は実機で、上から順に。

## 0. 入れる前に

- [ ] `tsubaki` の未コミット変更(`tsbvm/src/{vm,json}.rs`)を commit して、`drops/std-tsubaki-runtime/wasm.toml` の `commit` を直す
- [ ] `ruby scripts/build-wasm.rb --check` が通る(wasm の sha256)
- [ ] 手元の棚で配って、noraneko から `workspaces-next` を入れる(`scripts/dev.rb` / `scripts/shelf.rb --serve`)
- [ ] 入れる人の画面の権限の行が、`TODO` 無しで日本語で出る(タブを閉じる・固定、窓、ファイル、お知らせ、コンテナで開く、URL)
- [ ] 旧 `workspaces`(1.x)と同時に入れて、タブ帯のボタンや覚書が喧嘩しない(鍵の名前空間は別のはず)

## 1. 殻の新しい口(registry `std-actor` 1.2.0)

- [ ] `Ask("today")`: 起動で今日の日数が返り、`noraneko.workspaces-next.today` に書かれる(UTC の日)
- [ ] `PinTab` / `UnpinTab`: Essential にしたタブが実際に固定される(右クリック → Essential にする)
- [ ] `CloseTab`: 束を消すと、開き直せるタブ(http / about:newtab)だけが閉じる。`about:preferences` などは閉じずに残る
- [ ] `OpenTab`: コンテナ付きの束で、空の束へ切り替えたとき・最後のタブを閉じたときに、新しいタブがその束のコンテナで開く(タブにコンテナの色が付く)
- [ ] `OpenTab` で存在しないコンテナ id を指したとき、開かずに warn が出る
- [ ] `close-window`: 「最後のタブを閉じたら窓を閉じる」を入れて、実際に閉じる(Firefox の版によって呼び先が違う: `tryToCloseWindow` / `BrowserTryToCloseWindow` / `window.close`)
- [ ] `WriteFile` / `ReadFiles`: `<ProfD>/noraneko-drops/<uuid>/data/store-snapshot-{1,2,3}.json` ができる。pref を壊して(about:config で `…store` を消す)再起動 → ファイルから戻って、窓の上にお知らせが出る
- [ ] `WriteFile` の書き込み途中で強制終了しても、前のファイルが残る(`.tmp` が残ってもよい)
- [ ] デバウンス: 束を続けて 5 回改名しても、ファイルへの書き込みは最後の一回になる。窓を閉じる直前の改名も落ちない
- [ ] `Notify`: 窓の上のお知らせが、ロケール(en / ja)に合った字で出て、二重に積み上がらない
- [ ] `Ask("windows")` / `FocusWindow`: 窓を 2 つ開いて別の束を見せ、片方で「もう一方の束」を押すと、そちらの窓へ移る。プライベートウィンドウは一覧に出ない

## 2. 仕様(spec-next.md v2.1)の受け入れ

- [ ] T1 定義は、どの設定でも再起動後に残る
- [ ] T5 「留まる」「窓を閉じる」の両方を、実機のタブの閉じ方(×、Ctrl+W、他のタブを閉じる)で確かめる。**`TabClose` の時点で閉じるタブが一覧に居る**という前提(logic 側)が実際にそうか
- [ ] T7 設定は強制終了のあとも残る(prefs.js への書き出しのタイミング)
- [ ] T8 v4 のストア(旧 Floorp の pref)をそのまま読めて、v2 で書き戻され、変換前の v4 が控えに残る
- [ ] T9 束を消す → アーカイブから戻す。戻したタブがその束のコンテナで、背景で開く。`pending`(開いたタブに束を付ける仕組み)が、ユーザーが同時に開いたタブを横取りしない
- [ ] T10 pref を壊しても、ファイル(なければ pref の控え)から戻る
- [ ] 保持期間: `…today` を進めて(about:config)、30 日で消える。0 日・366 日は設定画面で通らない
- [ ] T4 は**測るだけ**: 開いてしまったタブのコンテナ食い違いが、Log に出る(Browser Console で `[Workspaces] container mismatch`)。アドレスバー・コマンドパレット・ブックマーク・外部リンクのどれで開いたときに食い違うかを表にする → 結果で `openTrustedLinkIn` 側に寄せるか決める(spec §5.3)

## 3. 実機でないと分からない不安

- [ ] 復元の「窓の選び方」: 複数の窓があるとき、`focused`(いちばん最近使った窓)が、設定画面を開いている窓と一致するか。一致しないと、復元のタブが別の窓に開く
- [ ] `…open` pref を読む窓が一つも `focused` でないとき(ブラウザがバックグラウンド)、頼みが pref に残りっぱなしにならないか
- [ ] アーカイブの書き足し(窓が複数のとき、各窓が自分のタブ分を `…archive` に足す): 読んで書く競合で、足したぶんが消えないか
- [ ] `pending`(こちらから開いたタブに束を付ける)が、`OpenTab` が断られた(宣言漏れ・不正な URL)ときに残って、次にユーザーが開いたタブを奪わないか。奪うなら timeout を入れる
- [ ] 前回から戻ってくるタブ(`restore`)が、別の束のタブを奪わない(workspaces 1.x で一度転んだ所)
- [ ] 固定を外した Essential が、ただのタブに戻る(選ばれたときに印が落ちる)

## 4. まだ口が無いもの(`ops/workspaces-next.tsubaki` の `TODO(abi)`)

- タブを窓の間で動かす(`adoptTab`)・分割の維持(T6)
- プロフィールの他の場所のファイルを読む(11.x の `<ProfD>/Workspaces/Workspaces.json`)
- 窓をまたぐ pref 書き込みの競合を避ける口

## 5. 決めること

- [ ] drop を外すと `data/`(ファイルの控え)も消える。このままで良いか(noraneko 本体の `install.sys.mts` の外す処理)。いまは「残したいものは pref に」(docs/GUIDE.md)
- [ ] `exit_on_last_tab_close` と「留まる」の優先順位(spec §11)。いまは「留まる」が優先
