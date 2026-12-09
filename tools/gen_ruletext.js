// 把 notion_colors.json 转成 Godot 的 RuleText.gd（关键词染色表）
const fs = require("fs");
const path = require("path");

const HEX = {
  red: "e2606b",
  orange: "f0a95e",
  yellow: "e8c46a",
  green: "6fbf8f",
  teal: "5fc7c0",
  blue: "6fb4ff",
  purple: "b98cff",
  pink: "f28aa8",
  brown: "c89b6a",
  gray: "9aa3ae",
  default: "",
};

const src = JSON.parse(fs.readFileSync(path.join(__dirname, "notion_colors.json"), "utf8"));
const rows = [];
for (const [k, v] of Object.entries(src)) {
  const hex = HEX[v.color] || "";
  if (!hex) continue;
  if (k.length < 2) continue; // 单字（如「X」）太容易误匹配
  rows.push([k, hex]);
}
rows.sort((a, b) => b[0].length - a[0].length || a[0].localeCompare(b[0]));

const lines = ["const KEYS := ["];
for (const [k, hex] of rows) {
  const safe = k.replace(/\\/g, "\\\\").replace(/"/g, '\\"');
  lines.push('\t["' + safe + '", "' + hex + '"],');
}
lines.push("]");

// 描述格式和能力标题是手写逻辑；重建调色表时不要覆盖它们。
const outFile = path.join(__dirname, "..", "godot", "Scripts", "RuleText.gd");
const previous = fs.readFileSync(outFile, "utf8");
const section = /^const KEYS := \[\r?\n[\s\S]*?^\]/m;
if (!section.test(previous)) throw new Error("Cannot find the KEYS table in " + outFile);
fs.writeFileSync(outFile, previous.replace(section, () => lines.join("\n")), "utf8");
console.log("wrote", outFile, rows.length, "keywords");
