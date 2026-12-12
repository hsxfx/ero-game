import sampleOutline from "../../evals/fixtures/zh-tags/outline.md?raw";
import { L, localize, setUiLang, uiLang } from "../i18n/messages";
import { ZH } from "../i18n/strings";
import { ProxyClient, proxyStatus } from "../llm/proxy";
import type { BeatDraft, CheckRequest, NsfwRequest } from "../analyzer/types";
import type { BeatKind, Difficulty, NsfwFraming, NsfwMechanicType, Path, Skill } from "../ir/types";
import {
  analyze, editText, exportZip, generate, importFiles, intimateRows, moveBeat, newSession, removeBeat, setSheet, textRows, unzipText, updateBeat,
} from "./session";
import { $, download, h, toast } from "./dom";
import { STUDIO_DIR } from "../export/pack-files";
import { mountCampaign } from "./campaign";
import { parseArcsSidecar, renderArcBoard } from "./arcs";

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
const SKILL_ZH = Object.fromEntries(SKILLS.map((k) => [k, ZH.skill(k)])) as Record<Skill, string>;
const MECHANIC_ZH: Record<NsfwMechanicType, string> = { choice: "选择", check: "检定", contest: "对抗", resource: "资源" };
const DIFFICULTY_ZH: Record<Difficulty, string> = { easy: "简单", medium: "中等", hard: "困难", deadly: "致命" };
const FRAMING_ZH: Record<NsfwFraming, string> = { warm: "温情", dark: "暗黑（双方自愿）" };
const ROLE_ZH: Record<string, string> = { accept: "接受", refuse: "拒绝", alternate: "另辟蹊径" };
const IMPORT_ZH: Record<string, string> = { studio_pack: "Studio 导出包", studio_sources: "studio/ 源目录", beat_sheet: "节拍表", outline: "大纲", chain_parent: "上一章（供 continues: 继承角色与旗标）" };

setUiLang(new URLSearchParams(location.search).get("lang") ?? undefined);
document.documentElement.lang = uiLang();
document.title = L("ero-game 创作工坊", "ero-game Studio");
/** Option labels: the *_ZH tables in Chinese, the code identifiers themselves in English. */
const labels = <T extends string>(zh: Record<T, string>): Record<T, string> =>
  (uiLang() === "en" ? Object.fromEntries(Object.keys(zh).map((k) => [k, k.replace(/_/g, " ") || "any path"])) : zh) as Record<T, string>;
const KIND_LABEL = labels(KIND_ZH);
const PATH_LABEL = labels(PATH_ZH);
const SKILL_LABELS = labels(SKILL_ZH);
const MECHANIC_LABEL = labels(MECHANIC_ZH);
const DIFFICULTY_LABEL = labels(DIFFICULTY_ZH);
const FRAMING_LABEL = labels(FRAMING_ZH);
const ROLE_LABEL = labels(ROLE_ZH);
const IMPORT_LABEL = labels(IMPORT_ZH);

const session = newSession("1");
const open = new Set<string>();
let preview: string | undefined;
let textScene: string | undefined;

function select<T extends string>(value: T | undefined, options: readonly T[], onchange: (v: T) => void, labels: Partial<Record<T, string>> = {}) {
  const el = h("select", { onchange: (e: Event) => onchange((e.target as HTMLSelectElement).value as T) });
  for (const o of options) el.append(h("option", { value: o, selected: o === (value ?? "") }, labels[o] ?? (o || L("任意", "any"))));
  return el;
}

