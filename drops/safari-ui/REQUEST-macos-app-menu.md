# 依頼: macOS の「アプリメニュー」(一番左の Noraneko メニュー)に、項目を足す方法

noraneko(Firefox 派生、artifact build)の `safari-ui` drop で、Safari のメニューバーに近づけたい。
やりたいことは一つ: **一番上のメニューバーの、アプリメニュー(Safari なら「Safari」、こちらは「Noraneko」)に、
Firefox 本体が出していない項目を足す**。足し方を、Firefox のソースに沿って教えてほしい。

## 困っていること

アプリメニューが、Safari よりだいぶ少ない。

| Safari のアプリメニュー | Noraneko のアプリメニュー |
| --- | --- |
| Safari について | About Noraneko |
| Safari 拡張機能… | (無い) |
| 設定… | Settings… |
| プライバシーレポート… | (無い) |
| この Web サイトの設定… / 接続のセキュリティの詳細… | (無い) |
| 履歴を消去… | (無い) |
| プロファイルを作成… | (無い) |
| サービス / Safari を隠す / 他を隠す / すべてを表示 / Safari を終了 | Services / Hide / Hide Others / Show All / Quit |

足りない機能は、Firefox の別のメニューには有る(調べた):
Tools > Extensions and Themes(`menu_openAddons`)、Tools > Page Info(`menu_pageInfo`)、
History > Clear Recent History…(`sanitizeItem`)、Profiles > New Profile(`menu_newProfile`)。
プライバシーレポート(`about:protections`)は、メニューバーに項目が無い。

## 分かっていること(実機で、`ctypes` から読んだ)

macOS 上で、noraneko の chrome JS から、libobjc(`objc_msgSend`)で NSMenu を読んだ。

- `NSApp.mainMenu` は `GeckoNSMenu`。先頭(index 0)の項目の title は `MozillaProject`、その submenu が
  アプリメニューで、**クラスは素の `NSMenu`**(File や Edit のような `GeckoNSMenu` ではない)。
  `delegate` は **`ApplicationMenuDelegate`**。
- アプリメニューの項目(13 個)は、全部 `GeckoNSMenuItem` で、押したときの `action` は `menuItemHit:`、
  `target` は **`NativeMenuItemTarget`**(Services だけは `submenuAction:` / `GeckoNSMenu`)。並びは:

  ```
  About Noraneko / Share Noraneko / --- / Settings… / Set Noraneko as Default Browser / --- /
  Services ▸ / --- / Hide Noraneko / Hide Others / Show All / --- / Customize Touch Bar… / Quit Noraneko
  ```

  (手元の画像のメニューには、Share と Set as Default と Touch Bar が無かった。版か条件で出入りしている?)
- File などの普通のメニューの項目も、同じく `GeckoNSMenuItem` / `menuItemHit:` / `NativeMenuItemTarget`。
- 使える道具: chrome JS から `ctypes`(`macBand.ts` に、同じ型の呼び出しが有る)。Firefox 本体は artifact build
  (ビルド済み)で、**ネイティブの再ビルドはできれば避けたい**。

## 試したこと

読んだだけ。項目を足す・動かすことは、まだ試していない(壊れやすそうなので、先に聞きたい)。

## 考えている道(どれが現実的か教えてほしい)

- **A. XUL 側で足す**: `#main-menubar` の、アプリメニューに対応する場所に、`menuitem` を足せば、本体が NSMenu に
  写してくれるか。(File などの別メニューには足せるが、アプリメニューは別扱いに見える。)
- **B. 隠した XUL の `menuitem` の NSMenuItem を、`ctypes` でアプリメニューへ移す**: 本体が作った
  `GeckoNSMenuItem`(押すと `NativeMenuItemTarget` 経由で XUL の command が走る)を借りて、
  `removeItem:` / `insertItem:atIndex:` でアプリメニューへ。本体が後から、同期し直して壊さないか。
- **C. `ctypes` で、自分の NSMenuItem を作る**: target と action を、自前で用意して JS へつなぐのは、重そう。

## 聞きたいこと

1. **Firefox は、アプリメニューを、どこで・どう組んでいるか。** ソースの場所(`widget/cocoa/nsMenuBarX.mm`
   の `AquifyMenuBar` / `ApplicationMenuDelegate` あたり?)と、XUL の何の id が、アプリメニューのどの項目に
   なるのか(`aboutName`、`menu_preferences`、`menu_mac_services`、`menu_mac_hide_app` …)。
   "Share Noraneko" / "Set as Default Browser" / "Customize Touch Bar…" は、どの id・どの経路で入るのか。
2. **XUL(chrome JS)から、アプリメニューに項目を足す、公式な口は有るか**(特別な id や属性、
   `nsIMacDockSupport` のような別の入口など)。無ければ、何が足りないのか。
3. **`ApplicationMenuDelegate` は、いつアプリメニューを作り直すか。** 起動時だけか、`menuNeedsUpdate:` や
   `menuWillOpen:` のたびにか。**後から足した項目は、作り直しで消えるか**。
4. **B のやり方は安全か。** 隠した `menuitem`(たとえば、別の `menupopup` の中)の NSMenuItem を、
   アプリメニューへ移したとき、
   - 押したときの経路(`NativeMenuItemTarget` が、NSMenuItem から `nsMenuItemX` を引く仕組み。tag か
     representedObject か対応表か)は、移しても生きているか。
   - DOM の変化(`hidden`、`label`、`disabled`)を、本体が NSMenuItem に反映するとき、移した先に効くか。
   - 窓を閉じる・開くときの、メニューの付け替え(`nsMenuBarX` の入れ替え)で、壊れたり落ちたりしないか。
