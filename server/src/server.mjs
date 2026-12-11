import { createServer } from "node:http";
import { createReadStream } from "node:fs";
import { readFile, stat } from "node:fs/promises";
import { promisify } from "node:util";
import zlib from "node:zlib";
import { extname, join, normalize, resolve, sep } from "node:path";
import { timingSafeEqual, createHash } from "node:crypto";
import { checksum, parseGodotJson } from "./canon.mjs";
import { SaveStore, SLOT_RE } from "./store.mjs";

export const ENVELOPE_FORMAT = 1;

const MIME = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".mjs": "text/javascript; charset=utf-8",
  ".wasm": "application/wasm",
  ".pck": "application/octet-stream",
  ".png": "image/png",
  ".svg": "image/svg+xml",
  ".ico": "image/x-icon",
  ".json": "application/json; charset=utf-8",
  ".webmanifest": "application/manifest+json",
  ".css": "text/css; charset=utf-8",
};

const COMPRESSIBLE = new Set([".html", ".js", ".mjs", ".wasm", ".pck", ".json", ".svg", ".css", ".webmanifest"]);
const brotli = promisify(zlib.brotliCompress);
const gzip = promisify(zlib.gzip);

function pickEncoding(accept = "") {
  const offered = new Map();
  for (const part of String(accept).split(",")) {
    const [name, ...params] = part.trim().toLowerCase().split(";");
    const q = params.map((p) => p.trim()).find((p) => p.startsWith("q="));
    offered.set(name, q ? Number(q.slice(2)) : 1);
  }
  for (const enc of ["br", "gzip"]) {
    if ((offered.get(enc) ?? offered.get("*") ?? 0) > 0) return enc;
  }
  return "";
}

class HttpError extends Error {
  constructor(status, code, extra = {}) {
    super(code);
    this.status = status;
    this.body = { error: code, ...extra };
  }
}

function digest(s) {
  return createHash("sha256").update(s, "utf8").digest();
}

export function tokenMatches(expected, header) {
  const m = /^Bearer\s+(.+)$/i.exec(header ?? "");
  if (!m) return false;
  return timingSafeEqual(digest(expected), digest(m[1].trim()));
}

function send(res, status, body, headers = {}) {
  if (body === undefined) {
    res.writeHead(status, headers);
    res.end();
    return;
  }
  const raw = JSON.stringify(body);
  res.writeHead(status, { "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store", ...headers });
  res.end(raw);
}

async function readJson(req, maxBytes) {
  const chunks = [];
  let size = 0;
  for await (const c of req) {
    size += c.length;
    if (size > maxBytes) throw new HttpError(413, "body_too_large", { max_bytes: maxBytes });
    chunks.push(c);
  }
  const raw = Buffer.concat(chunks).toString("utf8");
  try {
    return { raw, body: parseGodotJson(raw) };
  } catch {
    throw new HttpError(400, "invalid_json");
  }
}

const isObj = (v) => v !== null && typeof v === "object" && !Array.isArray(v);

export function validateEnvelope(slot, body) {
  if (!isObj(body)) throw new HttpError(400, "invalid_envelope");
  if (body.envelope_format !== ENVELOPE_FORMAT) throw new HttpError(422, "unsupported_envelope_format", { expected: ENVELOPE_FORMAT });
  const { header, data } = body;
  if (!isObj(header) || !isObj(data) || typeof body.checksum !== "string") throw new HttpError(400, "invalid_envelope");
  if (header.slot !== slot) throw new HttpError(422, "slot_mismatch");
  if (!Number.isInteger(header.revision) || header.revision < 1) throw new HttpError(422, "invalid_revision");
  const base = body.base_revision ?? 0;
  if (!Number.isInteger(base) || base < 0) throw new HttpError(422, "invalid_base_revision");
  if (checksum(data) !== body.checksum) throw new HttpError(422, "checksum_mismatch");
  return { header, base };
}