function shell() {
  const app = $("app");
  app.replaceChildren(
    h("div", { class: "topbar" },
      h("div", { class: "brand" }, "ero-game ", h("span", {}, L("创作工坊", "Studio"))),
      h("label", { class: "field" }, L("随机种子", "Seed"), h("input", { id: "seed", value: session.seed, size: 10, oninput: (e: Event) => { session.seed = (e.target as HTMLInputElement).value; session.stale = true; renderStatus(); } })),
      h("label", { class: "field" }, L("候选数", "Candidates"), select(String(session.candidates) as "1" | "3" | "5", ["1", "3", "5"], (v) => { session.candidates = Number(v); session.stale = true; renderStatus(); })),
      h("label", { class: "field", title: L("按预计游玩时长扩写：不足时自动补检定与支线。0 表示不限。", "Expand to the estimated playtime: adds checks and side lines when short. 0 means no target.") }, L("目标时长", "Target playtime"),
        h("input", { id: "playtime", type: "number", min: 0, max: 600, step: 5, value: session.playtime, style: "width:4.5em", oninput: (e: Event) => { const v = (e.target as HTMLInputElement).valueAsNumber; session.playtime = Number.isFinite(v) ? Math.max(0, Math.round(v)) : 0; session.stale = true; renderStatus(); } }),
        L("分钟", "min")),
      h("label", { class: "field" }, L("生成方式", "Writer"), h("select", { id: "llm-mode", onchange: (e: Event) => { session.llm = (e.target as HTMLSelectElement).value === "ai" ? new ProxyClient() : undefined; session.stale = true; renderStatus(); } },
        h("option", { value: "offline", selected: true }, L("离线模板（无需密钥）", "Offline templates (no key)")),
        h("option", { value: "ai", id: "llm-ai", disabled: true }, L("AI 模型（检测中…）", "AI model (checking…)")))),
      h("label", { class: "field" }, L("模式", "Mode"), h("select", { id: "mode", onchange: (e: Event) => setMode((e.target as HTMLSelectElement).value as "single" | "campaign") },
        h("option", { value: "single", selected: true }, L("单章", "Single chapter")),
        h("option", { value: "campaign" }, L("战役（多章）", "Campaign (chapters)")))),
      h("div", { class: "spacer" }),
      h("span", { id: "state", class: "pill", "data-single": true }),
      h("button", { id: "btn-generate", class: "primary", "data-single": true, onclick: onGenerate }, L("生成内容包", "Generate pack")),
      h("button", { id: "btn-zip", "data-single": true, onclick: onZip }, L("导出 zip", "Export zip")),
      h("button", { id: "btn-sheet", "data-single": true, onclick: onSaveSheet }, L("保存节拍表", "Save beat sheet")),
    ),
    h("div", { id: "campaign-root", hidden: true }),
    h("main", { class: "layout", id: "single" },
      h("section", { class: "panel", id: "source-panel" },
        h("h2", {}, L("1 · 素材", "1 · Source")),
        h("div", { class: "stack" },
          h("div", { class: "row" },
            h("button", { onclick: () => $("file").click() }, L("打开文件…", "Open file…")),
            h("button", { onclick: () => $("folder").click() }, L("打开文件夹…", "Open folder…")),
            h("button", { id: "btn-sample", class: "ghost", onclick: () => { ($("outline") as HTMLTextAreaElement).value = sampleOutline; onAnalyze(); } }, L("载入示例", "Load sample")),
            h("input", { id: "file", type: "file", accept: ".md,.txt,.json,.zip", hidden: true, onchange: onFile }),
            h("input", { id: "folder", type: "file", webkitdirectory: true, multiple: true, hidden: true, onchange: onFile }),
          ),
          h("div", { id: "drop", class: "drop" }, L("拖入大纲（.md）、节拍表（.json）、导出包（.zip）或 packs/<id>/studio 文件夹", "Drop an outline (.md), beat sheet (.json), pack (.zip) or a packs/<id>/studio folder")),
          h("textarea", { id: "outline", spellcheck: false, placeholder: L("# 章节标题\n\npack_id: my_pack\npc_name: 林远\n\n## [intro] 第一幕\n@loc(酒馆:tavern) @npc(米拉:mira, age=30)…", "# Chapter title\n\npack_id: my_pack\npc_name: Lin Yuan\n\n## [intro] Act one\n@loc(Tavern:tavern) @npc(Mira:mira, age=30)…") }),
          h("div", { class: "row" }, h("button", { id: "btn-analyze", class: "primary", onclick: onAnalyze }, L("分析大纲", "Analyze outline")), h("span", { class: "hint" }, L("分析会覆盖当前节拍表。", "Analyzing replaces the current beat sheet."))),
          h("div", { id: "analyzer" }),
        ),
      ),
      h("section", { class: "panel", id: "beats-panel" }, h("h2", {}, L("2 · 节拍 ", "2 · Beats "), h("span", { class: "count", id: "beat-count" })), h("div", { id: "beats" })),
      h("section", { class: "panel", id: "pack-panel" }, h("h2", {}, L("3 · 内容包", "3 · Pack")), h("div", { id: "pack" })),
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

function setMode(mode: "single" | "campaign") {
  const campaign = mode === "campaign";
  $("single").hidden = campaign;
  $("campaign-root").hidden = !campaign;
  for (const el of document.querySelectorAll<HTMLElement>("[data-single]")) el.hidden = campaign;
  if (campaign) mountCampaign($("campaign-root"), { seed: () => session.seed, candidates: () => session.candidates, llm: () => session.llm });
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
    toast(L(`已导入${IMPORT_LABEL[kind] ?? kind}${warnings.length ? ` · ${warnings.length} 条警告` : ""}`, `Imported ${IMPORT_LABEL[kind] ?? kind}${warnings.length ? ` · ${warnings.length} warning(s)` : ""}`));
  } catch (err) {
    toast(L(`导入失败：${localize((err as Error).message)}`, `Import failed: ${(err as Error).message}`));
  }
}

function onAnalyze() {
  analyze(session, ($("outline") as HTMLTextAreaElement).value);
  open.clear();
  renderAll();
}

async function onGenerate() {
  if (!session.sheet) return toast(L("请先分析大纲或导入内容包。", "Analyze an outline or import a pack first."));
  const btn = $("btn-generate") as HTMLButtonElement;
  btn.disabled = true;
  btn.textContent = L("生成中…", "Generating…");
  try {
    await generate(session);
    preview = undefined;
    renderPack();
  } catch (err) {
    toast(L(`生成失败：${localize((err as Error).message)}`, `Generate failed: ${(err as Error).message}`));
  } finally {
    btn.textContent = L("生成内容包", "Generate pack");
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
  s.textContent = !session.sheet ? L("尚无节拍表", "No beat sheet") : !session.exported ? L("尚未生成", "Not generated") : session.stale ? L("已修改 · 请重新生成", "Edited · regenerate") : session.exported.report.ok ? L("内容包有效", "Pack valid") : L("内容包有错误", "Pack has errors");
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
      h("h4", {}, L("章节", "Chapter")),
      h("div", { class: "grid2" },
        h("label", { class: "l" }, L("标题", "Title"), h("input", { value: sheet.meta.title, oninput: (e: Event) => { sheet.meta.title = (e.target as HTMLInputElement).value; edited(); } })),
        h("label", { class: "l" }, L("内容包 id", "Pack id"), h("input", { value: sheet.meta.pack_id, pattern: "[a-z0-9_]+", oninput: (e: Event) => { sheet.meta.pack_id = (e.target as HTMLInputElement).value; edited(); } })),
      ),
      h("p", { class: "hint" }, L(`${sheet.locations.length} 个地点 · ${sheet.npcs.length} 个 NPC · ${sheet.companions.length} 名同伴 · ${sheet.meta.factions.length} 个阵营`, `${sheet.locations.length} locations · ${sheet.npcs.length} NPCs · ${sheet.companions.length} companions · ${sheet.meta.factions.length} factions`)),
      sheet.beats.some((b) => b.wrap)
        ? h("p", { class: "hint" }, L("生成按角色弧线排拍；交叉节拍会写入 _studio/arcs.json。章末收束编译为 wrap_node。", "Generation is arranged on character arcs; crossings go to _studio/arcs.json. The wrap beat compiles to wrap_node."))
        : h("p", { class: "hint" }, L("生成时若没有收束节拍，会自动补一节章末，避免章节在线头中途切断。", "If no wrap beat is marked, generate injects one so the chapter does not cut off mid-thread.")),
    ),
    sheet.warnings.length
      ? h("div", { class: "sub" }, h("h4", {}, L(`分析警告（${sheet.warnings.length}）`, `Analyzer warnings (${sheet.warnings.length})`)), h("ul", { class: "msgs" }, ...sheet.warnings.map((w) => h("li", { class: "warn" }, localize(w)))))
      : null,
  ].filter((x): x is HTMLDivElement => !!x));
}