5. **C の道**: 自前の NSMenuItem から JS を呼ぶ、いちばん軽い方法(Objective-C のクラスを `ctypes` で
   作らずに済む、本体の既存の `NativeMenuItemTarget` / `GeckoNSMenuItem` を使い回す方法)は有るか。
6. **足したい項目を、Firefox のどの JS の入口につなぐか。** 私の見立てを、確かめてほしい:
   拡張機能 → `BrowserAddonUI.openAddonsMgr()`、プライバシーレポート → `about:protections`(`gProtectionsHandler`?)、
   この Web サイトの設定 / 接続のセキュリティ → `BrowserPageInfo` / `gIdentityHandler`、
   履歴を消去 → `Sanitizer.showUI(window)`、プロファイルを作成 → `Profiles > New Profile` と同じもの。
7. **壊れやすさ**: Firefox の版、macOS の版(26 以降の Tahoe を含む)で、上のクラス名・セレクタ名が変わる
   見込みは。見つからないときに、静かに何もしない作りにしたい。メインスレッドの制約は(chrome JS は
   メインスレッドなので、大丈夫のはず)。

## 欲しい成果物

- 「できる / できない」と、その根拠(ソースの場所か、実験)。
- できるなら、最小の手順(XUL の書き方、または `ctypes` の呼び出しの順)と、そのリスク。
- できないなら、近い代替(別メニューに足す、Dock メニュー、など)。

## 試した結果(2026-10-10): C は、このビルドでは成立しない

C(`ctypes` で自前の NSMenuItem を作り、target を実行時に作った ObjC クラスにして、メソッドを `ctypes` の
callback にする)を、実装して試した。**項目は入るが、押す・メニューを開く、で落ちる。**

- 項目の追加・削除・入れ直しは、動く(`insertItem:atIndex:`、`removeItem:`)。
- **メニューを開くたびに、アプリメニューは作り直される**(`ApplicationMenuDelegate` の `menuWillOpen:`)。
  17 → 14 項目になり、足した項目が消える。窓の focus での入れ直しでは、間に合わない。
- 作り直しの前後に、入れ直す処理を差し込もうと、`menuWillOpen:` に差し替え(swizzle)をかけた。
- **落ちる原因: `ctypes` の callback が、macOS 本体から(JS が積まれていない状態で)呼ばれると、
  null を参照して落ちる。** JS から `ctypes` を呼び、その中で callback が呼ばれる「入れ子」の形は、
  動く(だから、スクリプトからの試験は通ってしまった)。
  - 切り分け: 項目もメニューも無関係に、callback の宛先クラスを作り、
    `performSelector:withObject:afterDelay:` で、run loop から呼ばせただけで、同じ場所で落ちる
    (XUL の `0x2816160` / `0x261efc4` / `0x6fb5294` / `0x7073354` / `0x5c2e8`、`KERN_INVALID_ADDRESS at 0x0`)。
  - 本物のメニューを開く・項目を押す操作でも、同じ 5 つのアドレスで落ちる。
- 別の落ち方も二つ踏んだ(直した): callback を、読まれない変数で持つと、バンドラーに削られて回収される。
  `+[NSMenuItem separatorItem]` は自動解放なので、retain しないと、入れ直しで解放済みを渡して落ちる。

**だから、聞きたいこと(追加)**
1. この Firefox の `js-ctypes` で、callback が JS の外から呼ばれて、null を参照して落ちるのは、
   既知のことか。(`CClosure::ClosureStub` あたり。JS context が無い状態で呼ばれる?)
   落ちないようにする道(別の入口、設定、`ctypes` の使い方)は有るか。
2. callback を使わずに、押された項目を JS に伝える道は有るか。たとえば:
   - 本体が持っている `NativeMenuItemTarget` / `menuItemHit:` を使い回す(XUL の `menuitem` を作り、
     本体が作った `GeckoNSMenuItem` を、複製して足す。移すのではなく)。
   - 押されたら、URL scheme や `NSUserNotification` など、JS callback を要らない入口を通す。
3. `ApplicationMenuDelegate` の `menuWillOpen:` が、毎回アプリメニューを作り直す理由と、
   作り直す対象に、後から足した項目を残す道(たとえば、XUL 側の何かの id)は有るか。

## 結果(2026-10-10): 動いた

**道は、ネイティブの dylib(Swift)で `ApplicationMenuDelegate` の `menuWillOpen:` を差し替える形。**
JS の callback は使わない。押された項目は、本体の Share の枠(隠しウィンドウの `menu_referralsPage`)へ
`sendAction` で送り、その `command` リスナー(JS)が `noraneko_take_clicked()` で読む。

- XUL の `menu_referralsPage` を書き換える案は、ブラウザ窓の側では効かない(元は **隠しウィンドウ**の DOM)。
  それも、枠は一つだけ。並びを自由にするには dylib が要る。
- 本体の項目(About、Settings、Services …)も、`tag` で見分けて並べ替えられる。外した項目は retain しておく
  (本体が retain せずに持っていて、開くたびに触る)。
- Services は、`NSApp.servicesMenu` との一致ではなく、「サブメニューを持つ項目」で見分ける
  (作り直しでずれて、二つ出た)。
- `NSMenuItem.image` は描かれない。`attributedTitle` に SF Symbol を埋め込むと、描かれる。
- 試作と実装: noraneko の `native/macos-app-menu/`。drop 側は std-actor の `macMenu.ts` と safari-ui。
