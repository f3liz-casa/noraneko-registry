// SPDX-License-Identifier: MPL-2.0
// 試験が使う小道具。deno のころの Deno.test / Deno.readDirSync / @std/assert と同じ形を、Node で。
// 試験の中身(何を確かめるか)は、そのころのまま。
import * as fs from "node:fs";
import * as nodeAssert from "node:assert/strict";
export { test } from "node:test";

/** Deno.DirEntry と同じ形(isFile / isDirectory を値で持つ) */
export interface DirEntry {
  name: string;
  isFile: boolean;
  isDirectory: boolean;
}
export const readDirSync = (dir: URL | string): DirEntry[] =>
  fs.readdirSync(dir, { withFileTypes: true }).map((e) => ({ name: e.name, isFile: e.isFile(), isDirectory: e.isDirectory() }));
export const readTextFileSync = (file: URL | string): string => fs.readFileSync(file, "utf8");

export const assert = (cond: unknown, msg?: string): void => nodeAssert.ok(cond, msg);
export const assertFalse = (cond: unknown, msg?: string): void => nodeAssert.ok(!cond, msg);
export const assertEquals = <T>(actual: T, expected: T, msg?: string): void => nodeAssert.deepStrictEqual(actual, expected, msg);
export const assertStringIncludes = (actual: string, expected: string, msg?: string): void =>
  nodeAssert.ok(actual.includes(expected), msg ?? `${JSON.stringify(actual)} に ${JSON.stringify(expected)} が無い`);
export const assertThrows = (fn: () => unknown, ..._rest: unknown[]): void => {
  nodeAssert.throws(fn);
};
