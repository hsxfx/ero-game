import sampleOutline from "../../evals/fixtures/ch1-elven-border-tavern/outline.md?raw";
import type { BeatDraft, CheckRequest, NsfwRequest } from "../analyzer/types";
import type { BeatKind, Difficulty, NsfwFraming, NsfwMechanicType, Path, Skill } from "../ir/types";
import {
  analyze, exportZip, generate, importFiles, intimateRows, moveBeat, newSession, removeBeat, setSheet, unzipText, updateBeat,
} from "./session";

const KINDS: BeatKind[] = ["intro", "hook", "twist", "recruit", "side", "climax", "resolution"];
const PATHS: (Path | "")[] = ["", "heroic", "evil", "neutral"];
const SKILLS: Skill[] = [
  "acrobatics", "animal_handling", "arcana", "athletics", "deception", "history", "insight", "intimidation", "investigation",
  "medicine", "nature", "perception", "performance", "persuasion", "religion", "sleight_of_hand", "stealth", "survival",
];
const MECHANICS: NsfwMechanicType[] = ["choice", "check", "contest", "resource"];
const DIFFICULTIES: Difficulty[] = ["easy", "medium", "hard", "deadly"];

const session = newSession("1");
const open = new Set<string>();
let preview: string | undefined;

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
  for (const o of options) el.append(h("option", { value: o, selected: o === (value ?? "") }, labels[o] ?? (o || "any")));
  return el;
}

function shell() {
  const app = $("app");
  app.replaceChildren(
    h("div", { class: "topbar" },
      h("div", { class: "brand" }, "ero-game ", h("span", {}, "Studio")),
      h("label", { class: "field" }, "Seed", h("input", { id: "seed", value: session.seed, size: 10, oninput: (e: Event) => { session.seed = (e.target as HTMLInputElement).value; session.stale = true; renderStatus(); } })),
      h("label", { class: "field" }, "Candidates", select(String(session.candidates) as "1" | "3" | "5", ["1", "3", "5"], (v) => { session.candidates = Number(v); session.stale = true; renderStatus(); })),
      h("div", { class: "spacer" }),
      h("span", { id: "state", class: "pill" }),
      h("button", { id: "btn-generate", class: "primary", onclick: onGenerate }, "Generate pack"),
      h("button", { id: "btn-zip", onclick: onZip }, "Export zip"),
      h("button", { id: "btn-sheet", onclick: onSaveSheet }, "Save beat sheet"),
    ),
    h("main", { class: "layout" },
      h("section", { class: "panel", id: "source-panel" },
        h("h2", {}, "1 · Source"),
        h("div", { class: "stack" },
          h("div", { class: "row" },
            h("button", { onclick: () => $("file").click() }, "Open file…"),
            h("button", { onclick: () => $("folder").click() }, "Open folder…"),
            h("button", { id: "btn-sample", class: "ghost", onclick: () => { ($("outline") as HTMLTextAreaElement).value = sampleOutline; onAnalyze(); } }, "Load sample"),
            h("input", { id: "file", type: "file", accept: ".md,.txt,.json,.zip", hidden: true, onchange: onFile }),
            h("input", { id: "folder", type: "file", webkitdirectory: true, multiple: true, hidden: true, onchange: onFile }),
          ),
          h("div", { id: "drop", class: "drop" }, "Drop an outline (.md), beat sheet (.json), exported pack (.zip) or a packs/<id>/studio folder"),
          h("textarea", { id: "outline", spellcheck: false, placeholder: "# Chapter title\n\npack_id: my_pack\n\n## [intro] First beat\n@loc(Tavern:tavern) @npc(Mira:mira, age=30)…" }),
          h("div", { class: "row" }, h("button", { id: "btn-analyze", class: "primary", onclick: onAnalyze }, "Analyze outline"), h("span", { class: "hint" }, "Analyzing replaces the beat sheet.")),
          h("div", { id: "analyzer" }),
        ),
      ),
      h("section", { class: "panel", id: "beats-panel" }, h("h2", {}, "2 · Beats ", h("span", { class: "count", id: "beat-count" })), h("div", { id: "beats" })),
      h("section", { class: "panel", id: "pack-panel" }, h("h2", {}, "3 · Pack"), h("div", { id: "pack" })),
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
    toast(`Imported ${kind.replace("_", " ")}${warnings.length ? ` · ${warnings.length} warning(s)` : ""}`);
  } catch (err) {
    toast(`Import failed: ${(err as Error).message}`);
  }
}

function onAnalyze() {
  analyze(session, ($("outline") as HTMLTextAreaElement).value);
  open.clear();
  renderAll();
}

async function onGenerate() {
  if (!session.sheet) return toast("Analyze an outline or import a pack first.");
  const btn = $("btn-generate") as HTMLButtonElement;
  btn.disabled = true;
  btn.textContent = "Generating…";
  try {
    await generate(session);
    preview = undefined;
    renderPack();
  } catch (err) {
    toast(`Generate failed: ${(err as Error).message}`);
  } finally {
    btn.textContent = "Generate pack";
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
  s.textContent = !session.sheet ? "no beat sheet" : !session.exported ? "not generated" : session.stale ? "edited · regenerate" : session.exported.report.ok ? "pack valid" : "pack has errors";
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
      h("h4", {}, "Chapter"),
      h("div", { class: "grid2" },
        h("label", { class: "l" }, "Title", h("input", { value: sheet.meta.title, oninput: (e: Event) => { sheet.meta.title = (e.target as HTMLInputElement).value; edited(); } })),
        h("label", { class: "l" }, "Pack id", h("input", { value: sheet.meta.pack_id, pattern: "[a-z0-9_]+", oninput: (e: Event) => { sheet.meta.pack_id = (e.target as HTMLInputElement).value; edited(); } })),
      ),
      h("p", { class: "hint" }, `${sheet.locations.length} locations · ${sheet.npcs.length} NPCs · ${sheet.companions.length} companions · ${sheet.meta.factions.length} factions`),
    ),
    sheet.warnings.length
      ? h("div", { class: "sub" }, h("h4", {}, `Analyzer warnings (${sheet.warnings.length})`), h("ul", { class: "msgs" }, ...sheet.warnings.map((w) => h("li", { class: "warn" }, w))))
      : null,
  ].filter((x): x is HTMLDivElement => !!x));
}

