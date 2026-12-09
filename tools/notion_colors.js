// 从 Notion 规则书里提取「关键词 → 字体颜色」，用于在游戏里还原原文配色
// 用法: node tools/notion_colors.js
const ROOT = "4226867b-7db2-80f1-ada8-f77f3358f09c";
const fs = require("fs");
const path = require("path");

const UA =
  "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36";
const HOSTS = ["https://app.notion.com/api/v3/", "https://www.notion.so/api/v3/"];

async function postOnce(base, p, body) {
  const res = await fetch(base + p, {
    method: "POST",
    headers: { "content-type": "application/json", "user-agent": UA },
    body: JSON.stringify(body),
  });
  if (!res.ok) throw new Error(p + " -> " + res.status);
  return await res.json();
}

async function post(p, body) {
  let lastErr;
  for (const base of HOSTS) {
    for (let attempt = 0; attempt < 2; attempt++) {
      try {
        return await postOnce(base, p, body);
      } catch (e) {
        lastErr = e;
        await new Promise((r) => setTimeout(r, 400));
      }
    }
  }
  throw lastErr;
}

function norm(rec) {
  let v = rec && rec.value;
  while (v && v.value && typeof v.value === "object" && v.type === undefined) v = v.value;
  if (v && v.value && v.value.id) v = v.value;
  return v;
}

const blocks = new Map();
const seen = new Set();
const queue = [ROOT];

async function loadPage(pageId) {
  const r = await post("loadPageChunk", {
    pageId,
    limit: 300,
    cursor: { stack: [] },
    chunkNumber: 0,
    verticalColumns: false,
  });
  const rm = (r && r.recordMap && r.recordMap.block) || {};
  for (const [id, rec] of Object.entries(rm)) {
    const v = norm(rec);
    if (!v || !v.id) continue;
    if (!blocks.has(id)) blocks.set(id, v);
    if (v.type === "page" && !seen.has(id)) {
      seen.add(id);
      queue.push(id);
    }
  }
}

async function main() {
  let guard = 0;
  while (queue.length && guard++ < 200) {
    const pid = queue.shift();
    if (seen.has(pid) && pid !== ROOT) continue;
    seen.add(pid);
    await loadPage(pid);
  }
  for (let round = 0; round < 6; round++) {
    const missing = [];
    for (const v of blocks.values()) {
      for (const c of v.content || []) if (!blocks.has(c)) missing.push(c);
    }
    if (!missing.length) break;
    const uniq = [...new Set(missing)];
    for (let i = 0; i < uniq.length; i += 80) {
      const part = uniq.slice(i, i + 80);
      const r = await post("syncRecordValues", {
        requests: part.map((id) => ({ id, table: "block", version: -1 })),
      });
      const rm = (r && r.recordMap && r.recordMap.block) || {};
      for (const [id, rec] of Object.entries(rm)) {
        const v = norm(rec);
        if (v && v.id && !blocks.has(id)) blocks.set(id, v);
      }
    }
  }

  // text -> {color: count}
  const stat = new Map();
  for (const v of blocks.values()) {
    const prop = v.properties && (v.properties.title || v.properties.caption);
    if (!Array.isArray(prop)) continue;
    for (const seg of prop) {
      if (!Array.isArray(seg)) continue;
      const txt = String(seg[0] || "").trim();
      if (!txt || txt.length > 10) continue;
      const deco = Array.isArray(seg[1]) ? seg[1] : [];
      // Notion 旧版 recordMap：["h", "<颜色>"] 表示文字颜色
      const col = deco.find((d) => Array.isArray(d) && d[0] === "h");
      if (!col) continue;
      const color = String(col[1]);
      if (color === "default") continue;
      if (!stat.has(txt)) stat.set(txt, {});
      const m = stat.get(txt);
      m[color] = (m[color] || 0) + 1;
    }
  }

  const out = {};
  for (const [txt, m] of stat) {
    let best = null;
    let n = 0;
    for (const [c, k] of Object.entries(m)) {
      if (k > n) {
        n = k;
        best = c;
      }
    }
    if (best) out[txt] = { color: best, count: n };
  }

  const file = path.join(__dirname, "notion_colors.json");
  fs.writeFileSync(file, JSON.stringify(out, null, 1), "utf8");
  const list = Object.entries(out)
    .sort((a, b) => b[1].count - a[1].count)
    .map(([k, v]) => `${k} => ${v.color} (${v.count})`);
  console.log(`saved ${file} (${list.length} keywords)`);
  console.log(list.slice(0, 80).join("\n"));
}

main().catch((e) => {
  console.error("FAILED:", e.message);
  process.exit(1);
});
