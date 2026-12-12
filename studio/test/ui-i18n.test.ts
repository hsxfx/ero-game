import { readdirSync, readFileSync, statSync } from "node:fs";
import { join } from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { analyzeOutline } from "../src/analyzer/outline";
import { packToFiles } from "../src/export/pack-files";
import { L, localize, setUiLang, untranslatedWords } from "../src/i18n/messages";
import { validatePack } from "../src/ir/validate";
import { runPipeline } from "../src/pipeline/run";
import { validateRuntimeFiles, validateRuntimePack } from "../src/runtime/validate";
import type { RuntimePack } from "../src/runtime/types";

const SRC = join(__dirname, "../src");
const FIXTURES = join(__dirname, "../evals/fixtures");

function files(dir: string, out: string[] = []): string[] {
  for (const f of readdirSync(dir)) {
    const p = join(dir, f);
    if (statSync(p).isDirectory()) files(p, out);
    else if (p.endsWith(".ts")) out.push(p);
  }
  return out;
}

/** End of the call whose argument list starts at `i` (just past its opening paren). */
function callEnd(src: string, i: number): number {
  let depth = 1;
  let j = i;
  let quote: string | undefined;
  while (j < src.length && depth) {
    const c = src[j]!;
    if (quote) {
      if (c === "\\") j++;
      else if (c === quote) quote = undefined;
    } else if (c === '"' || c === "'" || c === "`") quote = c;
    else if (c === "(") depth++;
    else if (c === ")") depth--;
    j++;
  }
  return j - 1;
}

/**
 * The first argument of the call whose argument list starts at `i`, as text with every `${…}`
 * replaced by "7" (nested templates included), or undefined when it is not a string literal.
 */
function firstLiteral(src: string, i: number): string | undefined {
  while (/\s/.test(src[i]!)) i++;
  const q = src[i];
  if (q !== '"' && q !== "`") return undefined;
  let out = "";
  for (let j = i + 1; j < src.length; j++) {
    const c = src[j]!;
    if (c === "\\") { out += src[j + 1]; j++; continue; }
    if (c === q) return out;
    if (q === "`" && c === "$" && src[j + 1] === "{") {
      let depth = 1;
      let k = j + 2;
      for (; k < src.length && depth; k++) {
        const d = src[k]!;
        if (d === "`") { k = skipTemplate(src, k); continue; }
        if (d === '"' || d === "'") { const e = src.indexOf(d, k + 1); k = e < 0 ? src.length : e; continue; }
        if (d === "{") depth++;
        else if (d === "}") depth--;
      }
      out += "7";
      j = k - 1;
      continue;
    }
    out += c;
  }
  return undefined;
}

/** Index of the closing backtick of the template literal opening at `i`. */
function skipTemplate(src: string, i: number): number {
  for (let j = i + 1; j < src.length; j++) {
    const c = src[j]!;
    if (c === "\\") { j++; continue; }
    if (c === "`") return j;
    if (c === "$" && src[j + 1] === "{") {
      let depth = 1;
      let k = j + 2;
      for (; k < src.length && depth; k++) {
        if (src[k] === "`") k = skipTemplate(src, k);
        else if (src[k] === "{") depth++;
        else if (src[k] === "}") depth--;
      }
      j = k - 1;
    }
  }
  return src.length;
}

/** Top-level string and template literals of an argument list, placeholders as "7". */
function literals(args: string): string[] {
  const out: string[] = [];
  let depth = 0;
  for (let j = 0; j < args.length; j++) {
    const c = args[j]!;
    if (c === "(" || c === "[" || c === "{") depth++;
    else if (c === ")" || c === "]" || c === "}") depth--;
    else if (c === "`" || c === '"' || c === "'") {
      const end = c === "`" ? skipTemplate(args, j) : closingQuote(args, j);
      if (depth === 0 && c !== "'") out.push(firstLiteral(args, j) ?? "");
      j = end;
    }
  }
  return out;
}

function closingQuote(src: string, i: number): number {
  for (let j = i + 1; j < src.length; j++) {
    if (src[j] === "\\") j++;
    else if (src[j] === src[i]) return j;
  }
  return src.length;
}

