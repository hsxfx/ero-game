import { test, before, after } from "node:test";
import assert from "node:assert/strict";
import { mkdtemp, mkdir, writeFile, rm } from "node:fs/promises";
import { readFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { request } from "node:http";
import { brotliDecompressSync, gunzipSync } from "node:zlib";
import { buildServer } from "../src/server.mjs";

const TOKEN = "test-token-0123456789abcdef";
const fx = JSON.parse(readFileSync(new URL("./fixtures/godot.json", import.meta.url), "utf8"));
let base, server, dir;

before(async () => {
  dir = await mkdtemp(join(tmpdir(), "ero-sync-"));
  const web = join(dir, "web");
  await mkdir(web);
  await writeFile(join(web, "index.html"), "<html>game</html>");
  await writeFile(join(web, "index.wasm"), Buffer.from([0, 97, 115, 109]));
  await writeFile(join(web, "index.js"), "console.log('godot');\n".repeat(400));
  await mkdir(join(web, "respacks"));
  await writeFile(join(web, "respacks", "ch01_demo.0123456789.pck"), Buffer.alloc(4096, 7));
  await writeFile(join(web, "index.pck"), Buffer.alloc(4096, 7));
  await writeFile(join(dir, "secret.txt"), "nope");
  ({ server } = await buildServer({ token: TOKEN, dataDir: join(dir, "data"), webRoot: web, maxBodyBytes: 256 * 1024 }));
  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  base = `http://127.0.0.1:${server.address().port}`;
});

after(async () => {
  await new Promise((r) => server.close(r));
  await rm(dir, { recursive: true, force: true });
});

function call(method, path, body, token = TOKEN) {
  const headers = { "X-Device-Id": "test-device" };
  if (token) headers.Authorization = `Bearer ${token}`;
  if (body !== undefined) headers["Content-Type"] = "application/json";
  return fetch(base + path, { method, headers, body: body === undefined ? undefined : typeof body === "string" ? body : JSON.stringify(body) });
}

function envelope(revision, base_revision, slot = "slot1") {
  const env = JSON.parse(fx.envelopes[0].text);
  env.header.slot = slot;
  env.header.revision = revision;
  return { ...env, base_revision };
}

test("refuses to start with a short token", async () => {
  await assert.rejects(buildServer({ token: "short", dataDir: join(dir, "x") }), /at least 16/);
});

test("health check needs no token", async () => {
  const r = await fetch(base + "/healthz");
  assert.equal(r.status, 200);
  assert.deepEqual(await r.json(), { ok: true });
});

test("API rejects missing or wrong tokens", async () => {
  for (const t of ["", "wrong-token-0123456789abcdef"]) {
    const r = await call("GET", "/v1/saves", undefined, t);
    assert.equal(r.status, 401);
    assert.match(r.headers.get("www-authenticate"), /Bearer/);
  }
});

test("push, list, pull, conflict, delete", async () => {
  assert.deepEqual(await (await call("GET", "/v1/saves")).json(), { saves: [] });
  assert.equal((await call("GET", "/v1/saves/slot1")).status, 404);

  let r = await call("PUT", "/v1/saves/slot1", envelope(3, 0));
  assert.equal(r.status, 200);
  assert.equal((await r.json()).header.revision, 3);

  const list = (await (await call("GET", "/v1/saves")).json()).saves;
  assert.equal(list.length, 1);
  assert.equal(list[0].slot, "slot1");
  assert.equal(list[0].device_id, "test-device");

  const pulled = await (await call("GET", "/v1/saves/slot1")).json();
  const orig = JSON.parse(fx.envelopes[0].text);
  assert.deepEqual(pulled.data, orig.data);
  assert.equal(pulled.checksum, orig.checksum);
  assert.equal(pulled.base_revision, 0, "the envelope comes back exactly as pushed");

  r = await call("PUT", "/v1/saves/slot1", envelope(4, 2));
  assert.equal(r.status, 409);
  assert.equal((await r.json()).header.revision, 3);

  r = await call("PUT", "/v1/saves/slot1", envelope(4, 3));
  assert.equal(r.status, 200);

  r = await call("PUT", "/v1/saves/slot1", envelope(4, 4));
  assert.equal(r.status, 200, "re-pushing the same revision is idempotent");

  r = await call("PUT", "/v1/saves/slot1", envelope(2, 4));
  assert.equal(r.status, 422);
  assert.equal((await r.json()).error, "revision_regressed");

  assert.equal((await call("DELETE", "/v1/saves/slot1")).status, 204);
  assert.equal((await call("GET", "/v1/saves/slot1")).status, 404);
});

test("concurrent pushes from the same base: exactly one wins", async () => {
  await call("PUT", "/v1/saves/race", envelope(1, 0, "race"));
  const rs = await Promise.all([1, 2, 3, 4].map(() => call("PUT", "/v1/saves/race", envelope(2, 1, "race"))));
  const codes = rs.map((r) => r.status).sort();
  assert.deepEqual(codes, [200, 409, 409, 409]);
});

test("rejects bad envelopes", async () => {
  const tampered = envelope(1, 0, "bad");
  tampered.data.gold = 99999;
  let r = await call("PUT", "/v1/saves/bad", tampered);
  assert.equal(r.status, 422);
  assert.equal((await r.json()).error, "checksum_mismatch");

  r = await call("PUT", "/v1/saves/other", envelope(1, 0, "bad"));
  assert.equal((await r.json()).error, "slot_mismatch");

  r = await call("PUT", "/v1/saves/bad", { ...envelope(1, 0, "bad"), envelope_format: 2 });
  assert.equal((await r.json()).error, "unsupported_envelope_format");

  r = await call("PUT", "/v1/saves/bad", "{not json");
  assert.equal(r.status, 400);

  r = await call("PUT", "/v1/saves/..%2Fescape", envelope(1, 0, "../escape"));
  assert.equal(r.status, 400);

  r = await call("PUT", "/v1/saves/big", "x".repeat(300 * 1024));
  assert.equal(r.status, 413);
});

test("serves the web build with wasm MIME and blocks traversal", async () => {
  let r = await fetch(base + "/");
  assert.equal(r.status, 200);
  assert.equal(await r.text(), "<html>game</html>");
  r = await fetch(base + "/index.wasm");
  assert.equal(r.headers.get("content-type"), "application/wasm");
  for (const p of ["/../secret.txt", "/%2e%2e/secret.txt", "/..%2fsecret.txt"]) {
    r = await fetch(base + p);
    assert.equal(r.status, 404, p);
  }
  r = await fetch(base + "/index.html", { method: "POST" });
  assert.equal(r.status, 405);
});

function raw(path, headers = {}) {
  return new Promise((resolve, reject) => {
    const req = request(base + path, { headers }, (res) => {
      const chunks = [];
      res.on("data", (c) => chunks.push(c));
      res.on("end", () => resolve({ status: res.statusCode, headers: res.headers, body: Buffer.concat(chunks) }));
    });
    req.on("error", reject);
    req.end();
  });
}

test("compresses the web build for clients that accept it, with ETag revalidation", async () => {
  const plain = await raw("/index.js");
  assert.equal(plain.headers["content-encoding"], undefined);
  const js = plain.body.toString();
  const br = await raw("/index.js", { "Accept-Encoding": "gzip, deflate, br" });
  assert.equal(br.headers["content-encoding"], "br");
  assert.equal(br.headers.vary, "Accept-Encoding");
  assert.ok(br.body.length < js.length / 4);
  assert.equal(brotliDecompressSync(br.body).toString(), js);
  const gz = await raw("/index.js", { "Accept-Encoding": "gzip, br;q=0" });
  assert.equal(gz.headers["content-encoding"], "gzip");
  assert.equal(gunzipSync(gz.body).toString(), js);
  const again = await raw("/index.js", { "If-None-Match": plain.headers.etag });
  assert.equal(again.status, 304);
  assert.equal(again.body.length, 0);
  // Tiny files are not worth compressing.
  assert.equal((await raw("/index.wasm", { "Accept-Encoding": "br" })).headers["content-encoding"], undefined);
});

test("chapter resource packs are cached for good and sent uncompressed", async () => {
  const pack = await raw("/respacks/ch01_demo.0123456789.pck", { "Accept-Encoding": "br, gzip" });
  assert.equal(pack.status, 200);
  assert.equal(pack.headers["content-encoding"], undefined);
  assert.equal(pack.headers["cache-control"], "public, max-age=31536000, immutable");
  assert.equal(pack.body.length, 4096);
  const main = await raw("/index.pck", { "Accept-Encoding": "br" });
  assert.equal(main.headers["cache-control"], "public, max-age=300");
  assert.equal(main.headers["content-encoding"], "br");
});