function pathPill(p?: Path) {
  return h("span", { class: `pill ${p ?? ""}` }, PATH_LABEL[p ?? ""]);
}

function renderBeats() {
  const box = $("beats");
  const sheet = session.sheet;
  $("beat-count").textContent = sheet ? `(${sheet.beats.length})` : "";
  if (!sheet) return box.replaceChildren(h("div", { class: "empty" }, L("分析大纲或打开内容包后，即可编辑节拍。", "Analyze an outline or open a pack to edit beats.")));
  const sidecar = !session.stale ? parseArcsSidecar(session.exported?.files[`${STUDIO_DIR}/arcs.json`]) : undefined;
  const board = renderArcBoard(sheet, (id) => {
    open.add(id);
    renderBeats();
    document.querySelector(`[data-beat="${id}"]`)?.scrollIntoView({ block: "nearest" });
  }, sidecar);
  box.replaceChildren(board, ...sheet.beats.map((b, i) => beatCard(b, i, sheet.beats.length)));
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
    h("span", { class: "pill kind" }, KIND_LABEL[b.kind] ?? b.kind),
    pathPill(b.path),
    b.wrap ? h("span", { class: "pill" }, L("章末", "Wrap")) : null,
    b.nsfw.length ? h("span", { class: "pill adult" }, L(`${b.nsfw.length} 个成人节拍`, `${b.nsfw.length} adult beat(s)`)) : null,
    b.optional ? h("span", { class: "pill" }, L("可选", "Optional")) : null,
    h("button", { class: "small ghost", title: L("上移", "Move up"), disabled: i === 0, onclick: () => { moveBeat(session, b.id, -1); edited(); renderBeats(); } }, "↑"),
    h("button", { class: "small ghost", title: L("下移", "Move down"), disabled: i === n - 1, onclick: () => { moveBeat(session, b.id, 1); edited(); renderBeats(); } }, "↓"),
    h("button", { class: "small ghost", title: L("删除节拍", "Delete beat"), onclick: () => { if (confirm(L(`删除节拍「${b.title}」？`, `Delete beat "${b.title}"?`))) { removeBeat(session, b.id); edited(); renderBeats(); } } }, "✕"),
  );

  const body = h("div", { class: "body" },
    h("label", { class: "l" }, L("标题", "Title"), h("input", { name: "title", value: b.title, oninput: (e: Event) => set({ title: (e.target as HTMLInputElement).value }) })),
    h("div", { class: "grid3" },
      h("label", { class: "l" }, L("类型", "Kind"), select(b.kind, KINDS, (v) => set({ kind: v }, true), KIND_LABEL)),
      h("label", { class: "l" }, L("路线", "Path"), select((b.path ?? "") as Path | "", PATHS, (v) => set({ path: v || undefined }, true), PATH_LABEL)),
      h("label", { class: "check" }, h("input", { type: "checkbox", checked: b.optional, onchange: (e: Event) => set({ optional: (e.target as HTMLInputElement).checked }, true) }), L("可选", "Optional")),
      h("label", { class: "check" }, h("input", { type: "checkbox", checked: !!b.wrap, onchange: (e: Event) => set({ wrap: (e.target as HTMLInputElement).checked || undefined }, true) }), L("章末收束", "Chapter wrap")),
    ),
    h("label", { class: "l" }, L("梗概", "Summary"), h("textarea", { name: "summary", rows: 3, value: b.summary, oninput: (e: Event) => set({ summary: (e.target as HTMLTextAreaElement).value }) })),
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
      h("input", { type: "number", min: 5, max: 30, placeholder: c.difficulty ? DIFFICULTY_LABEL[c.difficulty as Difficulty] ?? "DC" : "DC", value: c.dc ?? "", oninput: (e: Event) => { const v = (e.target as HTMLInputElement).valueAsNumber; patch({ dc: Number.isFinite(v) ? v : undefined }); } }),
      h("div", { class: "row" },
        h("input", { placeholder: L("显示名", "Label"), value: c.label ?? "", oninput: (e: Event) => patch({ label: (e.target as HTMLInputElement).value || undefined }) }),
        h("button", { class: "small ghost", title: L("移除检定", "Remove check"), onclick: () => set({ checks: b.checks.filter((_, j) => j !== i) }, true) }, "✕"),
      ),
    );
  });
  return h("div", { class: "sub" },
    h("h4", {}, L(`检定（${b.checks.length}）`, `Checks (${b.checks.length})`)),
    ...rows,
    h("button", { class: "small", onclick: () => { open.add(b.id); set({ checks: [...b.checks, { skill: "persuasion", difficulty: "medium" }] }, true); } }, L("+ 检定", "+ Check")),
  );
}

