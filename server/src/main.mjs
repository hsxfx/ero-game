import { readFileSync } from "node:fs";
import { buildServer } from "./server.mjs";
import { HAS_SOURCE_TEXT } from "./canon.mjs";

if (!HAS_SOURCE_TEXT) {
  console.error(`Node ${process.version} lacks JSON.parse source text access; use Node 22 or newer.`);
  process.exit(1);
}

const env = process.env;
const token = env.SYNC_TOKEN_FILE ? readFileSync(env.SYNC_TOKEN_FILE, "utf8").trim() : (env.SYNC_TOKEN ?? "");
const port = Number(env.PORT ?? 8787);
const host = env.HOST ?? "0.0.0.0";

const { server } = await buildServer({
  token,
  dataDir: env.DATA_DIR ?? "./data",
  webRoot: env.WEB_ROOT ?? "",
  corsOrigin: env.CORS_ORIGIN ?? "",
  maxBodyBytes: env.MAX_BODY_BYTES ? Number(env.MAX_BODY_BYTES) : undefined,
  log: (m) => console.log(`[${new Date().toISOString()}] ${m}`),
}).catch((e) => {
  console.error(e.message);
  process.exit(1);
});

server.listen(port, host, () => {
  console.log(`ero-game sync server on http://${host}:${port} (web: ${env.WEB_ROOT || "off"}, data: ${env.DATA_DIR ?? "./data"})`);
});

for (const sig of ["SIGINT", "SIGTERM"]) process.on(sig, () => server.close(() => process.exit(0)));
