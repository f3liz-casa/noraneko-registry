// SPDX-License-Identifier: MPL-2.0

// ブラウザ自身の命令の表。`DoCommand("back")` の "back" が、ここで一つの
// 関数になる。
//
// 出どころは Floorp の mouse-gesture/utils/actions.ts(94 個)。名前はそこから
// `gecko-` を落としただけで、中身も同じものを呼んでいる -- 一度ここに書いて
// 一度審査されれば、以後どの drop も **宣言に一行足すだけ**で使える。
// drop ごとに JS を書くのとの差が、いちばん大きく出るところ。
//
// Floorp に無いものも、ここに一つずつ足す(`show-previously-selected-tab` と
// `scroll-to-selected-tab`、`show-playing-tab`)。書くのは「本体の API を組んで一つの動作にする」
// までで、新しい口を開けることはしない。
//
// 三つのきまり:
//
//   - **宣言に無い名前は実行しない**(殻が断る。tsubakiActor.ts の perform)
//   - **表に無い名前も実行しない**。drop が綴りを間違えても、ブラウザの
//     知らない口が開くことはない
//   - どれも **いま見ている窓**に効く。窓を選ぶ道は、ここには無い
//
// 入れなかったもの(Floorp の 74 のうち 16): ページを scroll する八つは content の
// actor が要る(段 7)、workspace の二つと toggle-sidebar と workspaces の設定は
// Floorp 自身の機能で gecko ではない、そして窓を開け閉めする四つは別の宣言にする(`close-window` だけ、閉じる側を後から足した -- 開く側はまだ無い)。
//
// 呼び先が無い版の Firefox もありうるので、呼ぶのは try の中(tsubakiActor.ts)。
// 落ちたときは console に一行で、view も他の effect も止めない。

/**
 * 共有の一覧を、id が `-share-anchor` で終わる箱の下に開く(本体の Share と同じ中身。macOS の
 * 共有の相手 + リンクをコピー)。箱が無ければ、窓の上の真ん中に
 */
// deno-lint-ignore no-explicit-any
function sharePage(win: any): void {
  const doc = win.document;
  const browser = win.gBrowser.selectedBrowser;
  const anchor = doc.querySelector("[id$='-share-anchor']");
  const holder = doc.createXULElement("hbox");
  holder.contextBrowserToShare = Cu.getWeakReference(browser);
  holder.browsersToShare = null;
  const popup = doc.createXULElement("menupopup");
  holder.appendChild(popup);
  doc.getElementById("mainPopupSet").appendChild(holder);
  win.SharingUtils.populateSharePopup(popup);
  popup.addEventListener("popuphidden", () => holder.remove(), { once: true });
  if (anchor) popup.openPopup(anchor, "after_start");
  else popup.openPopupAtScreen(win.screenX + win.outerWidth / 2, win.screenY + 60, false);
}

/**
 * Firefox のメニュー(ハンバーガー)を、id が `-menu-anchor` で終わる箱の下に開く(開いていれば閉じる)。
 * 本来の起点のボタンは、隠れたツールバーの中にあって使えないので、起点だけ drop の箱にする。
 * 中身は PanelMultiView 経由で開くときに組み立てられる(panel を直接 open しても、空のまま)
 */
// deno-lint-ignore no-explicit-any
function openAppMenu(win: any): void {
  const panel = win.PanelUI.panel;
  if (panel.state === "open" || panel.state === "showing") {
    win.PanelUI.hide();
    return;
  }
  const anchor = win.document.querySelector("[id$='-menu-anchor']") ?? win.PanelUI.menuButton;
  win.PanelUI.ensureReady().then(() => win.PanelMultiView.openPopup(panel, anchor, { position: "bottomright topright" }));
}

/** A chrome window, as far as this table is concerned. */
// deno-lint-ignore no-explicit-any
type Win = any;

/** ツールバーのボタンを、そこにあれば押す(戻る・進む・再読み込み) */
function doCommand(win: Win, id: string): void {
  const el = win.document.getElementById(id);
  if (el?.doCommand) el.doCommand();
  else console.warn("[command] この窓に無いボタン:", id);
}

/** いま見ているものの次に新しく見られていたタブ */
function lastSeen(win: Win): void {
  let latest = null;
  for (const tab of win.gBrowser.tabs) {
    if (tab._lastAccessed === Infinity || tab === win.gBrowser.selectedTab) continue;
    if (!latest || tab._lastAccessed > latest._lastAccessed) latest = tab;
  }
  if (latest) win.gBrowser.selectedTab = latest;
}

/**
 * いま選ばれているタブが、タブ帯の**先頭**に来るまで視界を動かす。
 * 並びは変えない -- 動くのはスクロールの位置だけ。
 *
 * 先頭の縁は、横なら左、縦なら上、RTL なら右。三つとも箱が知っているので、
 * こちらで縦横を数えない(arrowscrollbox.js の startEndProps / isRTLScrollbox)。
 * 渡すのは相対の差なので、smooth scroll が走っている途中でも辻褄が合う。
 */
