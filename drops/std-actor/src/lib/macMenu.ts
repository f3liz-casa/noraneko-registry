// macOS のアプリメニュー(一番左の「Noraneko」)の中身を、drop が決める。
//
// 本体の native 側に、libnoraneko_menu.dylib が居る(noraneko/native/macos-app-menu/。本体と一緒に配る)。
// それが `ApplicationMenuDelegate` の `menuWillOpen:` を差し替えて、本体が作り直したあとに、
// ここから渡した並び(layout)に組み直す。本体の項目(About、Settings、Services …)も並べ替えられ、
// 並べなかった本体の項目は出ない。押されたときは、dylib が、押された項目を記録して、本体の
// 「経路の枠」(隠しウィンドウの menu_referralsPage)へ送る。枠の command リスナー(ここ)が、
// どの項目かを読んで、drop へ返す。
//
// **ctypes の callback は使わない。** macOS 本体から呼ばれる callback は、この build の js-ctypes で
// null を参照して落ちる(JS が積まれていないと、CClosure::ClosureStub の global が null)。
// ここで ctypes が呼ぶのは、JS から dylib への、ふつうの呼び出しだけ。
//
// dylib が無い・クラスが見つからない・macOS でない、のときは、何もせず false を返す。
// 経路の枠の取り決め: 本体の Share の枠(menu_referralsPage)。pref browser.referrals.enabled が
// true でないと、本体が枠を出さない。枠は一つなので、並びは窓のあいだで共有され、最後に書いた drop が勝つ。

interface Lib {
  install(): number;
  uninstall(): number;
  setLayout(json: string): number;
  apply(): number;
  takeClicked(): number;
}

/** 非 ASCII は \uXXXX に(ctypes の char.ptr へ、安全に渡すため) */
const escapeNonAscii = (s: string): string =>
  s.replace(/[\u0080-\uffff]/g, (c) => "\\u" + c.charCodeAt(0).toString(16).padStart(4, "0"));

let lib: Lib | null | undefined;

function candidates(): string[] {
  const found: string[] = [];
  try {
    const env = Services.env.get("NORANEKO_APP_MENU_DYLIB");
    if (env) found.push(env);
  } catch { /* env が読めなくても、他の場所を探す */ }
  try {
    const gre = Services.dirsvc.get("GreD", Ci.nsIFile).path;
    found.push(`${gre}/libnoraneko_menu.dylib`);
  } catch { /* GreD が無い build */ }
  return found;
}

function load(): Lib | null {
  if (lib !== undefined) return lib;
  lib = null;
  try {
    if (Services.appinfo.OS !== "Darwin") return lib;
    const { ctypes } = ChromeUtils.importESModule("resource://gre/modules/ctypes.sys.mjs");
    for (const path of candidates()) {
      try {
        const so = ctypes.open(path);
        const int = (name: string, ...args: unknown[]) => so.declare(name, ctypes.default_abi, ctypes.int, ...args);
        const install = int("noraneko_install");
        const uninstall = int("noraneko_uninstall");
        const setLayout = int("noraneko_set_layout", ctypes.char.ptr);
        const apply = int("noraneko_apply");
        const takeClicked = int("noraneko_take_clicked");
        lib = {
          install: () => Number(install()),
          uninstall: () => Number(uninstall()),
          setLayout: (j) => Number(setLayout(escapeNonAscii(j))),
          apply: () => Number(apply()),
          takeClicked: () => Number(takeClicked()),
        };
        return lib;
      } catch { /* 次の場所へ */ }
    }
  } catch (e) {
    console.warn("[std-actor] macMenu: ctypes が使えない(アプリメニューは本体のまま)", e);
  }
  return lib;
}

interface Route {
  fn: (e: Event) => void;
}

/**
 * アプリメニューの並びを組み直す。items の要素:
 *   `{native: "about"}`  本体の項目(about / settings / services / hideApp / hideOthers / showAll / quit …)
 *   `{sep: true}`        区切り線
 *   `{id, label, enabled?, key?, modifiers?, symbol?}`  drop の項目(id は文字)
 * 並べなかった本体の項目は出ない(quit だけは、無ければ末尾に足される)。
 * 押されたら onHit(id)。`defer` に渡した後始末で、経路を外して、dylib を外す。使えなければ false
 */
export function setAppMenu(items: unknown[], onHit: (id: string) => void, defer: (f: () => void) => void): boolean {
  const so = load();
  if (!so) return false;
  try {
    const hidden = Services.appShell.hiddenDOMWindow as unknown as Window & { __noraRoute?: Route };
    const doc = hidden.document;
    const slot = doc.getElementById("menu_referralsPage");
    if (!slot) return false;
    // drop の id(文字)を、dylib の id(正の整数)に
    const ids: string[] = [];
    const layout = (items as Array<Record<string, unknown>>).map((item) => {
      if (typeof item.native === "string") return { type: "native", key: item.native, ...(item.symbol ? { symbol: item.symbol } : {}) };
      if (item.sep === true) return { type: "separator" };
      ids.push(String(item.id ?? ""));
      return {
        type: "custom",
        id: ids.length,
        title: String(item.label ?? ""),
        enabled: item.enabled !== false,
        ...(item.key ? { key: item.key } : {}),
        ...(item.modifiers ? { modifiers: item.modifiers } : {}),
        ...(item.symbol ? { symbol: item.symbol } : {}),
      };
    });
    if (so.install() < 0) return false;
    // 古い版が残した聞き耳を外してから、付ける(入れ直しのたびに、増やさない)
    if (hidden.__noraRoute) slot.removeEventListener("command", hidden.__noraRoute.fn, true);
    Services.prefs.setBoolPref("browser.referrals.enabled", true);
    slot.removeAttribute("data-l10n-id");
    slot.removeAttribute("image");
    const fn = (e: Event): void => {
      e.stopPropagation();
      const n = so.takeClicked();
      if (n > 0 && ids[n - 1] !== undefined) onHit(ids[n - 1]);
    };
    slot.addEventListener("command", fn, true);
    hidden.__noraRoute = { fn };
    // 本体に、枠を作り直させる印
    const menu = doc.querySelector("#main-menubar > menu") as (Element & { hidden: boolean }) | null;
    if (menu) {
      menu.hidden = true;
      menu.hidden = false;
    }
    if (so.setLayout(JSON.stringify(layout)) !== 0) return false;
    so.apply(); // 開き直さなくても、すぐ
    defer(() => {
      if (hidden.__noraRoute?.fn !== fn) return; // 後の版が引き継いでいる
      slot.removeEventListener("command", fn, true);
      delete hidden.__noraRoute;
      so.setLayout("[]");
      so.uninstall();
    });
    return true;
  } catch (e) {
    console.warn("[std-actor] macMenu: アプリメニューを組めなかった", e);
    return false;
  }
}