function adultEditor(b: BeatDraft, set: Setter) {
  const cast = [...(session.sheet?.npcs ?? []), ...(session.sheet?.companions ?? [])];
  const cards = b.nsfw.map((n, i) => {
    const patch = (p: Partial<NsfwRequest>, rerender = false) => set({ nsfw: b.nsfw.map((x, j) => (j === i ? { ...x, ...p } : x)) }, rerender);
    return h("div", { class: "adult-card" },
      h("div", { class: "grid2" },
        h("label", { class: "l" }, L("对象（id）", "Partners (ids)"), h("input", { value: n.with.join(", "), list: "cast-ids", oninput: (e: Event) => patch({ with: (e.target as HTMLInputElement).value.split(/[,\s]+/).filter(Boolean) }) })),
        h("label", { class: "l" }, L("标签", "Tags"), h("input", { value: n.tags.join(", "), oninput: (e: Event) => patch({ tags: (e.target as HTMLInputElement).value.split(/[,\s]+/).filter(Boolean) }) })),
      ),
      h("div", { class: "grid3" },
        h("label", { class: "l" }, L("基调", "Tone"), select(n.framing, ["warm", "dark"] as NsfwFraming[], (v) => patch({ framing: v }), FRAMING_LABEL)),
        h("label", { class: "l" }, L("机制", "Mechanic"), select(n.mechanic ?? "choice", MECHANICS, (v) => patch({ mechanic: v }), MECHANIC_LABEL)),
        h("label", { class: "l" }, L("强度", "Intensity"), h("input", { type: "number", min: 1, max: 5, value: n.intensity ?? 3, oninput: (e: Event) => patch({ intensity: (e.target as HTMLInputElement).valueAsNumber || 3 }) })),
      ),
      h("div", { class: "row" },
        h("span", { class: "hint" }, L(
          n.framing === "dark"
            ? "暗黑（双方自愿）：权柄可以进床第，但她仍会问、你仍可停。写清动作，不要含蓄到看不懂。仅限成年女性。"
            : "温情：互相靠近、事后温存。写清动作（解开、进入她、抽送、高潮），不要含蓄到看不懂。仅限成年女性。双方自愿；玩家始终可以接受、拒绝（有后果）或选择非性向的替代方案。",
          n.framing === "dark"
            ? "Dark (still consensual): leverage may colour the scene, but she asks and you can stop. Name the act. Adult women only."
            : "Warm: mutual approach and aftercare. Name the act. Adult women only. Consensual; the player can always accept, refuse (with consequences) or pick a non-sexual alternative.",
        )),
        h("button", { class: "small ghost", onclick: () => set({ nsfw: b.nsfw.filter((_, j) => j !== i) }, true) }, L("移除", "Remove")),
      ),
    );
  });
  return h("div", { class: "sub" },
    h("h4", {}, L(`成人节拍（${b.nsfw.length}）`, `Adult beats (${b.nsfw.length})`)),
    h("datalist", { id: "cast-ids" }, ...cast.map((c) => h("option", { value: c.id }, c.name))),
    ...cards,
    h("button", { class: "small", onclick: () => { open.add(b.id); set({ nsfw: [...b.nsfw, { tags: ["romance"], with: b.companion_ids.slice(0, 1).concat(b.npc_ids.slice(0, 1)).slice(0, 1), framing: b.path === "evil" ? "dark" : "warm", mechanic: "check", intensity: 3, ...(b.path ? { path: b.path } : {}) }] }, true); } }, L("+ 成人节拍", "+ Adult beat")),
  );
}

