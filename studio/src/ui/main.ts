import sampleOutline from "../../evals/fixtures/zh-tags/outline.md?raw";
import { ZH } from "../i18n/strings";
import { ProxyClient, proxyStatus } from "../llm/proxy";
import type { BeatDraft, CheckRequest, NsfwRequest } from "../analyzer/types";
import type { BeatKind, Difficulty, NsfwFraming, NsfwMechanicType, Path, Skill } from "../ir/types";
import {
  analyze, editText, exportZip, generate, importFiles, intimateRows, moveBeat, newSession, removeBeat, setSheet, textRows, unzipText, updateBeat,
} from "./session";

const KINDS: BeatKind[] = ["intro", "hook", "twist", "recruit", "side", "climax", "resolution"];
const PATHS: (Path | "")[] = ["", "heroic", "evil", "neutral"];
const SKILLS: Skill[] = [
  "acrobatics", "animal_handling", "arcana", "athletics", "deception", "history", "insight", "intimidation", "investigation",
  "medicine", "nature", "perception", "performance", "persuasion", "religion", "sleight_of_hand", "stealth", "survival",
];
const MECHANICS: NsfwMechanicType[] = ["choice", "check", "contest", "resource"];
const DIFFICULTIES: Difficulty[] = ["easy", "medium", "hard", "deadly"];

const KIND_ZH: Record<BeatKind, string> = { intro: "开场", hook: "钩子", twist: "转折", recruit: "招募", side: "支线", climax: "高潮", resolution: "收尾" };
const PATH_ZH: Record<Path | "", string> = { "": "任意路线", heroic: "善之路", evil: "恶之路", neutral: "中立" };
const SKILL_LABELS = Object.fromEntries(SKILLS.map((k) => [k, ZH.skill(k)])) as Record<Skill, string>;
const MECHANIC_ZH: Record<NsfwMechanicType, string> = { choice: "选择", check: "检定", contest: "对抗", resource: "资源" };
const DIFFICULTY_ZH: Record<Difficulty, string> = { easy: "简单", medium: "中等", hard: "困难", deadly: "致命" };
const FRAMING_ZH: Record<NsfwFraming, string> = { warm: "温情", dark: "暗黑（双方自愿）" };
const ROLE_ZH: Record<string, string> = { accept: "接受", refuse: "拒绝", alternate: "另辟蹊径" };
const IMPORT_ZH: Record<string, string> = { studio_pack: "Studio 导出包", studio_sources: "studio/ 源目录", beat_sheet: "节拍表", outline: "大纲", chain_parent: "上一章（供 continues: 继承角色与旗标）" };

const session = newSession("1");
const open = new Set<string>();
let preview: string | undefined;
let textScene: string | undefined;

type Attrs = Record<string, string | boolean | number | EventListener | undefined>;
function h<K extends keyof HTMLElementTagNameMap>(tag: K, attrs: Attrs = {}, ...kids: (Node | string | null | undefined | false)[]): HTMLElementTagNameMap[K] {
  const el = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (v === undefined || v === false) continue;
    if (typeof v === "function") el.addEventListener(k.replace(/^on/, ""), v);
    else if (k === "value") (el as HTMLInputElement).value = String(v);
    else if (k === "checked") (el as HTMLInputElement).checked = !!v;
    else el.setAttribute(k, v === true ? "" : String(v));
  }
  for (const kid of kids) if (kid !== null && kid !== undefined && kid !== false) el.append(kid);
  return el;
}
const $ = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;

function toast(msg: string) {
  const t = h("div", { class: "toast", role: "status" }, msg);
  document.body.append(t);
  setTimeout(() => t.remove(), 3500);
}

