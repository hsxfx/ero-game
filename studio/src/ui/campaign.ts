import sampleCampaign from "../../evals/campaigns/zh-2h/outline.md?raw";
import { buildChapter, chainCheck, chapterSeed, regenerateChapter, type CampaignBuildOptions, type ChainCheck, type ChapterBuild } from "../campaign/build";
import { planCampaign, type CampaignPlan, type ThreadKind } from "../campaign/plan";
import { priorFromRuntime } from "../chain/prior";
import { MIN_CHAPTER_MINUTES, parseMinutes } from "../core/playtime";
import { STUDIO_DIR, zipFiles } from "../export/pack-files";
import { parseArcsSidecar, renderArcBoard } from "./arcs";
import { L, localize } from "../i18n/messages";
import { createLlmGenerators } from "../llm/registry";
import type { Condition } from "../ir/types";
import type { LlmClient } from "../llm/types";
import { $, download, h, toast } from "./dom";

export interface CampaignHost {
  seed: () => string;
  candidates: () => number;
  llm: () => LlmClient | undefined;
}

const THREAD_ZH: Record<ThreadKind, string> = { romance: "感情线", rival: "宿敌", reward: "奖励", shop: "商店", pivot: "道德抉择" };
const THREAD_EN: Record<ThreadKind, string> = { romance: "romance", rival: "rival", reward: "rewards", shop: "shop", pivot: "moral pivot" };

const state: {
  source: string;
  total: string;
  chapterMin: string;
  plan?: CampaignPlan;
  chapters: (ChapterBuild | undefined)[];
  seeds: string[];
  chain?: ChainCheck;
  busy?: string;
} = { source: "", total: "2h", chapterMin: "30m", chapters: [], seeds: [] };

let host: CampaignHost;

function opts(): CampaignBuildOptions {
  const client = host.llm();
  return { seed: host.seed(), seeds: state.seeds, candidates: host.candidates(), ...(client ? { generators: createLlmGenerators(client) } : {}) };
}

function onPlan() {
  try {
    const total = parseMinutes(state.total);
    const chapterMin = parseMinutes(state.chapterMin) ?? MIN_CHAPTER_MINUTES;
    if (!total) throw new Error(L(`总时长「${state.total}」无效，例如 2h、90m、3小时`, `Total playtime "${state.total}" is invalid; e.g. 2h, 90m`));
    state.plan = planCampaign(state.source, { total, chapterMin });
    state.chapters = [];
    state.chain = undefined;
    state.seeds = state.plan.chapters.map((_, k) => chapterSeed({ seed: host.seed() }, k));
  } catch (err) {
    toast(L(`规划失败：${localize((err as Error).message)}`, `Planning failed: ${(err as Error).message}`));
  }
  render();
}

async function busy(label: string, work: () => Promise<void>) {
  state.busy = label;
  render();
  try {
    await work();
  } catch (err) {
    toast(L(`生成失败：${localize((err as Error).message)}`, `Generate failed: ${(err as Error).message}`));
  } finally {
    state.busy = undefined;
    render();
  }
}

function onBuildAll() {
  const plan = state.plan;
  if (!plan) return;
  void busy("all", async () => {
    const out: ChapterBuild[] = [];
    for (let k = 0; k < plan.chapters.length; k++) {
      state.busy = String(k);
      render();
      out.push(await buildChapter(plan, k, out[k - 1], out.map((c) => priorFromRuntime(c.export.runtime)), state.seeds[k] ?? chapterSeed(opts(), k), opts()));
      state.chapters = [...out];
    }
    state.chain = chainCheck(plan, out);
  });
}

function onRegen(k: number) {
  const plan = state.plan;
  const built = state.chapters;
  if (!plan || built.length !== plan.chapters.length || built.some((c) => !c)) return toast(L("请先生成全部章节。", "Generate every chapter first."));
  void busy(String(k), async () => {
    const before = built as ChapterBuild[];
    const r = await regenerateChapter(plan, { chapters: before, chain: state.chain ?? { ok: true, errors: [] } }, k, state.seeds[k]!, opts());
    state.chapters = r.chapters as ChapterBuild[];
    state.chain = r.chain;
    toast(L(`第${k + 1}章已重新生成；有变化的章节：${r.changed.map((j) => j + 1).join("、") || "无"}`, `Chapter ${k + 1} regenerated; changed: ${r.changed.map((j) => j + 1).join(", ") || "none"}`));
  });
}