function pathPill(p?: Path) {
  return p ? h("span", { class: `pill ${p}` }, p) : h("span", { class: "pill" }, "any path");
}

function renderBeats() {
  const box = $("beats");
  const sheet = session.sheet;
  $("beat-count").textContent = sheet ? `(${sheet.beats.length})` : "";
  if (!sheet) return box.replaceChildren(h("div", { class: "empty" }, "Analyze an outline or open a pack to edit its beats."));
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
    h("span", { class: "pill kind" }, b.kind),
    pathPill(b.path),
    b.nsfw.length ? h("span", { class: "pill adult" }, `${b.nsfw.length} adult`) : null,
    b.optional ? h("span", { class: "pill" }, "optional") : null,
    h("button", { class: "small ghost", title: "Move up", disabled: i === 0, onclick: () => { moveBeat(session, b.id, -1); edited(); renderBeats(); } }, "↑"),
    h("button", { class: "small ghost", title: "Move down", disabled: i === n - 1, onclick: () => { moveBeat(session, b.id, 1); edited(); renderBeats(); } }, "↓"),
    h("button", { class: "small ghost", title: "Delete beat", onclick: () => { if (confirm(`Delete beat "${b.title}"?`)) { removeBeat(session, b.id); edited(); renderBeats(); } } }, "✕"),
  );

  const body = h("div", { class: "body" },
    h("label", { class: "l" }, "Title", h("input", { name: "title", value: b.title, oninput: (e: Event) => set({ title: (e.target as HTMLInputElement).value }) })),
    h("div", { class: "grid3" },
      h("label", { class: "l" }, "Kind", select(b.kind, KINDS, (v) => set({ kind: v }, true))),
      h("label", { class: "l" }, "Path", select((b.path ?? "") as Path | "", PATHS, (v) => set({ path: v || undefined }, true), { "": "any" })),
      h("label", { class: "check" }, h("input", { type: "checkbox", checked: b.optional, onchange: (e: Event) => set({ optional: (e.target as HTMLInputElement).checked }, true) }), "Optional"),
    ),
    h("label", { class: "l" }, "Summary", h("textarea", { name: "summary", rows: 3, value: b.summary, oninput: (e: Event) => set({ summary: (e.target as HTMLTextAreaElement).value }) })),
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
      select((c.skill ?? "persuasion") as Skill, SKILLS, (v) => patch({ skill: v })),
      h("input", { type: "number", min: 5, max: 30, placeholder: c.difficulty ?? "DC", value: c.dc ?? "", oninput: (e: Event) => { const v = (e.target as HTMLInputElement).valueAsNumber; patch({ dc: Number.isFinite(v) ? v : undefined }); } }),
      h("div", { class: "row" },
        h("input", { placeholder: "label", value: c.label ?? "", oninput: (e: Event) => patch({ label: (e.target as HTMLInputElement).value || undefined }) }),
        h("button", { class: "small ghost", title: "Remove check", onclick: () => set({ checks: b.checks.filter((_, j) => j !== i) }, true) }, "✕"),
      ),
    );
  });
  return h("div", { class: "sub" },
    h("h4", {}, `Checks (${b.checks.length})`),
    ...rows,
    h("button", { class: "small", onclick: () => { open.add(b.id); set({ checks: [...b.checks, { skill: "persuasion", difficulty: "medium" }] }, true); } }, "+ check"),
  );
}