export async function buildServer(opts) {
  const token = opts.token ?? "";
  if (token.length < 16) throw new Error("SYNC_TOKEN must be at least 16 characters");
  const store = new SaveStore(opts.dataDir);
  await store.init();
  const webRoot = opts.webRoot ? resolve(opts.webRoot) : "";
  const maxBytes = opts.maxBodyBytes ?? 16 * 1024 * 1024;
  const cors = opts.corsOrigin ?? "";
  const log = opts.log ?? (() => {});

  async function api(req, res, path) {
    if (!tokenMatches(token, req.headers.authorization)) {
      throw new HttpError(401, "unauthorized");
    }
    const device = String(req.headers["x-device-id"] ?? "").slice(0, 128);
    if (path === "/v1/saves" && req.method === "GET") {
      return send(res, 200, { saves: await store.list() });
    }
    const m = /^\/v1\/saves\/([^/]+)$/.exec(path);
    if (!m) throw new HttpError(404, "not_found");
    const slot = decodeURIComponent(m[1]);
    if (!SLOT_RE.test(slot)) throw new HttpError(400, "invalid_slot");
    switch (req.method) {
      case "GET": {
        const rec = await store.get(slot);
        if (!rec) throw new HttpError(404, "no_save");
        res.writeHead(200, { "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store" });
        return res.end(rec.envelope);
      }
      case "PUT": {
        const { raw, body } = await readJson(req, maxBytes);
        const env = validateEnvelope(slot, body);
        return store.withLock(slot, async () => {
          const rec = await store.get(slot);
          const current = rec ? rec.header.revision : 0;
          if (rec && env.base !== current) return send(res, 409, { error: "conflict", header: rec.header });
          if (env.header.revision < current) throw new HttpError(422, "revision_regressed", { header: rec.header });
          await store.put(slot, { header: env.header, meta: { device_id: device, received_at: Math.floor(Date.now() / 1000) }, envelope: raw });
          log(`stored ${slot} r${env.header.revision} from ${device || "?"}`);
          return send(res, 200, { header: env.header });
        });
      }
      case "DELETE":
        await store.delete(slot);
        return send(res, 204);
      default:
        throw new HttpError(405, "method_not_allowed");
    }
  }

  async function serveStatic(req, res, path) {
    if (req.method !== "GET" && req.method !== "HEAD") throw new HttpError(405, "method_not_allowed");
    if (!webRoot) throw new HttpError(404, "web_build_not_configured");
    const rel = normalize(decodeURIComponent(path === "/" ? "/index.html" : path)).replace(/^([/\\])+/, "");
    const file = join(webRoot, rel);
    if (file !== webRoot && !file.startsWith(webRoot + sep)) throw new HttpError(404, "not_found");
    let st;
    try {
      st = await stat(file);
    } catch {
      throw new HttpError(404, "not_found");
    }
    if (!st.isFile()) throw new HttpError(404, "not_found");
    const ext = extname(file).toLowerCase();
    // Chapter resource packs (runtime/tools/export_web.sh) carry a content hash in their name and
    // hold already-compressed WebP/Ogg data: cache forever, send as is.
    const respack = /^respacks[/\\][^/\\]+\.[0-9a-f]{10}\.pck$/.test(rel);
    const etag = `"${st.size.toString(36)}-${Math.floor(st.mtimeMs).toString(36)}"`;
    const headers = {
      "Content-Type": MIME[ext] ?? "application/octet-stream",
      "Cache-Control": ext === ".html" ? "no-cache" : respack ? "public, max-age=31536000, immutable" : "public, max-age=300",
      ETag: etag,
      Vary: "Accept-Encoding",
    };
    if (req.headers["if-none-match"] === etag) {
      res.writeHead(304, headers);
      return res.end();
    }
    const enc = COMPRESSIBLE.has(ext) && !respack && st.size >= 1024 ? pickEncoding(req.headers["accept-encoding"]) : "";
    if (enc) {
      const body = await compressed(file, st, enc);
      res.writeHead(200, { ...headers, "Content-Encoding": enc, "Content-Length": body.length });
      return res.end(req.method === "HEAD" ? undefined : body);
    }
    res.writeHead(200, { ...headers, "Content-Length": st.size });
    if (req.method === "HEAD") return res.end();
    createReadStream(file).pipe(res);
  }

  // The Godot wasm is ~34 MB raw and ~6 MB as brotli; phones on mobile data feel that most.
  // Compressed bodies are built once per file version and kept in memory.
  const compressCache = new Map();
  async function compressed(file, st, enc) {
    const key = `${file}\0${enc}`;
    const hit = compressCache.get(key);
    if (hit && hit.size === st.size && hit.mtimeMs === st.mtimeMs) return hit.body;
    const raw = await readFile(file);
    const body =
      enc === "br"
        ? await brotli(raw, { params: { [zlib.constants.BROTLI_PARAM_QUALITY]: 5, [zlib.constants.BROTLI_PARAM_SIZE_HINT]: raw.length } })
        : await gzip(raw, { level: 6 });
    compressCache.set(key, { size: st.size, mtimeMs: st.mtimeMs, body });
    return body;
  }

  const server = createServer(async (req, res) => {
    const path = new URL(req.url, "http://x").pathname;
    try {
      if (cors) {
        res.setHeader("Access-Control-Allow-Origin", cors);
        res.setHeader("Vary", "Origin");
        if (req.method === "OPTIONS") {
          return send(res, 204, undefined, {
            "Access-Control-Allow-Methods": "GET, PUT, DELETE, OPTIONS",
            "Access-Control-Allow-Headers": "Authorization, Content-Type, Accept, X-Device-Id",
            "Access-Control-Max-Age": "600",
          });
        }
      }
      if (path === "/healthz") return send(res, 200, { ok: true });
      if (path === "/v1" || path.startsWith("/v1/")) return await api(req, res, path);
      return await serveStatic(req, res, path);
    } catch (e) {
      if (e instanceof HttpError) {
        const extra = e.status === 401 ? { "WWW-Authenticate": 'Bearer realm="ero-game"' } : {};
        return send(res, e.status, e.body, extra);
      }
      if (e instanceof URIError) return send(res, 400, { error: "bad_path" });
      log(`error ${req.method} ${path}: ${e.stack ?? e}`);
      if (!res.headersSent) send(res, 500, { error: "internal" });
      else res.destroy();
    }
  });
  return { server, store };
}
