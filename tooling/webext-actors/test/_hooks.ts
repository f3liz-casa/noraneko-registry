// SPDX-License-Identifier: MPL-2.0
// 殻の lib は `std-preact-xul` を名前で引く。試験では本物(preact と pref を連れてくる)の代わりに
// _test_std.ts を指す(deno のころの deno.test.json の imports と同じ差し替え)。
//   node --import ./test/_hooks.ts --test test/*_test.ts
import { registerHooks } from "node:module";

const stub = new URL("./_test_std.ts", import.meta.url).href;
registerHooks({
  resolve(specifier, context, next) {
    if (specifier === "std-preact-xul") return { url: stub, shortCircuit: true };
    return next(specifier, context);
  },
});