function fightsEditor(b: BeatDraft, set: Setter) {
  return h("div", { class: "sub" },
    h("h4", {}, L(`战斗（${b.fights.length}）`, `Fights (${b.fights.length})`)),
    ...b.fights.map((f, i) => h("div", { class: "grid2" },
      select(f.difficulty, DIFFICULTIES, (v) => set({ fights: b.fights.map((x, j) => (j === i ? { ...x, difficulty: v } : x)) }), DIFFICULTY_LABEL),
      h("span", { class: "hint" }, f.enemies.map((e) => `${e.count ? `${e.count}× ` : ""}${e.hint}`).join(", ")),
    )),
  );
}

function rawEditor(b: BeatDraft) {
  const ta = h("textarea", { rows: 10, spellcheck: false, value: JSON.stringify(b, null, 2) });
  return h("details", { class: "sub" },
    h("summary", { class: "hint" }, L("原始 JSON", "Raw JSON")),
    ta,
    h("button", { class: "small", onclick: () => {
      try {
        const next = JSON.parse(ta.value) as BeatDraft;
        const sheet = session.sheet!;
        setSheet(session, { ...sheet, beats: sheet.beats.map((x) => (x.id === b.id ? next : x)) });
        open.add(next.id);
        renderAll();
      } catch (err) {
        toast(L(`JSON 无效：${(err as Error).message}`, `Invalid JSON: ${(err as Error).message}`));
      }
    } }, L("应用 JSON", "Apply JSON")),
  );
}

