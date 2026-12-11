// CLI output in the UI language: zh-CN unless `--lang en` / `--lang=en` or STUDIO_LANG=en.
import { L, localize, setUiLang } from "../i18n/messages";

const argv = process.argv;
const at = argv.findIndex((a) => a === "--lang" || a.startsWith("--lang="));
const flag = at < 0 ? undefined : argv[at]!.includes("=") ? argv[at]!.split("=")[1] : argv[at + 1];
if (at >= 0) argv.splice(at, argv[at]!.includes("=") ? 1 : 2);
setUiLang(flag ?? process.env.STUDIO_LANG);

export const say = {
  log: (msg: string) => console.log(localize(msg)),
  warn: (msg: string) => console.warn(localize(msg)),
  error: (msg: string) => console.error(localize(msg)),
};

export function fail(e: unknown, code = 1): never {
  const msg = e instanceof Error ? e.message : String(e);
  console.error(`${L("错误：", "error: ")}${localize(msg)}`);
  if (e instanceof Error && process.env.STUDIO_DEBUG) console.error(e.stack);
  process.exit(code);
}

export { L };