function adultEditor(b: BeatDraft, set: Setter) {
  const cast = [...(session.sheet?.npcs ?? []), ...(session.sheet?.companions ?? [])];
  const cards = b.nsfw.map((n, i) => {
    const patch = (p: Partial<NsfwRequest>, rerender = false) => set({ nsfw: b.nsfw.map((x, j) => (j === i ? { ...x, ...p } : x)) }, rerender);
    return h("div", { class: "adult-card" },
      h("div", { class: "grid2" },
        h("label", { class: "l" }, "Partners (ids)", h("input", { value: n.with.join(", "), list: "cast-ids", oninput: (e: Event) => patch({ with: (e.target as HTMLInputElement).value.split(/[,\s]+/).filter(Boolean) }) })),
        h("label", { class: "l" }, "Tags", h("input", { value: n.tags.join(", "), oninput: (e: Event) => patch({ tags: (e.target as HTMLInputElement).value.split(/[,\s]+/).filter(Boolean) }) })),
      ),
      h("div", { class: "grid3" },
        h("label", { class: "l" }, "Framing", select(n.framing, ["warm", "dark"] as NsfwFraming[], (v) => patch({ framing: v }))),
        h("label", { class: "l" }, "Mechanic", select(n.mechanic ?? "choice", MECHANICS, (v) => patch({ mechanic: v }))),
        h("label", { class: "l" }, "Intensity", h("input", { type: "number", min: 1, max: 5, value: n.intensity ?? 3, oninput: (e: Event) => patch({ intensity: (e.target as HTMLInputElement).valueAsNumber || 3 }) })),
      ),
      h("div", { class: "row" },
        h("span", { class: "hint" }, "Consensual only. The player always gets accept, refuse (with consequences) and a non-sexual alternate."),
        h("button", { class: "small ghost", onclick: () => set({ nsfw: b.nsfw.filter((_, j) => j !== i) }, true) }, "Remove"),
      ),
    );
  });
  return h("div", { class: "sub" },
    h("h4", {}, `Adult beats (${b.nsfw.length})`),
    h("datalist", { id: "cast-ids" }, ...cast.map((c) => h("option", { value: c.id }, c.name))),
    ...cards,
    h("button", { class: "small", onclick: () => { open.add(b.id); set({ nsfw: [...b.nsfw, { tags: ["romance"], with: b.companion_ids.slice(0, 1).concat(b.npc_ids.slice(0, 1)).slice(0, 1), framing: b.path === "evil" ? "dark" : "warm", mechanic: "check", intensity: 3, ...(b.path ? { path: b.path } : {}) }] }, true); } }, "+ adult beat"),
  );
}