function scrollToSelected(win: Win): void {
  const tab = win.gBrowser.selectedTab;
  if (!tab?.visible) return; // 畳んだ group の中、あるいは仕舞われている
  const box = tab.closest("arrowscrollbox"); // 固定タブは別の箱に居る(本体と同じ決めかた)
  if (!box?.overflowing) return; // はみ出していなければ、動かすところが無い
  const edge = box.isRTLScrollbox ? box.startEndProps[1] : box.startEndProps[0];
  box.scrollByPixels(tab.getBoundingClientRect()[edge] - box.scrollClientRect[edge]);
}

/**
 * 音の鳴っているタブへ。**押すたびに次へ回る** -- いま選んでいるタブの次から
 * 探して、末尾まで行ったら先頭に戻る(`show-next-tab` と同じ回りかた)。どこまで
 * 回ったかを覚えないので、タブが増えても減っても迷子にならない。
 *
 * 黙らせたタブは飛ばす。`soundplaying` は muted でも付く(タブの絵が「ミュート中
 * だが鳴っている」を出し分けるため)けれど、探しているのは**聞こえている音**のほう。
 * 仕舞われたタブも飛ばす(visibleTabs)。
 */
function playingTab(win: Win): void {
  const tabs = win.gBrowser.visibleTabs;
  const here = tabs.indexOf(win.gBrowser.selectedTab);
  for (let i = 1; i <= tabs.length; i++) {
    const tab = tabs[(here + i) % tabs.length];
    if (tab.soundPlaying && !tab.muted) {
      win.gBrowser.selectedTab = tab;
      return;
    }
  }
}

/**
 * 出し入れできる窓のバー。命令の名前 → 窓の中の要素の id。
 * 窓の本体の関数(setToolbarVisibility)に任せる -- 覚えておくかどうかも、そこが決める。
 * drop を外したときに戻すのは tsubakiActor.ts(どの窓のどのバーを畳んだかを覚えている)。
 */
export const BAR_COMMANDS: Record<string, string> = {
  "toggle-tab-strip": "TabsToolbar",
  "toggle-nav-bar": "nav-bar",
};

/** バーを、いま出ていれば隠し、隠れていれば出す */
export function toggleBar(win: Win, id: string): void {
  const bar = win.document.getElementById(id);
  if (bar) win.setToolbarVisibility(bar, bar.collapsed, true, false);
}

