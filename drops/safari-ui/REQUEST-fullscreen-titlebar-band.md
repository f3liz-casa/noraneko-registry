# 依頼: macOS の全画面で、上から降りてくる「信号の帯」を出さない方法

noraneko(Firefox 派生、artifact build)の `safari-ui` drop で、全画面を Safari のように振る舞わせたい。
やりたいことは一つ: **全画面のとき、上の黒いバーに寄せても、OS の帯(信号の段)が上から降りてこない**ようにしたい。
信号は、こちらで描いて、Safari のように「左から、ツールバーの段の中に」出す。

## 困っていること(症状)

- macOS のネイティブ全画面で、画面の上端へマウスを寄せると、メニューバーと一緒に、**別窓の「信号の帯」(約 32pt、不透明)が上から降りてくる**。
- その帯が、窓の上 32pt を覆う。Firefox 本体は、この間、上のツールバーを同じ量だけ押し下げて避けている(Nightly と同じ動き)。
- Safari は、ツールバーを OS の帯の中に入れているので、押し下げも降りてくる動きも無く、信号が同じ段に出るだけ。

## 分かっていること(読んだ・測った)

出典はいずれも mozilla-firefox/firefox の main(取得時点)。

- 帯は、全画面のあいだだけ AppKit が作る別窓 `NSToolbarFullScreenWindow`(68pt、`opaque=0`)。
  中に `NSTitlebarContainerView`(32pt)があり、背景の `NSTitlebarBackgroundView`(`NSScrollPocket`)、信号の三つの widget、
  Firefox の高さ 0 の目印 `MOZTitlebarAccessoryView` が入っている。
- Firefox は、この目印(`NSTitlebarAccessoryViewController`)の私的プロパティ `revealAmount` を KVO で聞いて、
  `MacFullscreenMenubarOverlapChanged` → 窓の `MacFullscreenMenubarRevealUpdate`(chrome 限定の CustomEvent、detail は px)
  → JS の `FullScreen.shiftMacToolbarDown` でツールバーを押し下げている。
  (`widget/cocoa/nsCocoaWindow.mm` の `updateTitlebarShownAmount:` 付近、`dom/base/nsGlobalWindowOuter.cpp` の
  `MacFullscreenMenubarOverlapChanged`、`browser/base/content/browser-fullScreenAndPointerLock.js`)
- ウィンドウの全画面(F11・緑のボタン・`window.fullScreen`)は、常に native 遷移(`FullscreenReason::ForFullscreenMode` →
  `MakeFullScreenWithNativeTransition`)。`full-screen-api.macos-native-full-screen` は DOM の全画面にしか効かない。
- `DoMakeFullScreen` は、窓の `collectionBehavior` に `FullScreenPrimary` が無いと **EmulatedFullscreen**(OS の帯なし)に落ちる。
  このとき `HideOSChromeOnScreen` で Dock とメニューバーが**完全に隠れる**(自動で隠れるのではない)。
- `NSTitlebarAccessoryViewController.fullScreenMinHeight`(`layoutAttribute = bottom` のとき、メニューバーが隠れていても
  アクセサリの高さの分を常に見せる)は、Safari の挙動の公開 API 上の近道に見えるが、試していない。

## 試したこと(実機で)

| 試み | 結果 |
| --- | --- |
| 別窓の `titlebarAppearsTransparent = YES` | 効かない(茶色のまま) |
| `NSTitlebarBackgroundView` と `NSTitlebarDecorationView` を `setHidden:` | 背景は消え、信号は残る。**信号は帯と一緒に上から降りてくる**(これが問題) |
| `NSTitlebarContainerView` ごと `setHidden:` | 帯も信号も見えなくなる。`revealAmount` のイベントは**来続ける**。別窓は画面の上 68pt を覆ったままなので `ignoresMouseEvents = YES` が要る。全画面を出るときは、入れ物が窓へ戻るので、**隠したままだと窓の信号まで消える**(窓に戻ったら戻す) |

現在の暫定策: 上の最後の方法で帯を見えなくし、信号と矢印は web 側で `revealAmount`(0〜32)に合わせて動かしている。
動くが、AppKit の私的な名前(`NSToolbarFullScreenWindow` / `NSTitlebarContainerView`)に頼っていて壊れやすい。

## 制約

- Firefox 本体は artifact build(ビルド済み)。**ネイティブの再ビルドは、できれば避けたい**(JS・CSS・chrome JS から `ctypes` は可)。
- 変更は、noraneko の殻(`std-actor`、chrome JS)と drop(Tsubaki + CSS)に入れる。
- メニューバーは、全画面の上端で、Safari のように降りてほしい(emulated で完全に隠すのは避けたい)。

## 聞きたいこと

1. **降りてくる動き自体を止める方法**はあるか。たとえば、この別窓(またはそのアニメーション)を、`ctypes` から正式な API で
   無効にする、`NSTitlebarAccessoryViewController` の `fullScreenMinHeight` / `layoutAttribute` で帯を最初から出したままにする、など。
2. 私的な名前に頼らずに、**帯を隠す・信号を窓の中に置く**公開 API はあるか。
3. 上の「入れ物ごと隠す」を、より壊れにくくする方法(別窓の特定、版の違い、macOS 26 以降の `NSScrollPocket` の扱い)。
4. emulated(`collectionBehavior` から `FullScreenPrimary` を外す)で、メニューバーを自動で隠す(`AutoHideMenuBar`)形に
   `setPresentationOptions:` で上書きするのは、現実的か。ノッチのある Mac での安全領域(`NSScreen.safeAreaInsets`)の扱いも。

## 欲しい成果物

- 「できる / できない」と、その根拠(ソースか実験)。できるなら、最小の手順(`ctypes` の呼び出し、または必要なネイティブの変更)。
- 推奨と、そのリスク(macOS の版・Firefox の版に対する壊れやすさ)。