function download(name: string, data: BlobPart, type: string) {
  const url = URL.createObjectURL(new Blob([data], { type }));
  const a = h("a", { href: url, download: name });
  document.body.append(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

function select<T extends string>(value: T | undefined, options: readonly T[], onchange: (v: T) => void, labels: Partial<Record<T, string>> = {}) {
  const el = h("select", { onchange: (e: Event) => onchange((e.target as HTMLSelectElement).value as T) });
  for (const o of options) el.append(h("option", { value: o, selected: o === (value ?? "") }, labels[o] ?? (o || "任意")));
  return el;
}

function shell() {
  const app = $("app");
  app.replaceChildren(
    h("div", { class: "topbar" },
      h("div", { class: "brand" }, "ero-game ", h("span", {}, "创作工坊")),
      h("label", { class: "field" }, "随机种子", h("input", { id: "seed", value: session.seed, size: 10, oninput: (e: Event) => { session.seed = (e.target as HTMLInputElement).value; session.stale = true; renderStatus(); } })),
      h("label", { class: "field" }, "候选数", select(String(session.candidates) as "1" | "3" | "5", ["1", "3", "5"], (v) => { session.candidates = Number(v); session.stale = true; renderStatus(); })),
      h("label", { class: "field", title: "按预计游玩时长扩写：不足时自动补检定与支线。0 表示不限。" }, "目标时长",
        h("input", { id: "playtime", type: "number", min: 0, max: 600, step: 5, value: session.playtime, style: "width:4.5em", oninput: (e: Event) => { const v = (e.target as HTMLInputElement).valueAsNumber; session.playtime = Number.isFinite(v) ? Math.max(0, Math.round(v)) : 0; session.stale = true; renderStatus(); } }),
        "分钟"),
      h("label", { class: "field" }, "生成方式", h("select", { id: "llm-mode", onchange: (e: Event) => { session.llm = (e.target as HTMLSelectElement).value === "ai" ? new ProxyClient() : undefined; session.stale = true; renderStatus(); } },
        h("option", { value: "offline", selected: true }, "离线模板（无需密钥）"),
        h("option", { value: "ai", id: "llm-ai", disabled: true }, "AI 模型（检测中…）"))),
      h("div", { class: "spacer" }),
      h("span", { id: "state", class: "pill" }),
      h("button", { id: "btn-generate", class: "primary", onclick: onGenerate }, "生成内容包"),
      h("button", { id: "btn-zip", onclick: onZip }, "导出 zip"),
      h("button", { id: "btn-sheet", onclick: onSaveSheet }, "保存节拍表"),
    ),
    h("main", { class: "layout" },
      h("section", { class: "panel", id: "source-panel" },
        h("h2", {}, "1 · 素材"),
        h("div", { class: "stack" },
          h("div", { class: "row" },
            h("button", { onclick: () => $("file").click() }, "打开文件…"),
            h("button", { onclick: () => $("folder").click() }, "打开文件夹…"),
            h("button", { id: "btn-sample", class: "ghost", onclick: () => { ($("outline") as HTMLTextAreaElement).value = sampleOutline; onAnalyze(); } }, "载入示例"),
            h("input", { id: "file", type: "file", accept: ".md,.txt,.json,.zip", hidden: true, onchange: onFile }),
            h("input", { id: "folder", type: "file", webkitdirectory: true, multiple: true, hidden: true, onchange: onFile }),
          ),
          h("div", { id: "drop", class: "drop" }, "拖入大纲（.md）、节拍表（.json）、导出包（.zip）或 packs/<id>/studio 文件夹"),
          h("textarea", { id: "outline", spellcheck: false, placeholder: "# 章节标题\n\npack_id: my_pack\npc_name: 林远\n\n## [intro] 第一幕\n@loc(酒馆:tavern) @npc(米拉:mira, age=30)…" }),
          h("div", { class: "row" }, h("button", { id: "btn-analyze", class: "primary", onclick: onAnalyze }, "分析大纲"), h("span", { class: "hint" }, "分析会覆盖当前节拍表。")),
          h("div", { id: "analyzer" }),
        ),
      ),
      h("section", { class: "panel", id: "beats-panel" }, h("h2", {}, "2 · 节拍 ", h("span", { class: "count", id: "beat-count" })), h("div", { id: "beats" })),
      h("section", { class: "panel", id: "pack-panel" }, h("h2", {}, "3 · 内容包"), h("div", { id: "pack" })),
    ),
  );
  const drop = $("drop");
  drop.addEventListener("dragover", (e) => { e.preventDefault(); drop.classList.add("over"); });
  drop.addEventListener("dragleave", () => drop.classList.remove("over"));
  drop.addEventListener("drop", async (e) => {
    e.preventDefault();
    drop.classList.remove("over");
    if (e.dataTransfer?.files.length) await loadFiles([...e.dataTransfer.files]);
  });
}

async function onFile(e: Event) {
  const input = e.target as HTMLInputElement;
  if (input.files?.length) await loadFiles([...input.files]);
  input.value = "";
}

async function loadFiles(list: File[]) {
  try {
    let files: Record<string, string> = {};
    if (list.length === 1 && list[0]!.name.endsWith(".zip")) files = unzipText(new Uint8Array(await list[0]!.arrayBuffer()));
    else for (const f of list) if (/\.(json|md|txt)$/i.test(f.name)) files[f.webkitRelativePath || f.name] = await f.text();
    const { kind, warnings } = importFiles(session, files);
    ($("outline") as HTMLTextAreaElement).value = kind === "outline" ? session.source : "";
    open.clear();
    renderAll();
    toast(`已导入${IMPORT_ZH[kind] ?? kind}${warnings.length ? ` · ${warnings.length} 条警告` : ""}`);
  } catch (err) {
    toast(`导入失败：${(err as Error).message}`);
  }
}

function onAnalyze() {
  analyze(session, ($("outline") as HTMLTextAreaElement).value);
  open.clear();
  renderAll();
}

async function onGenerate() {
  if (!session.sheet) return toast("请先分析大纲或导入内容包。");
  const btn = $("btn-generate") as HTMLButtonElement;
  btn.disabled = true;
  btn.textContent = "生成中…";
  try {
    await generate(session);
    preview = undefined;
    renderPack();
  } catch (err) {
    toast(`生成失败：${(err as Error).message}`);
  } finally {
    btn.textContent = "生成内容包";
    renderStatus();
  }
}

function onZip() {
  const { name, bytes } = exportZip(session);
  download(name, bytes.slice().buffer as ArrayBuffer, "application/zip");
}

function onSaveSheet() {
  if (!session.sheet) return;
  download(`${session.sheet.meta.pack_id}.beat_sheet.json`, `${JSON.stringify(session.sheet, null, 2)}\n`, "application/json");
}

function renderAll() {
  renderAnalyzer();
  renderBeats();
  renderPack();
  renderStatus();
}

function renderStatus() {
  const s = $("state");
  const ready = !!session.exported && !session.stale;
  s.className = `pill ${!session.sheet ? "" : ready ? (session.exported!.report.ok ? "ok" : "err") : "warn"}`;
  s.textContent = !session.sheet ? "尚无节拍表" : !session.exported ? "尚未生成" : session.stale ? "已修改 · 请重新生成" : session.exported.report.ok ? "内容包有效" : "内容包有错误";
  ($("btn-generate") as HTMLButtonElement).disabled = !session.sheet;
  ($("btn-zip") as HTMLButtonElement).disabled = !ready;
  ($("btn-sheet") as HTMLButtonElement).disabled = !session.sheet;
}

function edited() {
  session.stale = true;
  renderStatus();
}

function renderAnalyzer() {
  const box = $("analyzer");
  const sheet = session.sheet;
  if (!sheet) return box.replaceChildren();
  box.replaceChildren(...[
    h("div", { class: "sub" },
      h("h4", {}, "章节"),
      h("div", { class: "grid2" },
        h("label", { class: "l" }, "标题", h("input", { value: sheet.meta.title, oninput: (e: Event) => { sheet.meta.title = (e.target as HTMLInputElement).value; edited(); } })),
        h("label", { class: "l" }, "内容包 id", h("input", { value: sheet.meta.pack_id, pattern: "[a-z0-9_]+", oninput: (e: Event) => { sheet.meta.pack_id = (e.target as HTMLInputElement).value; edited(); } })),
      ),
      h("p", { class: "hint" }, `${sheet.locations.length} 个地点 · ${sheet.npcs.length} 个 NPC · ${sheet.companions.length} 名同伴 · ${sheet.meta.factions.length} 个阵营`),
    ),
    sheet.warnings.length
      ? h("div", { class: "sub" }, h("h4", {}, `分析警告（${sheet.warnings.length}）`), h("ul", { class: "msgs" }, ...sheet.warnings.map((w) => h("li", { class: "warn" }, w))))
      : null,
  ].filter((x): x is HTMLDivElement => !!x));
}

function pathPill(p?: Path) {
  return h("span", { class: `pill ${p ?? ""}` }, PATH_ZH[p ?? ""]);
}

function renderBeats() {
  const box = $("beats");
  const sheet = session.sheet;
  $("beat-count").textContent = sheet ? `(${sheet.beats.length})` : "";
  if (!sheet) return box.replaceChildren(h("div", { class: "empty" }, "分析大纲或打开内容包后，即可编辑节拍。"));
  box.replaceChildren(...sheet.beats.map((b, i) => beatCard(b, i, sheet.beats.length)));
}

function beatCard(b: BeatDraft, i: number, n: number): HTMLElement {
  const card = h("article", { class: `beat${open.has(b.id) ? "" : " collapsed"}`, "data-beat": b.id });
  const titleEl = h("span", { class: "title" }, b.title);
  const set = (patch: Partial<BeatDraft>, rerender = false) => {
    updateBeat(session, b.id, patch);
    titleEl.textContent = b.title;
    edited();
    if (rerender) renderBeats();
  };
  const header = h("header", { onclick: (e: Event) => {
    if ((e.target as HTMLElement).closest("button")) return;
    open.has(b.id) ? open.delete(b.id) : open.add(b.id);
    card.classList.toggle("collapsed");
  } },
    h("span", { class: "muted" }, String(i + 1).padStart(2, "0")),
    titleEl,
    h("span", { class: "pill kind" }, KIND_ZH[b.kind] ?? b.kind),
    pathPill(b.path),
    b.nsfw.length ? h("span", { class: "pill adult" }, `${b.nsfw.length} 个成人节拍`) : null,
    b.optional ? h("span", { class: "pill" }, "可选") : null,
    h("button", { class: "small ghost", title: "上移", disabled: i === 0, onclick: () => { moveBeat(session, b.id, -1); edited(); renderBeats(); } }, "↑"),
    h("button", { class: "small ghost", title: "下移", disabled: i === n - 1, onclick: () => { moveBeat(session, b.id, 1); edited(); renderBeats(); } }, "↓"),
    h("button", { class: "small ghost", title: "删除节拍", onclick: () => { if (confirm(`删除节拍「${b.title}」？`)) { removeBeat(session, b.id); edited(); renderBeats(); } } }, "✕"),
  );

  const body = h("div", { class: "body" },
    h("label", { class: "l" }, "标题", h("input", { name: "title", value: b.title, oninput: (e: Event) => set({ title: (e.target as HTMLInputElement).value }) })),
    h("div", { class: "grid3" },
      h("label", { class: "l" }, "类型", select(b.kind, KINDS, (v) => set({ kind: v }, true), KIND_ZH)),
      h("label", { class: "l" }, "路线", select((b.path ?? "") as Path | "", PATHS, (v) => set({ path: v || undefined }, true), PATH_ZH)),
      h("label", { class: "check" }, h("input", { type: "checkbox", checked: b.optional, onchange: (e: Event) => set({ optional: (e.target as HTMLInputElement).checked }, true) }), "可选"),
    ),
    h("label", { class: "l" }, "梗概", h("textarea", { name: "summary", rows: 3, value: b.summary, oninput: (e: Event) => set({ summary: (e.target as HTMLTextAreaElement).value }) })),
    checksEditor(b, set),
    adultEditor(b, set),
    b.fights.length ? fightsEditor(b, set) : null,
    rawEditor(b),
  );
  card.append(header, body);
  return card;
}

type Setter = (patch: Partial<BeatDraft>, rerender?: boolean) => void;

function checksEditor(b: BeatDraft, set: Setter) {
  const rows = b.checks.map((c, i) => {
    const patch = (p: Partial<CheckRequest>) => set({ checks: b.checks.map((x, j) => (j === i ? { ...x, ...p } : x)) });
    return h("div", { class: "grid3" },
      select((c.skill ?? "persuasion") as Skill, SKILLS, (v) => patch({ skill: v }), SKILL_LABELS),
      h("input", { type: "number", min: 5, max: 30, placeholder: c.difficulty ? DIFFICULTY_ZH[c.difficulty as Difficulty] ?? "DC" : "DC", value: c.dc ?? "", oninput: (e: Event) => { const v = (e.target as HTMLInputElement).valueAsNumber; patch({ dc: Number.isFinite(v) ? v : undefined }); } }),
      h("div", { class: "row" },
        h("input", { placeholder: "显示名", value: c.label ?? "", oninput: (e: Event) => patch({ label: (e.target as HTMLInputElement).value || undefined }) }),
        h("button", { class: "small ghost", title: "移除检定", onclick: () => set({ checks: b.checks.filter((_, j) => j !== i) }, true) }, "✕"),
      ),
    );
  });
  return h("div", { class: "sub" },
    h("h4", {}, `检定（${b.checks.length}）`),
    ...rows,
    h("button", { class: "small", onclick: () => { open.add(b.id); set({ checks: [...b.checks, { skill: "persuasion", difficulty: "medium" }] }, true); } }, "+ 检定"),
  );
}

function adultEditor(b: BeatDraft, set: Setter) {
  const cast = [...(session.sheet?.npcs ?? []), ...(session.sheet?.companions ?? [])];
  const cards = b.nsfw.map((n, i) => {
    const patch = (p: Partial<NsfwRequest>, rerender = false) => set({ nsfw: b.nsfw.map((x, j) => (j === i ? { ...x, ...p } : x)) }, rerender);
    return h("div", { class: "adult-card" },
      h("div", { class: "grid2" },
        h("label", { class: "l" }, "对象（id）", h("input", { value: n.with.join(", "), list: "cast-ids", oninput: (e: Event) => patch({ with: (e.target as HTMLInputElement).value.split(/[,\s]+/).filter(Boolean) }) })),
        h("label", { class: "l" }, "标签", h("input", { value: n.tags.join(", "), oninput: (e: Event) => patch({ tags: (e.target as HTMLInputElement).value.split(/[,\s]+/).filter(Boolean) }) })),
      ),
      h("div", { class: "grid3" },
        h("label", { class: "l" }, "基调", select(n.framing, ["warm", "dark"] as NsfwFraming[], (v) => patch({ framing: v }), FRAMING_ZH)),
        h("label", { class: "l" }, "机制", select(n.mechanic ?? "choice", MECHANICS, (v) => patch({ mechanic: v }), MECHANIC_ZH)),
        h("label", { class: "l" }, "强度", h("input", { type: "number", min: 1, max: 5, value: n.intensity ?? 3, oninput: (e: Event) => patch({ intensity: (e.target as HTMLInputElement).valueAsNumber || 3 }) })),
      ),
      h("div", { class: "row" },
        h("span", { class: "hint" }, "仅限双方自愿。玩家始终可以接受、拒绝（有后果）或选择非性向的替代方案。"),
        h("button", { class: "small ghost", onclick: () => set({ nsfw: b.nsfw.filter((_, j) => j !== i) }, true) }, "移除"),
      ),
    );
  });
  return h("div", { class: "sub" },
    h("h4", {}, `成人节拍（${b.nsfw.length}）`),
    h("datalist", { id: "cast-ids" }, ...cast.map((c) => h("option", { value: c.id }, c.name))),
    ...cards,
    h("button", { class: "small", onclick: () => { open.add(b.id); set({ nsfw: [...b.nsfw, { tags: ["romance"], with: b.companion_ids.slice(0, 1).concat(b.npc_ids.slice(0, 1)).slice(0, 1), framing: b.path === "evil" ? "dark" : "warm", mechanic: "check", intensity: 3, ...(b.path ? { path: b.path } : {}) }] }, true); } }, "+ 成人节拍"),
  );
}

function fightsEditor(b: BeatDraft, set: Setter) {
  return h("div", { class: "sub" },
    h("h4", {}, `战斗（${b.fights.length}）`),
    ...b.fights.map((f, i) => h("div", { class: "grid2" },
      select(f.difficulty, DIFFICULTIES, (v) => set({ fights: b.fights.map((x, j) => (j === i ? { ...x, difficulty: v } : x)) }), DIFFICULTY_ZH),
      h("span", { class: "hint" }, f.enemies.map((e) => `${e.count ? `${e.count}× ` : ""}${e.hint}`).join(", ")),
    )),
  );
}

function rawEditor(b: BeatDraft) {
  const ta = h("textarea", { rows: 10, spellcheck: false, value: JSON.stringify(b, null, 2) });
  return h("details", { class: "sub" },
    h("summary", { class: "hint" }, "原始 JSON"),
    ta,
    h("button", { class: "small", onclick: () => {
      try {
        const next = JSON.parse(ta.value) as BeatDraft;
        const sheet = session.sheet!;
        setSheet(session, { ...sheet, beats: sheet.beats.map((x) => (x.id === b.id ? next : x)) });
        open.add(next.id);
        renderAll();
      } catch (err) {
        toast(`JSON 无效：${(err as Error).message}`);
      }
    } }, "应用 JSON"),
  );
}

function renderPack() {
  const box = $("pack");
  const exp = session.exported;
  if (!exp) return box.replaceChildren(h("div", { class: "empty" }, "点击生成，把节拍表编译成运行时内容包，并按 packs/schema 校验。"));
  const studio = session.result?.issues;
  const errors = [...(studio?.errors ?? []).map((e) => `studio ${e.code} ${e.path}: ${e.message}`), ...exp.report.errors];
  const warnings = [...(studio?.warnings ?? []).map((w) => `studio ${w.code} ${w.path}: ${w.message}`), ...exp.report.warnings, ...exp.style];
  const rows = intimateRows(exp.runtime);
  const rt = exp.runtime;
  box.replaceChildren(...[
    h("div", { class: "status" },
      h("span", { class: `pill ${errors.length ? "err" : "ok"}` }, `${errors.length} 个错误`),
      h("span", { class: `pill ${warnings.length ? "warn" : "ok"}` }, `${warnings.length} 条警告`),
      h("span", { class: "pill" }, `${exp.notes.length} 条编译说明`),
      h("span", { class: `pill ${exp.playtime.target && exp.playtime.minutes < exp.playtime.target ? "err" : "ok"}` }, `预计约 ${Math.round(exp.playtime.minutes)} 分钟${exp.playtime.target ? ` / 目标 ${exp.playtime.target} 分钟` : ""}`),
      h("span", { class: "muted" }, `${rt.manifest.id} · ${rt.nodes.length} 个节点 · ${rt.characters.length} 名角色 · ${rt.encounters.length} 场遭遇 · ${exp.playtime.parts.checks} 次检定`),
    ),
    session.result?.scale?.added.length
      ? h("p", { class: "hint" }, `大纲原本约 ${Math.round(session.result.scale.before)} 分钟，为达到目标时长已补充：${session.result.scale.added.join("、")}。`)
      : null,
    h("div", { class: "sub" },
      h("h4", {}, `玩家完整选择权（${rows.filter((r) => r.ok).length}/${rows.length} 个亲密节点）`),
      rows.length
        ? h("table", {},
          h("thead", {}, h("tr", {}, h("th", {}, "节点"), h("th", {}, "选项"))),
          h("tbody", {}, ...rows.map((r) => h("tr", {},
            h("td", {}, h("span", { class: `pill ${r.ok ? "ok" : "err"}` }, r.ok ? "完整" : "缺失"), " ", h("code", {}, r.node), h("div", { class: "hint" }, r.partners.join(", "))),
            h("td", {}, ...r.choices.map((c) => h("div", { class: "choice" }, h("span", { class: "pill" }, c.role ? ROLE_ZH[c.role] ?? c.role : "无角色"), " ", c.text, c.locked ? h("span", { class: "hint" }, "（满足条件后解锁）") : null))),
          ))))
        : h("p", { class: "hint" }, "没有亲密节点。"),
    ),
    proseEditor(),
    errors.length || warnings.length || exp.notes.length
      ? h("div", { class: "sub" }, h("h4", {}, "校验"), h("ul", { class: "msgs" },
        ...errors.map((e) => h("li", { class: "err" }, e)),
        ...warnings.map((w) => h("li", { class: "warn" }, w)),
        ...exp.notes.map((n) => h("li", { class: "note" }, n)),
      ))
      : null,
    h("div", { class: "sub" },
      h("h4", {}, `文件（${Object.keys(exp.files).length}）`),
      h("div", { class: "files" }, ...Object.keys(exp.files).sort().map((p) => h("button", { onclick: () => { preview = p; renderPack(); } }, p))),
      preview ? h("pre", { class: "preview" }, exp.files[preview]!.slice(0, 20000)) : null,
    ),
  ].filter((x): x is HTMLDivElement => !!x));
}

/** Hand edits to generated text: kept in _studio/model.json and carried over by every later generate. */
function proseEditor() {
  const scenes = session.result?.pack.tables.scenes ?? [];
  if (!scenes.length) return null;
  if (!textScene || !scenes.some((s) => s.id === textScene)) textScene = scenes[0]!.id;
  const lang = session.result!.pack.manifest.language;
  const titles = Object.fromEntries(scenes.map((s) => [s.id, typeof s.title === "string" ? s.title : s.title?.[lang] ?? s.id]));
  const rows = textRows(session, textScene);
  return h("div", { class: "sub" },
    h("h4", {}, "正文 ", h("span", { class: "hint" }, "改动会标记为手改，重新生成时保留；导出包随之更新。")),
    select(textScene, scenes.map((s) => s.id), (v) => { textScene = v; renderPack(); }, titles),
    h("div", { class: "prose" }, ...rows.map((r) => h("label", { class: "prose-row" },
      h("span", { class: "hint" }, r.label, r.edited ? h("span", { class: "pill warn" }, "已手改") : null),
      h("textarea", {
        rows: Math.min(4, Math.max(1, Math.ceil([...r.text].length / 40))),
        onchange: (e: Event) => {
          try {
            editText(session, r.table, r.id, r.path, (e.target as HTMLTextAreaElement).value);
            renderPack();
            renderStatus();
          } catch (err) {
            toast(`保存失败：${(err as Error).message}`);
          }
        },
      }, r.text),
    ))),
  );
}

shell();
void proxyStatus().then((st) => {
  const opt = document.getElementById("llm-ai") as HTMLOptionElement | null;
  if (!opt) return;
  opt.disabled = !st?.configured;
  opt.textContent = st?.configured ? `AI 模型（${st.model ?? "已配置"}）` : st ? "AI 模型（服务器未配置 STUDIO_LLM_*）" : "AI 模型（仅发布版可用）";
});
renderAll();