function onZip() {
  const plan = state.plan;
  if (!plan || state.chapters.some((c) => !c) || state.chapters.length !== plan.chapters.length) return;
  const all: Record<string, string> = {};
  for (const c of state.chapters as ChapterBuild[]) for (const [p, t] of Object.entries(c.export.files)) all[`${c.export.runtime.manifest.id}/${p}`] = t;
  all["campaign.json"] = `${JSON.stringify({ plan, built: (state.chapters as ChapterBuild[]).map((c) => ({ index: c.index, pack_id: c.export.runtime.manifest.id, seed: c.seed, digest: c.digest, minutes: c.export.playtime.minutes })) }, null, 2)}\n`;
  download(`${plan.campaign_id}.zip`, zipFiles(all, plan.campaign_id).slice().buffer as ArrayBuffer, "application/zip");
}

function chapterOk(c: ChapterBuild, budget: number): boolean {
  return c.result.issues.ok && c.export.report.ok && c.export.playtime.minutes >= budget;
}

function chapterTable(plan: CampaignPlan) {
  return h("table", { class: "campaign-table" },
    h("thead", {}, h("tr", {},
      h("th", { style: "width:3em" }, L("章", "Ch.")), h("th", {}, L("标题", "Title")), h("th", { style: "width:3.5em" }, L("幕", "Act")),
      h("th", { style: "width:5em" }, L("预算", "Budget")), h("th", { style: "width:5em" }, L("大纲", "Outline")), h("th", { style: "width:5em" }, L("预计", "Estimate")),
      h("th", { style: "width:4em" }, L("节拍", "Beats")), h("th", { style: "width:6em" }, L("状态", "Status")), h("th", { style: "width:14em" }, L("种子 · 重新生成", "Seed · regenerate")),
    )),
    h("tbody", {}, ...plan.chapters.map((c) => {
      const b = state.chapters[c.index];
      const running = state.busy === String(c.index);
      return h("tr", { "data-chapter": String(c.index + 1) },
        h("td", {}, String(c.index + 1)),
        h("td", {}, c.title, h("div", { class: "hint" }, c.sheet.meta.pack_id)),
        h("td", {}, L(`第${c.act}幕`, `Act ${c.act}`)),
        h("td", {}, L(`${c.budget} 分钟`, `${c.budget} min`)),
        h("td", {}, L(`${Math.round(c.outline_minutes)} 分钟`, `${Math.round(c.outline_minutes)} min`)),
        h("td", {}, b ? L(`${Math.round(b.export.playtime.minutes)} 分钟`, `${Math.round(b.export.playtime.minutes)} min`) : "—"),
        h("td", {}, String(c.beat_ids.length)),
        h("td", {}, running
          ? h("span", { class: "pill warn" }, L("生成中…", "Generating…"))
          : b ? h("span", { class: `pill ${chapterOk(b, c.budget) ? "ok" : "err"}` }, chapterOk(b, c.budget) ? L("通过", "OK") : L("有错误", "Errors")) : h("span", { class: "pill" }, L("未生成", "Not built"))),
        h("td", {}, h("div", { class: "row" },
          h("input", { value: state.seeds[c.index] ?? "", size: 8, "aria-label": L(`第${c.index + 1}章种子`, `Chapter ${c.index + 1} seed`), oninput: (e: Event) => { state.seeds[c.index] = (e.target as HTMLInputElement).value; } }),
          h("button", { class: "small", "data-regen": String(c.index + 1), disabled: !!state.busy || !b, onclick: () => onRegen(c.index) }, L("重新生成", "Regenerate")),
        )),
      );
    })),
  );
}

const gateText = (g: Condition): string => ("flag" in g ? (g.eq === undefined || g.eq === true ? g.flag : `${g.flag}=${String(g.eq)}`) : "all" in g ? g.all.map(gateText).join(" & ") : JSON.stringify(g));

function threadMap(plan: CampaignPlan) {
  const kindLabel = (k: ThreadKind) => L(THREAD_ZH[k], THREAD_EN[k]);
  return h("table", { class: "thread-map" },
    h("thead", {}, h("tr", {}, h("th", { style: "width:11em" }, L("线索", "Thread")), ...plan.chapters.map((c) => h("th", {}, L(`第${c.index + 1}章`, `Ch. ${c.index + 1}`))))),
    h("tbody", {}, ...plan.threads.map((t) => h("tr", { "data-thread": t.kind },
      h("td", {}, h("span", { class: `pill thread-${t.kind}` }, kindLabel(t.kind)), " ", t.label),
      ...plan.chapters.map((c) => {
        const here = t.stages.filter((s) => s.chapter === c.index);
        return h("td", {}, ...here.map((s) => h("div", { class: "stage", title: s.gate ? JSON.stringify(s.gate) : "" },
          h("span", { class: "dot" }, s.gate ? "◆" : "●"), " ",
          h("code", {}, s.beat), s.flag ? h("div", { class: "hint" }, `→ ${s.flag}`) : null, s.gate && !s.flag ? h("div", { class: "hint" }, L(`读取 ${gateText(s.gate)}`, `reads ${gateText(s.gate)}`)) : null,
        )));
      }),
    ))),
  );
}

