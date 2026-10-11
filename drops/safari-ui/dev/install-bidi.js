// 開発用: safari-ui を、設定の頁から入れ直す(BiDi で 5180 につなぐ)。drop には入らない。
// 使い方は DEV.md。ブラウザは --remote-debugging-port 5180 付きで起動しておく。
const ws = new WebSocket("ws://127.0.0.1:5180/session");
let id = 0; const pending = new Map();
const send = (method, params = {}) => new Promise((res, rej) => {
  const i = ++id; pending.set(i, { res, rej }); ws.send(JSON.stringify({ id: i, method, params }));
});
ws.onmessage = (e) => { const m = JSON.parse(e.data); if (m.id && pending.has(m.id)) { const p = pending.get(m.id); pending.delete(m.id); m.error ? p.rej(m) : p.res(m.result); } };
await new Promise((r) => (ws.onopen = r));
await send("session.new", { capabilities: {} });
try {
  const { contexts } = await send("browsingContext.getTree", {});
  const ctx = contexts[0].context;
  await send("browsingContext.navigate", { context: ctx, url: "about:nora:settings#drop=ba4f30e4-fd20-4599-b31a-2603d7b5aec3&registry=local", wait: "complete" });
  await send("browsingContext.reload", { context: ctx, wait: "complete" });
  await new Promise((r) => setTimeout(r, 4000));
  const clickAny = async (labels) => (await send("script.evaluate", { target: { context: ctx }, awaitPromise: true, expression: `(() => {
    const labels = ${JSON.stringify(labels)};
    const all = []; const walk = (root) => { for (const el of root.querySelectorAll('*')) { if (el.tagName === 'BUTTON') all.push(el); if (el.shadowRoot) walk(el.shadowRoot); } };
    walk(document);
    for (const l of labels) { const hit = all.find(b => (b.textContent || '').includes(l)); if (hit) { hit.click(); return l; } }
    return 'none: ' + all.map(b => b.textContent.trim()).join(' | ');
  })()` })).result.value;
  console.log("step1:", (await clickAny(["入れ直す", "新しいのを、ねこにいれる", "判なしでも、ねこにいれる", "ねこにいれる"])).slice(0, 120));
  await new Promise((r) => setTimeout(r, 3000));
  console.log("step2:", (await clickAny(["許して、ねこにいれる"])).slice(0, 120));
  await new Promise((r) => setTimeout(r, 8000));
  const after = await send("script.evaluate", { expression: "document.body.innerText.slice(0, 200)", target: { context: ctx }, awaitPromise: true });
  console.log("after:", JSON.stringify(after.result.value).slice(0, 220));
} finally {
  await send("session.end", {}).catch(() => {}); ws.close();
}