export const COMMANDS: Record<string, (win: Win) => void> = {
  "back": (win) => doCommand(win, "back-button"),
  "forward": (win) => doCommand(win, "forward-button"),
  "reload": (win) => doCommand(win, "reload-button"),
  "force-reload": (win) => win.BrowserCommands.reloadSkipCache(),
  "stop": (win) => win.gBrowser.selectedBrowser.stop(),
  "open-home-page": (win) => win.switchToTabHavingURI(Services.prefs.getStringPref("browser.startup.homepage"), true),
  "open-new-tab": (win) => win.BrowserCommands.openTab(),
  "duplicate-tab": (win) => win.gBrowser.duplicateTab(win.gBrowser.selectedTab),
  "close-tab": (win) => win.gBrowser.removeCurrentTab({ animate: true }),
  "close-window": (win) => (win.BrowserCommands?.tryToCloseWindow ?? win.BrowserTryToCloseWindow ?? (() => win.close())).call(win.BrowserCommands ?? win),
  "close-other-tabs": (win) => win.gBrowser.removeTabs(win.gBrowser.visibleTabs.filter((t) => t !== win.gBrowser.selectedTab)),
  "close-tabs-to-start": (win) => win.gBrowser.removeTabsToTheStartFrom(win.gBrowser.selectedTab),
  "close-tabs-to-end": (win) => win.gBrowser.removeTabsToTheEndFrom(win.gBrowser.selectedTab),
  "reload-all-tabs": (win) => win.gBrowser.reloadTabs(win.gBrowser.tabs),
  "restore-last-tab": (win) => win.SessionStore.undoCloseTab(win, 0),
  "show-next-tab": (win) => win.gBrowser.tabContainer.advanceSelectedTab(1, true),
  "show-previous-tab": (win) => win.gBrowser.tabContainer.advanceSelectedTab(-1, true),
  "show-previously-selected-tab": (win) => lastSeen(win),
  "show-all-tabs-panel": (win) => win.gTabsPanel.showAllTabsPanel(),
  "scroll-to-selected-tab": (win) => scrollToSelected(win),
  // 横のタブ帯と、アドレスバーの並び。いま出ていれば隠し、隠れていれば出す
  "minimize-window": (win) => win.minimize(),
  "toggle-fullscreen": (win) => {
    win.fullScreen = !win.fullScreen;
  },
  "toggle-tab-strip": (win) => toggleBar(win, BAR_COMMANDS["toggle-tab-strip"]),
  "toggle-nav-bar": (win) => toggleBar(win, BAR_COMMANDS["toggle-nav-bar"]),
  "show-playing-tab": (win) => playingTab(win),
  "mute-current-tab": (win) => win.gBrowser.toggleMuteAudioOnMultiSelectedTabs(win.gBrowser.selectedTab),
  "restore-last-window": (win) => win.SessionWindowUI.undoCloseWindow(0),
  "restore-last-session": (win) => win.SessionStore.restoreLastSession(),
  "zoom-in": (win) => win.FullZoom.enlarge(),
  "zoom-out": (win) => win.FullZoom.reduce(),
  "reset-zoom": (win) => win.FullZoom.reset(),
  "enter-into-customize-mode": (win) => win.gCustomizeMode.enter(),
  "enter-into-offline-mode": (win) => win.BrowserOffline.toggleOfflineStatus(),
  "bookmark-this-page": (win) => win.PlacesCommandHook.bookmarkPage(),
  "open-bookmark-add-tool": (win) => win.PlacesUIUtils.showBookmarkPagesDialog(win.PlacesCommandHook.uniqueCurrentPages),
  "open-bookmarks-manager": (win) => win.SidebarController.toggle("viewBookmarksSidebar"),
  "toggle-bookmark-toolbar": (win) => win.BookmarkingUI.toggleBookmarksToolbar("bookmark-tools"),
  "show-bookmark-sidebar": (win) => win.SidebarController.show("viewBookmarksSidebar"),
  "search-history": (win) => win.PlacesCommandHook.searchHistory(),
  "manage-history": (win) => win.PlacesCommandHook.showPlacesOrganizer("History"),
  "show-history-sidebar": (win) => win.SidebarController.show("viewHistorySidebar"),
  "forget-history": (win) => win.Sanitizer.showUI(win),
  "quick-forget-history": (win) => win.PlacesUtils.history.clear(true),
  "save-page": (win) => win.saveBrowser(win.gBrowser.selectedBrowser),
  "print-page": (win) => win.PrintUtils.startPrintWindow(win.gBrowser.selectedBrowser.browsingContext),
  "show-source-of-page": (win) => win.BrowserViewSource(win.gBrowser.selectedBrowser),
  "show-page-info": (win) => win.BrowserCommands.pageInfo(),
  "show-page-permissions": (win) => win.BrowserCommands.pageInfo(null, "permTab"),
  "show-connection-security": (win) => win.BrowserCommands.pageInfo(null, "securityTab"),
  // 共有の一覧は、本体の File > Share と同じ(SharingUtils)。置き場所は id が -share-anchor で終わる箱の下
  "share-page": (win) => sharePage(win),
  "open-app-menu": (win) => openAppMenu(win),
  "open-firefox-view": (win) => win.FirefoxViewHandler.openTab(),
  "open-privacy-report": (win) => win.openTrustedLinkIn("about:protections", "tab"),
  "new-profile": (win) => win.gProfiles.createNewProfile("app-menu"),
  "send-with-mail": (win) => win.MailIntegration.sendLinkForBrowser(win.gBrowser.selectedBrowser),
  "open-screen-capture": (win) => win.ScreenshotsUtils.start(win.gBrowser.selectedBrowser),
  "search-in-this-page": (win) => win.gLazyFindCommand("onFindCommand"),
  "show-next-search-result": (win) => win.gLazyFindCommand("onFindAgainCommand", false),
  "show-previous-search-result": (win) => win.gLazyFindCommand("onFindAgainCommand", true),
  "search-the-web": (win) => win.BrowserSearch.webSearch(),
  "show-synced-tabs-sidebar": (win) => win.SidebarController.show("viewTabsSidebar"),
  "reverse-sidebar": (win) => win.SidebarController.reversePosition(),
  "hide-sidebar": (win) => win.SidebarController.hide(),
  "open-general-preferences": (win) => win.openPreferences(),
  "open-privacy-preferences": (win) => win.openPreferences("panePrivacy"),
  "open-containers-preferences": (win) => win.openPreferences("paneContainers"),
  "open-search-preferences": (win) => win.openPreferences("paneSearch"),
  "open-sync-preferences": (win) => win.openPreferences("paneSync"),
  "open-addons-manager": (win) => win.BrowserAddonUI.openAddonsMgr(),
  "open-downloads": (win) => win.DownloadsPanel.showDownloadsHistory(),
  "open-task-manager": (win) => win.switchToTabHavingURI("about:processes", true),
  "open-migration-wizard": (win) => win.MigrationUtils.showMigrationWizard(win, { entrypoint: win.MigrationUtils.MIGRATION_ENTRYPOINTS.FILE_MENU }),
};