const SINK = /(errors|warnings|issues|out|notes|warns|msgs|problems|fails|w|sheet\.warnings|this\.notes)\.(push|add)\(|throw new \w*Error\(|\bwarn\(|\bnote\(|\bissue\(/g;

/** Every message template handed to a report, warning list or thrown error outside the CLI/UI front ends. */
function messageTemplates(): { file: string; text: string }[] {
  const found = new Map<string, string>();
  for (const f of files(SRC)) {
    if (/[/\\](cli|ui[/\\]main\.ts|i18n)[/\\]?/.test(f.slice(SRC.length))) continue;
    const src = readFileSync(f, "utf8");
    for (const m of src.matchAll(SINK)) {
      const start = m.index! + m[0].length;
      const args = src.slice(start, callEnd(src, start));
      for (const raw of literals(args)) {
        const text = raw.replace(/\\"/g, '"');
        // Codes, keys and paths ("missing_art", "nodes[7]") are identifiers, not sentences.
        if (!/[A-Za-z]{2,}\s+[A-Za-z]{2,}/.test(text)) continue;
        found.set(text, f.slice(SRC.length + 1));
      }
    }
  }
  return [...found].map(([text, file]) => ({ file, text }));
}

/** Writer screen rule names built as `rule` strings, shown inside "path: rule (match)" violations. */
const RULE_FRAGMENTS = new Set(["not 7", "intimate 7"]);

describe("zh-CN UI and CLI text", () => {
  afterEach(() => setUiLang("zh-CN"));

  it("finds the message templates it checks", () => {
    expect(messageTemplates().length).toBeGreaterThan(150);
  });

  it("every report, warning and error template has a Chinese rendering", () => {
    const left = messageTemplates()
      .filter((t) => !RULE_FRAGMENTS.has(t.text))
      .map((t) => ({ ...t, zh: localize(t.text, "zh-CN") }))
      .filter((t) => untranslatedWords(t.zh).length)
      .map((t) => `${t.file}: ${t.text}  →  ${t.zh}  [${untranslatedWords(t.zh).join(" ")}]`);
    expect(left).toEqual([]);
  });

  it("CLI prefixes, writer violations and screen hits read as Chinese", () => {
    const samples = [
      "error studio difficulty_band encounters.e1: declared medium but adjusted XP 50 is easy for party 2×L1",
      "warning runtime nodes.n1: dead end (no next/choices) — returns to chapter hub",
      "error schema nodes.json/0: must have required property 'id'",
      "error runtime schema: nodes.json/3/kind: must be equal to one of the allowed values (dialogue, check)",
      "warning style: nodes.n1.text generic_outcome: \"你成功了\"",
      "error runtime qa: nsfw_beats.b1.success thin: 正文只有 40 字",
      "writer: write:scene:s1#c2 改写后仍未通过，未采用 — writer reply rejected after 2 rewrite(s): nodes[1].text: intimate thin (很短); nodes[2].text: not zh-CN (20% CJK)",
      "generator threw: writer reply rejected: texts.a: missing; texts.b: chars (120 > 80); texts.c: ai_speak (\"仿佛一股电流\")",
      "error runtime balance: e1 (hard, party pc_lin+mira_2) win 98.0% > 85.0%: a walkover, not hard",
      "compile: balance: 2/1 → 3/2 enemies, declared hard (no mix fits deadly); simulated win 70.0%",
      "AI endpoint 503: not_configured",
    ];
    const left = samples.map((s) => localize(s)).filter((z) => untranslatedWords(z).length);
    expect(left).toEqual([]);
    expect(localize(samples[1]!)).toBe("警告 运行时 nodes.n1：死路（没有下一节点或选项），会回到章节据点");
  });

  it("messages from real fixture builds and a broken pack read as Chinese", async () => {
    const seen: string[] = [];
    for (const name of readdirSync(FIXTURES)) {
      const outline = readFileSync(join(FIXTURES, name, "outline.md"), "utf8");
      const sheet = analyzeOutline(outline);
      seen.push(...sheet.warnings);
      const res = await runPipeline(sheet, { seed: "1", candidates: 1 });
      const exp = packToFiles(res.pack, { beatSheet: sheet, trace: res.trace });
      const ir = validatePack(res.pack);
      seen.push(...ir.errors.map((e) => `error studio ${e.code} ${e.path}: ${e.message}`), ...ir.warnings.map((w) => `warning studio ${w.code} ${w.path}: ${w.message}`));
      seen.push(...exp.report.errors, ...exp.report.warnings, ...exp.notes, ...exp.style);
    }
    seen.push(...analyzeOutline("# 空\n\n只有一段散文。\n").warnings);

    const res = await runPipeline(analyzeOutline(readFileSync(join(FIXTURES, "zh-tags", "outline.md"), "utf8")), { seed: "1", candidates: 1 });
    const broken = structuredClone(packToFiles(res.pack).runtime) as RuntimePack;
    (broken.manifest as { adult_only: boolean }).adult_only = false;
    broken.characters[0]!.age = 16;
    const intimate = broken.nodes.find((n) => n.type === "intimate");
    if (intimate) { intimate.choices = []; intimate.participants = ["npc_9"]; }
    broken.nodes.push({ id: "orphan", type: "dialogue", text: "孤立节点" } as RuntimePack["nodes"][number]);
    const report = validateRuntimePack(broken);
    seen.push(...report.errors, ...report.warnings);
    seen.push(...validateRuntimeFiles({ "manifest.json": { ...broken.manifest, schema_version: "x" }, "nodes.json": [{ kind: "nope" }] }));
    expect(report.errors.length).toBeGreaterThan(3);

    const left = [...new Set(seen)].map((m) => localize(m)).filter((z) => untranslatedWords(z).length);
    expect(left).toEqual([]);
  });

  it("CLI and UI literals: Chinese only through L(zh, en), and every zh half is fully Chinese", () => {
    const fronts = [...files(join(SRC, "cli")), ...files(join(SRC, "ui")).filter((f) => f.endsWith(".ts"))];
    const problems: string[] = [];
    for (const f of fronts) {
      const src = readFileSync(f, "utf8");
      let rest = "";
      let last = 0;
      for (const m of src.matchAll(/\bL\(/g)) {
        const start = m.index! + 2;
        if (m.index! < last) continue;
        const end = callEnd(src, start);
        const zhText = firstLiteral(src, start) ?? "";
        if (untranslatedWords(zhText).length) problems.push(`${f}: L(${zhText}) has English in the zh half: ${untranslatedWords(zhText).join(" ")}`);
        rest += src.slice(last, m.index!);
        last = end + 1;
      }
      rest += src.slice(last);
      // *_ZH option tables, comments, input syntax (regexes) and thrown messages (localized where caught) are exempt.
      const unwrapped = rest.split("\n").filter((l) => /[\u4e00-\u9fff]/.test(l) && !/^const \w+_ZH\b|^\s*\/\/|\/\^.*\$\/\w*\.test\(|throw new \w*Error\(/.test(l));
      problems.push(...unwrapped.map((l) => `${f}: Chinese text outside L(): ${l.trim().slice(0, 100)}`));
      if (f.includes(join("src", "cli")) && !f.endsWith("out.ts")) {
        for (const l of rest.split("\n")) if (/console\.(log|warn|error)\(\s*[`"](?!\s*✗)/.test(l)) problems.push(`${f}: console output bypasses say/L: ${l.trim().slice(0, 100)}`);
      }
    }
    expect(problems).toEqual([]);
    const main = readFileSync(join(SRC, "ui", "main.ts"), "utf8");
    for (const list of ["localize(e)", "localize(w)", "localize(n)", "localize((err as Error).message)"]) expect(main).toContain(list);
  });

  it("English stays available behind the flag", () => {
    const msg = "warning runtime nodes.n1: dead end (no next/choices) — returns to chapter hub";
    expect(localize(msg, "en")).toBe(msg);
    setUiLang("en");
    expect(L("内容包有效", "Pack valid")).toBe("Pack valid");
    expect(localize(msg)).toBe(msg);
    setUiLang(undefined);
    expect(L("内容包有效", "Pack valid")).toBe("内容包有效");
  });
});