export function renderCampaign(root: HTMLElement, h0: CampaignHost) {
  host = h0;
  root.replaceChildren(
    h("main", { class: "layout campaign" },
      h("section", { class: "panel", id: "campaign-source" },
        h("h2", {}, L("1 · 战役大纲", "1 · Campaign outline")),
        h("div", { class: "stack" },
          h("div", { class: "row" }, h("button", { class: "ghost", onclick: () => { state.source = sampleCampaign; ($("campaign-outline") as HTMLTextAreaElement).value = sampleCampaign; } }, L("载入示例", "Load sample"))),
          h("textarea", { id: "campaign-outline", spellcheck: false, value: state.source, placeholder: L("# 战役标题\n\n## [intro] 第一幕…\n（可选：用 # 标题 手动分章）", "# Campaign title\n\n## [intro] Act one…\n(optional: # headings mark chapters)"), oninput: (e: Event) => { state.source = (e.target as HTMLTextAreaElement).value; } }),
          h("div", { class: "grid2" },
            h("label", { class: "l" }, L("总时长", "Total playtime"), h("input", { id: "campaign-total", value: state.total, oninput: (e: Event) => { state.total = (e.target as HTMLInputElement).value; } })),
            h("label", { class: "l" }, L("每章最短", "Min chapter"), h("input", { id: "campaign-min", value: state.chapterMin, oninput: (e: Event) => { state.chapterMin = (e.target as HTMLInputElement).value; } })),
          ),
          h("div", { class: "row" },
            h("button", { id: "btn-plan", class: "primary", disabled: !!state.busy, onclick: onPlan }, L("规划战役", "Plan campaign")),
            h("span", { class: "hint" }, L("按总时长与每章最短时长分章，并布置跨章线索。", "Splits by total and minimum chapter length and plants cross-chapter threads.")),
          ),
          state.plan?.warnings.length ? h("ul", { class: "msgs" }, ...state.plan.warnings.map((w) => h("li", { class: "warn" }, localize(w)))) : null,
        ),
      ),
      h("section", { class: "panel wide", id: "campaign-chapters" },
        h("h2", {}, L("2 · 章节", "2 · Chapters"), state.plan ? h("span", { class: "count" }, L(`${state.plan.chapters.length} 章 · 共 ${state.plan.total_minutes} 分钟`, `${state.plan.chapters.length} chapters · ${state.plan.total_minutes} min`)) : null),
        state.plan
          ? h("div", { class: "stack" },
            h("div", { class: "row" },
              h("button", { id: "btn-build-all", class: "primary", disabled: !!state.busy, onclick: onBuildAll }, state.busy ? L("生成中…", "Generating…") : L("生成全部章节", "Generate all chapters")),
              h("button", { id: "btn-campaign-zip", disabled: !!state.busy || state.chapters.length !== state.plan.chapters.length, onclick: onZip }, L("导出 zip", "Export zip")),
              state.chain ? h("span", { id: "chain-state", class: `pill ${state.chain.ok ? "ok" : "err"}` }, state.chain.ok ? L("章节衔接通过", "Chain OK") : L(`章节衔接有 ${state.chain.errors.length} 个问题`, `Chain: ${state.chain.errors.length} problem(s)`)) : null,
            ),
            chapterTable(state.plan),
            h("h4", {}, L("角色支线", "Character arcs")),
            h("div", { class: "campaign-arcs" }, ...state.plan.chapters.map((c) => h("details", { open: c.index === 0 },
              h("summary", {}, L(`第${c.index + 1}章 · ${c.title}`, `Ch. ${c.index + 1} · ${c.title}`)),
              renderArcBoard(c.sheet, () => {}, parseArcsSidecar(state.chapters[c.index]?.export.files[`${STUDIO_DIR}/arcs.json`])),
            ))),
            state.chain?.errors.length ? h("ul", { class: "msgs" }, ...state.chain.errors.map((e) => h("li", { class: "err" }, e))) : null,
            h("h4", {}, L("线索图", "Thread map"), h("span", { class: "hint" }, L("  ● 设置旗标  ◆ 读取前章旗标", "  ● sets a flag  ◆ reads an earlier flag"))),
            threadMap(state.plan),
          )
          : h("div", { class: "empty" }, L("粘贴整部大纲或故事梗概，填写总时长，然后点击「规划战役」。", "Paste a whole outline or synopsis, set the total playtime, then click Plan campaign.")),
      ),
    ),
  );
}

let rootEl: HTMLElement | undefined;
function render() {
  if (rootEl && host) renderCampaign(rootEl, host);
}

export function mountCampaign(root: HTMLElement, h0: CampaignHost) {
  rootEl = root;
  renderCampaign(root, h0);
}
