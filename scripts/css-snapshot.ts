// SPDX-License-Identifier: MPL-2.0
//
// golden(tests/*.out)に入っている view の style(辞書)を、殻の `rule()` で CSS の文字列にして、
// (入れ子の :hover も)、要素ごとの属性・イベントの名前と一緒に、一意にして並べる。Style.tsubaki の書き方(文字列 → 型)を変えても、殻が出す CSS が変わらないことを、
// golden の差分(辞書の形が変わるので、読めない量になる)ではなく、この一覧で確かめる。
//
//   deno run -A scripts/css-snapshot.ts drops/safari-ui/tests/list.out            # 標準出力へ
//   deno run -A scripts/css-snapshot.ts drops/safari-ui/tests/list.out --record   # tests/css.snapshot に書く
//   deno run -A scripts/css-snapshot.ts drops/safari-ui/tests/list.out --check    # 記録と比べる(違えば 1)

import { isStyleData, rule } from "../drops/std-actor/src/lib/style.ts";
import { unify } from "../drops/std-actor/src/lib/unify.ts";

const [file, mode] = Deno.args;
if (!file) {
  console.error("使い方: css-snapshot.ts <golden の .out> [--record | --check]");
  Deno.exit(2);
}

// 殻の警告(知らない CSS の名前、印字できない値 …)は、そのまま失敗にする
const warnings: string[] = [];
console.warn = (...args: unknown[]) => void warnings.push(args.map(String).join(" "));

const found = new Set<string>();
const walk = (v: unknown): void => {
  if (Array.isArray(v)) return v.forEach(walk);
  if (!isStyleData(v)) return;
  if (v.__type === "VNode" && isStyleData(v.props)) {
    // 殻と同じ振り分け(束 __u → CSS・属性・イベント)を通してから、数える
    const props = unify(v.props);
    const attrs: string[] = [], events: string[] = [];
    for (const k of Object.keys(props)) {
      if (k === "style" || props[k] === null || props[k] === undefined) continue;
      (k.startsWith("on:") ? events : attrs).push(k);
    }
    found.add(`node ${v.tag} attrs=${attrs.sort()} events=${events.sort()}`);
    if (isStyleData(props.style)) found.add(rule("X", props.style));
    walk(v.kids);
    return;
  }
  for (const [k, x] of Object.entries(v)) {
    if (k === "style" && isStyleData(x)) found.add(rule("X", x));
    else if (k === "style" && typeof x === "string") found.add(`(raw) ${x}`);
    else walk(x);
  }
};

const text = Deno.readTextFileSync(file);
for (const part of text.split(/^--- .*$/m)) {
  const body = part.trim();
  if (!body) continue;
  try {
    walk(JSON.parse(body));
  } catch { /* JSON でない節(文字だけの結果)は読まない */ }
}

// 数の 0 は、`0` でも `0px` でも同じ意味。殻が px を足すので、書き方を変えただけの差は、ここで消す
const zero = (css: string): string => css.replace(/(^|[\s(,:])0px\b/g, "$10");
if (warnings.length > 0) {
  for (const w of new Set(warnings)) console.error(w);
  console.error(`css-snapshot: 殻の警告が ${new Set(warnings).size} 種ある`);
  Deno.exit(1);
}

const out = [...found].map(zero).sort().join("\n") + "\n";
const snapshot = file.replace(/[^/]*$/, "css.snapshot");
if (mode === "--record") {
  Deno.writeTextFileSync(snapshot, out);
  console.log(`css-snapshot: ${found.size} 種 → ${snapshot}`);
} else if (mode === "--check") {
  const before = Deno.readTextFileSync(snapshot);
  if (before === out) {
    console.log(`css-snapshot: 同じ(${found.size} 種)`);
  } else {
    const a = new Set(before.split("\n")), b = new Set(out.split("\n"));
    for (const l of a) if (!b.has(l)) console.log(`- ${l}`);
    for (const l of b) if (!a.has(l)) console.log(`+ ${l}`);
    console.log("css-snapshot: 違う");
    Deno.exit(1);
  }
} else {
  console.log(out);
}