function fightsEditor(b: BeatDraft, set: Setter) {
  return h("div", { class: "sub" },
    h("h4", {}, `Fights (${b.fights.length})`),
    ...b.fights.map((f, i) => h("div", { class: "grid2" },
      select(f.difficulty, DIFFICULTIES, (v) => set({ fights: b.fights.map((x, j) => (j === i ? { ...x, difficulty: v } : x)) })),
      h("span", { class: "hint" }, f.enemies.map((e) => `${e.count ? `${e.count}× ` : ""}${e.hint}`).join(", ")),
    )),
  );
}

function rawEditor(b: BeatDraft) {
  const ta = h("textarea", { rows: 10, spellcheck: false, value: JSON.stringify(b, null, 2) });
  return h("details", { class: "sub" },
    h("summary", { class: "hint" }, "Raw JSON"),
    ta,
    h("button", { class: "small", onclick: () => {
      try {
        const next = JSON.parse(ta.value) as BeatDraft;
        const sheet = session.sheet!;
        setSheet(session, { ...sheet, beats: sheet.beats.map((x) => (x.id === b.id ? next : x)) });
        open.add(next.id);
        renderAll();
      } catch (err) {
        toast(`Invalid JSON: ${(err as Error).message}`);
      }
    } }, "Apply JSON"),
  );
}

function renderPack() {
  const box = $("pack");
  const exp = session.exported;
  if (!exp) return box.replaceChildren(h("div", { class: "empty" }, "Generate to compile the beat sheet into a runtime pack and validate it against packs/schema."));
  const studio = session.result?.issues;
  const errors = [...(studio?.errors ?? []).map((e) => `studio ${e.code} ${e.path}: ${e.message}`), ...exp.report.errors];
  const warnings = [...(studio?.warnings ?? []).map((w) => `studio ${w.code} ${w.path}: ${w.message}`), ...exp.report.warnings];
  const rows = intimateRows(exp.runtime);
  const rt = exp.runtime;
  box.replaceChildren(...[
    h("div", { class: "status" },
      h("span", { class: `pill ${errors.length ? "err" : "ok"}` }, `${errors.length} errors`),
      h("span", { class: `pill ${warnings.length ? "warn" : "ok"}` }, `${warnings.length} warnings`),
      h("span", { class: "pill" }, `${exp.notes.length} compile notes`),
      h("span", { class: "muted" }, `${rt.manifest.id} · ${rt.nodes.length} nodes · ${rt.characters.length} characters · ${rt.encounters.length} encounters`),
    ),
    h("div", { class: "sub" },
      h("h4", {}, `Full player choice (${rows.filter((r) => r.ok).length}/${rows.length} intimate nodes)`),
      rows.length
        ? h("table", {},
          h("thead", {}, h("tr", {}, h("th", {}, "Node"), h("th", {}, "Choices"))),
          h("tbody", {}, ...rows.map((r) => h("tr", {},
            h("td", {}, h("span", { class: `pill ${r.ok ? "ok" : "err"}` }, r.ok ? "ok" : "missing"), " ", h("code", {}, r.node), h("div", { class: "hint" }, r.partners.join(", "))),
            h("td", {}, ...r.choices.map((c) => h("div", { class: "choice" }, h("span", { class: "pill" }, c.role ?? "no role"), " ", c.text, c.locked ? h("span", { class: "hint" }, " (locked until requirements are met)") : null))),
          ))))
        : h("p", { class: "hint" }, "No intimate nodes."),
    ),
    errors.length || warnings.length || exp.notes.length
      ? h("div", { class: "sub" }, h("h4", {}, "Validation"), h("ul", { class: "msgs" },
        ...errors.map((e) => h("li", { class: "err" }, e)),
        ...warnings.map((w) => h("li", { class: "warn" }, w)),
        ...exp.notes.map((n) => h("li", { class: "note" }, n)),
      ))
      : null,
    h("div", { class: "sub" },
      h("h4", {}, `Files (${Object.keys(exp.files).length})`),
      h("div", { class: "files" }, ...Object.keys(exp.files).sort().map((p) => h("button", { onclick: () => { preview = p; renderPack(); } }, p))),
      preview ? h("pre", { class: "preview" }, exp.files[preview]!.slice(0, 20000)) : null,
    ),
  ].filter((x): x is HTMLDivElement => !!x));
}

shell();
renderAll();
