// SPDX-License-Identifier: MPL-2.0

// Tsubaki の `div((display = :flex, gap = 4px, on_click = Tool("x")), kids)` が運んでくる、名前だけの束。
//
// 束は `props.__u` に入ってくる。CSS と属性とイベントを、書く側が分けなくていいように、名前で振り分ける:
//
//   on_click           → イベント(`on:click`)
//   abi の props の名前 → 属性(`title`、`src`、`viewBox` …)。ただし width / height / flex は CSS
//   それ以外           → CSS(`display`、`gap` …。style になる)
//
// 明示した `style` や、`on:click` の鍵(Dict で書いた props)は、そのまま残る。
// 綴りの間違いは、ここでは見つけない(CSS の名前の表は、まだ無い)。

import abi from "../abi.json" with { type: "json" };
import { isStyleData, type StyleData } from "./style.ts";

const PROPS: ReadonlySet<string> = new Set(abi.props.any);
const PROP_PREFIXES: readonly string[] = abi.props.prefixes;

export const UNIFIED = "__u";

/** 属性としても CSS としても書ける名前は、CSS のほうに(`width = 16px` が、どの要素でも同じに効く) */
const CSS_FIRST: ReadonlySet<string> = new Set(["width", "height", "flex"]);

export function unify(props: Record<string, unknown>): Record<string, unknown> {
  const bundle = props[UNIFIED];
  if (!isStyleData(bundle)) return props;
  const out: Record<string, unknown> = {};
  for (const [key, value] of Object.entries(props)) {
    if (key !== UNIFIED) out[key] = value;
  }
  const style: StyleData = isStyleData(out.style) ? { ...out.style } : {};
  for (const [key, value] of Object.entries(bundle)) {
    if (key === "__type") continue;
    if (key.startsWith("on_")) out[`on:${key.slice(3)}`] = value;
    else if (!CSS_FIRST.has(key) && (PROPS.has(key) || PROP_PREFIXES.some((p) => key.startsWith(p)))) out[key] = value;
    else style[key] = value;
  }
  if (Object.keys(style).length > 0) out.style = style;
  return out;
}