function renderPack() {
  const box = $("pack");
  const exp = session.exported;
  if (!exp) return box.replaceChildren(h("div", { class: "empty" }, L("点击生成，把节拍表编译成运行时内容包，并按 packs/schema 校验。", "Generate compiles the beat sheet into a runtime pack and validates it against packs/schema.")));
  const studio = session.result?.issues;
  const errors = [...(studio?.errors ?? []).map((e) => `studio ${e.code} ${e.path}: ${e.message}`), ...exp.report.errors];
  const warnings = [...(studio?.warnings ?? []).map((w) => `studio ${w.code} ${w.path}: ${w.message}`), ...exp.report.warnings, ...exp.style];
  const rows = intimateRows(exp.runtime);
  const rt = exp.runtime;
  box.replaceChildren(...[
    h("div", { class: "status" },
      h("span", { class: `pill ${errors.length ? "err" : "ok"}` }, L(`${errors.length} 个错误`, `${errors.length} error(s)`)),
      h("span", { class: `pill ${warnings.length ? "warn" : "ok"}` }, L(`${warnings.length} 条警告`, `${warnings.length} warning(s)`)),
      h("span", { class: "pill" }, L(`${exp.notes.length} 条编译说明`, `${exp.notes.length} compile note(s)`)),
      h("span", { class: `pill ${exp.playtime.target && exp.playtime.minutes < exp.playtime.target ? "err" : "ok"}` }, L(`预计约 ${Math.round(exp.playtime.minutes)} 分钟${exp.playtime.target ? ` / 目标 ${exp.playtime.target} 分钟` : ""}`, `≈${Math.round(exp.playtime.minutes)} min${exp.playtime.target ? ` / target ${exp.playtime.target} min` : ""}`)),
      h("span", { class: "muted" }, L(`${rt.manifest.id} · ${rt.nodes.length} 个节点 · ${rt.characters.length} 名角色 · ${rt.encounters.length} 场遭遇 · ${exp.playtime.parts.checks} 次检定`, `${rt.manifest.id} · ${rt.nodes.length} nodes · ${rt.characters.length} characters · ${rt.encounters.length} encounters · ${exp.playtime.parts.checks} checks`)),
    ),
    session.result?.scale?.added.length
      ? h("p", { class: "hint" }, L(`大纲原本约 ${Math.round(session.result.scale.before)} 分钟，为达到目标时长已补充：${session.result.scale.added.join("、")}。`, `The outline ran ≈${Math.round(session.result.scale.before)} min; added to reach the target: ${session.result.scale.added.join(", ")}.`))
      : null,
    h("div", { class: "sub" },
      h("h4", {}, L(`玩家完整选择权（${rows.filter((r) => r.ok).length}/${rows.length} 个亲密节点）`, `Full player choice (${rows.filter((r) => r.ok).length}/${rows.length} intimate nodes)`)),
      rows.length
        ? h("table", {},
          h("thead", {}, h("tr", {}, h("th", {}, L("节点", "Node")), h("th", {}, L("选项", "Choices")))),
          h("tbody", {}, ...rows.map((r) => h("tr", {},
            h("td", {}, h("span", { class: `pill ${r.ok ? "ok" : "err"}` }, r.ok ? L("完整", "complete") : L("缺失", "missing")), " ", h("code", {}, r.node), h("div", { class: "hint" }, r.partners.join(", "))),
            h("td", {}, ...r.choices.map((c) => h("div", { class: "choice" }, h("span", { class: "pill" }, c.role ? ROLE_LABEL[c.role] ?? c.role : L("无角色", "no role")), " ", c.text, c.locked ? h("span", { class: "hint" }, L("（满足条件后解锁）", " (unlocks when requirements are met)")) : null))),
          ))))
        : h("p", { class: "hint" }, L("没有亲密节点。", "No intimate nodes.")),
    ),
    proseEditor(),
    errors.length || warnings.length || exp.notes.length
      ? h("div", { class: "sub" }, h("h4", {}, L("校验", "Validation")), h("ul", { class: "msgs" },
        ...errors.map((e) => h("li", { class: "err" }, localize(e))),
        ...warnings.map((w) => h("li", { class: "warn" }, localize(w))),
        ...exp.notes.map((n) => h("li", { class: "note" }, localize(n))),
      ))
      : null,
    h("div", { class: "sub" },
      h("h4", {}, L(`文件（${Object.keys(exp.files).length}）`, `Files (${Object.keys(exp.files).length})`)),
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
    h("h4", {}, L("正文 ", "Text "), h("span", { class: "hint" }, L("改动会标记为手改，重新生成时保留；导出包随之更新。", "Edits are marked hand-edited, kept on regenerate, and update the export."))),
    select(textScene, scenes.map((s) => s.id), (v) => { textScene = v; renderPack(); }, titles),
    h("div", { class: "prose" }, ...rows.map((r) => h("label", { class: "prose-row" },
      h("span", { class: "hint" }, r.label, r.edited ? h("span", { class: "pill warn" }, L("已手改", "hand-edited")) : null),
      h("textarea", {
        rows: Math.min(4, Math.max(1, Math.ceil([...r.text].length / 40))),
        onchange: (e: Event) => {
          try {
            editText(session, r.table, r.id, r.path, (e.target as HTMLTextAreaElement).value);
            renderPack();
            renderStatus();
          } catch (err) {
            toast(L(`保存失败：${localize((err as Error).message)}`, `Save failed: ${(err as Error).message}`));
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
  opt.textContent = st?.configured ? L(`AI 模型（${st.model ?? "已配置"}）`, `AI model (${st.model ?? "configured"})`) : st ? L("AI 模型（服务器未配置 STUDIO_LLM_*）", "AI model (server has no STUDIO_LLM_*)") : L("AI 模型（仅发布版可用）", "AI model (published build only)");
});
renderAll();
