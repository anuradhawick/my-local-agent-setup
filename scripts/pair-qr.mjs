#!/usr/bin/env node
import { execFileSync } from "node:child_process";
import path from "node:path";
import { fileURLToPath } from "node:url";
import QRCode from "qrcode";

const repoDir = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const baseUrl = process.argv[2];
if (!baseUrl) {
  console.error("Usage: pair-qr.mjs <base-url>");
  process.exit(1);
}

const out = execFileSync(
  path.join(repoDir, "bin", "agent-opencode"),
  [repoDir, "pair", "--url", baseUrl],
  { encoding: "utf8" },
);

const match = out.match(/https?:\/\/\S+\/auth\/connect\/\S+/);
if (!match) {
  process.stdout.write(out);
  process.exit(1);
}

const pairUrl = match[0];
const { modules } = QRCode.create(pairUrl, { errorCorrectionLevel: "M" });
const size = modules.size;
const pad = 2;
const total = size + pad * 2;
const isLight = (x, y) => {
  const mx = x - pad;
  const my = y - pad;
  if (mx < 0 || my < 0 || mx >= size || my >= size) return true;
  return !modules.get(mx, my);
};

// Render with white quiet-zone border (works reliably on dark terminals)
const rows = [];
for (let y = 0; y < total; y += 2) {
  let line = "";
  for (let x = 0; x < total; x++) {
    const top = isLight(x, y);
    const bot = y + 1 < total ? isLight(x, y + 1) : true;
    line += top && bot ? "█" : top ? "▀" : bot ? "▄" : " ";
  }
  rows.push(line);
}

console.log("\n  Open or scan with phone camera (single-use, expires in 5 min):\n");
console.log(`  ${pairUrl}\n`);
for (const line of rows) {
  console.log(`  ${line}`);
}
console.log();
