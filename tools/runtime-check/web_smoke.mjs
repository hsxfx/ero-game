// Boots an exported web build in headless Chrome with `-- --smoke-test` and waits for "SMOKE OK"
// in the console (the same scripted playthrough the desktop smoke test runs).
//
// Usage: node web_smoke.mjs <build/web dir> [chrome executable]
// Needs playwright-core (npm i playwright-core); uses the system Chrome, no browser download.
import { createServer } from "node:http";
import { existsSync } from "node:fs";
import { readFile } from "node:fs/promises";
import { extname, join, normalize } from "node:path";
import { chromium } from "playwright-core";

const dir = process.argv[2];
const chrome = process.argv[3] || process.env.CHROME_PATH || "/usr/bin/google-chrome";
const TIMEOUT_MS = 240_000;
// Builds from runtime/tools/export_web.sh keep chapter art in respacks/: the boot chapter's must
// download and mount before the smoke playthrough starts.
const split = existsSync(join(dir, "respacks"));
let mounted = false;
const MIME = { ".html": "text/html", ".js": "text/javascript", ".wasm": "application/wasm", ".pck": "application/octet-stream", ".png": "image/png" };

const server = createServer(async (req, res) => {
  const path = normalize(decodeURIComponent(new URL(req.url, "http://x").pathname)).replace(/^([/\\])+/, "");
  if (path.startsWith("..")) return res.writeHead(403).end();
  try {
    let body = await readFile(join(dir, path || "index.html"));
    if ((path || "index.html") === "index.html") {
      body = Buffer.from(body.toString().replace('"args":[]', '"args":["--","--smoke-test"]'));
    }
    res.writeHead(200, { "Content-Type": MIME[extname(path || ".html")] || "application/octet-stream" }).end(body);
  } catch {
    res.writeHead(404).end();
  }
});
await new Promise((r) => server.listen(0, "127.0.0.1", r));
const url = `http://127.0.0.1:${server.address().port}/index.html`;

const browser = await chromium.launch({ executablePath: chrome, args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"] });
const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
const errors = [];
const result = new Promise((resolve) => {
  page.on("console", (m) => {
    const t = m.text();
    console.log(`[console] ${t}`);
    if (t.includes("SCRIPT ERROR")) errors.push(t);
    if (/^respack \S+ mounted .* art ok/.test(t)) mounted = true;
    if (/^respack \S+ mounted .* art missing/.test(t)) errors.push(t);
    if (t.includes("SMOKE OK")) resolve(split && !mounted ? "no chapter resource pack mounted" : "ok");
    if (t.includes("SMOKE FAIL")) resolve("fail");
  });
  page.on("pageerror", (e) => { errors.push(String(e)); console.log(`[pageerror] ${e}`); });
  setTimeout(() => resolve("timeout"), TIMEOUT_MS);
});
await page.goto(url);
const outcome = await result;
await browser.close();
server.close();
if (outcome !== "ok" || errors.length) {
  console.error(`web smoke: ${outcome}, ${errors.length} error(s)`);
  process.exit(1);
}
console.log("WEB SMOKE OK");
process.exit(0);
