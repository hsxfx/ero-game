import { mkdir, readFile, readdir, rename, rm, writeFile } from "node:fs/promises";
import { join } from "node:path";

export const SLOT_RE = /^[A-Za-z0-9_-]{1,64}$/;

// One JSON file per slot: {"header", "meta": {device_id, received_at}, "envelope": "<request body>"}.
// The envelope is kept as the exact text the client sent so a pull hands back byte-identical
// numbers; re-serializing would change how Godot re-parses them and break the checksum.
export class SaveStore {
  constructor(dir) {
    this.dir = dir;
    this.locks = new Map();
  }

  async init() {
    await mkdir(this.dir, { recursive: true });
  }

  path(slot) {
    return join(this.dir, `${slot}.json`);
  }

  async get(slot) {
    try {
      return JSON.parse(await readFile(this.path(slot), "utf8"));
    } catch (e) {
      if (e.code === "ENOENT") return null;
      throw e;
    }
  }

  async list() {
    const out = [];
    for (const f of await readdir(this.dir)) {
      if (!f.endsWith(".json")) continue;
      const rec = await this.get(f.slice(0, -5));
      if (rec) out.push({ ...rec.header, device_id: rec.meta?.device_id ?? "" });
    }
    out.sort((a, b) => (b.saved_at ?? 0) - (a.saved_at ?? 0));
    return out;
  }

  async put(slot, record) {
    const tmp = `${this.path(slot)}.${process.pid}.${Date.now()}.tmp`;
    await writeFile(tmp, JSON.stringify(record));
    await rename(tmp, this.path(slot));
  }

  async delete(slot) {
    await rm(this.path(slot), { force: true });
  }

  // Serializes read-check-write per slot so concurrent PUTs cannot both pass the revision check.
  async withLock(slot, fn) {
    const prev = this.locks.get(slot) ?? Promise.resolve();
    let release;
    const next = new Promise((r) => (release = r));
    const chained = prev.then(() => next);
    this.locks.set(slot, chained);
    await prev;
    try {
      return await fn();
    } finally {
      release();
      if (this.locks.get(slot) === chained) this.locks.delete(slot);
    }
  }
}
