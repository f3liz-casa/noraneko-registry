// SPDX-License-Identifier: MPL-2.0

// macOS の全画面で、AppKit が上の黒いバーと一緒に降ろす「信号の帯」を、見えなくする。
//
// 帯の正体は、全画面のあいだだけ AppKit が作る別窓(NSToolbarFullScreenWindow)。
// 中に NSTitlebarContainerView があって、背景(NSTitlebarBackgroundView)と赤黄緑の
// 三つの widget と、Firefox が「降りた量」を聞くための高さ 0 の目印
// (MOZTitlebarAccessoryView)が入っている。**入れ物ごと**隠しても、降りた量の
// イベント(MacFullscreenMenubarRevealUpdate)は来続ける -- 実機で確かめた
// (隠したまま、メニューバーが降りる間、イベントで動く上段が動いた)。
//
// 別窓ごと透明(alphaValue = 0)にするのは、効かなかった。降りる動きの間、AppKit が
// 別窓の不透明度を自分で動かして、上書きされる(実機で、帯が上から降りてきた)。
// 背景だけ隠す(titlebarAppearsTransparent や NSTitlebarBackgroundView)でも、
// 信号が OS の帯と一緒に**上から降りてくる**。Safari は左から現れるので、信号ごと
// 消して、drop が自分で描く(own_fullscreen_reveal)。
//
// 入れ物は、窓の本物の信号が借りてきたもので、全画面を出ると窓へ戻る。隠したままに
// すると、窓の信号が消える(実機で踏んだ)ので、窓に戻ったら、全部の窓の入れ物を戻す。
//
// これは AppKit の中の名前(private)で、版が変われば無くなる。見つからなければ
// 何もせず false を返す -- drop は、帯が残っている前提(本体と同じ押し下げ)で動ける。
// ctypes が無い build でも同じ。

type Ptr = unknown;
interface Objc {
  getClass(name: string): Ptr;
  sel(name: string): Ptr;
  className(obj: Ptr): string;
  send(obj: Ptr, selector: string): Ptr;
  count(obj: Ptr, selector: string): number;
  at(arr: Ptr, i: number): Ptr;
  isHidden(view: Ptr): boolean;
  setHidden(view: Ptr, hidden: boolean): void;
  setIgnoresMouse(win: Ptr, ignore: boolean): void;
}

let objc: Objc | null | undefined;

function load(): Objc | null {
  if (objc !== undefined) return objc;
  objc = null;
  try {
    if (Services.appinfo.OS !== "Darwin") return objc;
    const { ctypes } = ChromeUtils.importESModule("resource://gre/modules/ctypes.sys.mjs");
    const lib = ctypes.open("/usr/lib/libobjc.A.dylib");
    const voidp = ctypes.voidptr_t, u64 = ctypes.uint64_t, i8 = ctypes.int8_t;
    const getClass = lib.declare("objc_getClass", ctypes.default_abi, voidp, ctypes.char.ptr);
    const sel = lib.declare("sel_registerName", ctypes.default_abi, voidp, ctypes.char.ptr);
    const cname = lib.declare("object_getClassName", ctypes.default_abi, ctypes.char.ptr, voidp);
    const msgP = lib.declare("objc_msgSend", ctypes.default_abi, voidp, voidp, voidp);
    const msgU = lib.declare("objc_msgSend", ctypes.default_abi, u64, voidp, voidp);
    const msgPU = lib.declare("objc_msgSend", ctypes.default_abi, voidp, voidp, voidp, u64);
    const msgB = lib.declare("objc_msgSend", ctypes.default_abi, i8, voidp, voidp);
    const msgSetB = lib.declare("objc_msgSend", ctypes.default_abi, ctypes.void_t, voidp, voidp, i8);
    objc = {
      getClass: (n: string) => getClass(n),
      sel: (n: string) => sel(n),
      className: (o: Ptr) => cname(o as never).readString(),
      send: (o: Ptr, s: string) => msgP(o as never, sel(s)),
      count: (o: Ptr, s: string) => Number(msgU(o as never, sel(s))),
      at: (a: Ptr, i: number) => msgPU(a as never, sel("objectAtIndex:"), u64(i)),
      isHidden: (v: Ptr) => Number(msgB(v as never, sel("isHidden"))) !== 0,
      setHidden: (v: Ptr, h: boolean) => msgSetB(v as never, sel("setHidden:"), h ? 1 : 0),
      setIgnoresMouse: (w: Ptr, i: boolean) => msgSetB(w as never, sel("setIgnoresMouseEvents:"), i ? 1 : 0),
    } as Objc;
  } catch (e) {
    console.warn("[std-actor] macBand: ctypes で AppKit に届かない(帯は残る)", e);
    objc = null;
  }
  return objc;
}

/**
 * 帯の入れ物(NSTitlebarContainerView)を、いま在るだけ全部。無ければ空。
 * 入れ物は帯の別窓の物ではなく、窓の物を AppKit が借りている(上の説明)。
 * 隠すのは別窓の中だけ(floatingOnly)、戻すのは全部の窓
 */
function containers(o: Objc, floatingOnly: boolean, ignoreMouse?: boolean): Ptr[] {
  const found: Ptr[] = [];
  const visit = (view: Ptr, depth: number): void => {
    if (depth > 4) return;
    if (o.className(view).includes("NSTitlebarContainerView")) {
      found.push(view);
      return;
    }
    const subs = o.send(view, "subviews");
    const n = o.count(subs, "count");
    for (let i = 0; i < n; i++) visit(o.at(subs, i), depth + 1);
  };
  const app = o.send(o.getClass("NSApplication"), "sharedApplication");
  const wins = o.send(app, "windows");
  const n = o.count(wins, "count");
  for (let i = 0; i < n; i++) {
    const win = o.at(wins, i);
    const floating = o.className(win).includes("NSToolbarFullScreenWindow");
    if (floatingOnly && !floating) continue;
    // 帯の別窓は、入れ物を隠しても、画面の上 68pt を窓として覆ったまま。その下の信号が
    // 押せなくなるので、隠している間は、クリックを素通しにする
    if (floating && ignoreMouse !== undefined) o.setIgnoresMouse(win, ignoreMouse);
    const content = o.send(win, "contentView");
    visit(o.send(content, "superview") ?? content, 0);
  }
  return found;
}

/**
 * 全画面の信号の帯を見えなくする(何度呼んでもよい。AppKit が出し直したら、また隠す)。
 * 帯が見つかって、隠したなら true。見つからない・届かないなら false
 */
export function hideOsBand(): boolean {
  const o = load();
  if (!o) return false;
  try {
    const found = containers(o, true, true);
    for (const view of found) if (!o.isHidden(view)) o.setHidden(view, true);
    return found.length > 0;
  } catch (e) {
    console.warn("[std-actor] macBand: 帯を隠せなかった", e);
    return false;
  }
}

/** 隠した入れ物を戻す。全部の窓を見る(全画面を出ると、入れ物は窓へ戻っているので) */
export function showOsBand(): void {
  const o = load();
  if (!o) return;
  try {
    for (const view of containers(o, false, false)) if (o.isHidden(view)) o.setHidden(view, false);
  } catch (e) {
    console.warn("[std-actor] macBand: 帯を戻せなかった", e);
  }
}
