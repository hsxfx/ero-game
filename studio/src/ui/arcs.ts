import { ARCS_SCHEMA, buildArcBoard, type ArcBoard, type CharacterArc } from "../core/arcs";
import { buildStorybook } from "../core/storybook";
import { ensureWrapBeat } from "../core/wrap";
import type { BeatSheet } from "../analyzer/types";
import { L } from "../i18n/messages";
import { h } from "./dom";

const hue = (id: string): number => {
  let n = 0;
  for (let i = 0; i < id.length; i++) n = (n * 33 + id.charCodeAt(i)) >>> 0;
  return n % 360;
};

const kindLabel = (kind: string): string => {
  switch (kind) {
    case "intro": return L("开场", "intro");
    case "hook": return L("钩子", "hook");
    case "twist": return L("转折", "twist");
    case "recruit": return L("招募", "recruit");
    case "side": return L("支线", "side");
    case "climax": return L("高潮", "climax");
    case "resolution": return L("收尾", "resolution");
    case "romance": return L("感情", "romance");
    case "companion": return L("同伴", "companion");
    case "npc": return L("人物", "npc");
    case "meet": return L("初遇", "meet");
    case "party": return L("入队", "party");
    case "wrap": return L("收束", "wrap");
    default: return kind;
  }
};

export interface BoardColumn {
  beat_id: string;
  title: string;
  kind: string;
  wrap: boolean;
  crossing: boolean;
  subjects: string[];
}

export interface BoardCell {
  beat_id: string;
  hit: boolean;
  lead: boolean;
  cross: boolean;
  wrap: boolean;
}

export interface BoardRow {
  arc: CharacterArc;
  cells: BoardCell[];
}

export interface ArcBoardView {
  board: ArcBoard;
  columns: BoardColumn[];
  rows: BoardRow[];
}

/** Same wrap injection the pack pipeline uses, then `_studio/arcs.json` (`ero-studio.arcs/1`). */
export function layoutArcBoard(sheet: BeatSheet, sidecar?: ArcBoard): ArcBoardView {
  const viewSheet = ensureWrapBeat(sheet);
  const board = sidecar?.schema === ARCS_SCHEMA ? sidecar : buildArcBoard(viewSheet);
  const crossByBeat = new Map(board.crossings.map((c) => [c.beat_id, c.subjects]));
  const wrapId = viewSheet.beats.find((b) => b.wrap)?.id;
  const columns: BoardColumn[] = [...viewSheet.beats]
    .sort((a, b) => a.order - b.order)
    .map((b) => ({
      beat_id: b.id,
      title: b.title,
      kind: b.kind,
      wrap: b.wrap === true || b.id === wrapId,
      crossing: (crossByBeat.get(b.id)?.length ?? 0) >= 2,
      subjects: crossByBeat.get(b.id) ?? [],
    }));
  const rows: BoardRow[] = board.arcs.map((arc) => {
    const byBeat = new Map(arc.beats.map((x) => [x.beat_id, x]));
    return {
      arc,
      cells: columns.map((col) => {
        const hit = byBeat.get(col.beat_id);
        return {
          beat_id: col.beat_id,
          hit: !!hit,
          lead: hit?.role === "lead",
          cross: !!hit && col.crossing,
          wrap: !!hit && col.wrap,
        };
      }),
    };
  });
  return { board, columns, rows };
}

export function parseArcsSidecar(raw: string | undefined): ArcBoard | undefined {
  if (!raw) return undefined;
  try {
    const parsed = JSON.parse(raw) as ArcBoard;
    return parsed?.schema === ARCS_SCHEMA ? parsed : undefined;
  } catch {
    return undefined;
  }
}

/** Swimlane: beats across, character arcs down. Crossings and overlaps come from `_studio/arcs.json`. */
export function renderArcBoard(sheet: BeatSheet, onSelect: (beatId: string) => void, sidecar?: ArcBoard): HTMLElement {
  const { board, columns, rows } = layoutArcBoard(sheet, sidecar);
  if (!columns.length) {
    return h("div", { class: "empty" }, L("分析大纲后即可看到角色支线。", "Analyze an outline to see character arcs."));
  }
  const grid = h("div", {
    class: "arc-board",
    style: `grid-template-columns: 9.5em repeat(${columns.length}, minmax(4.6em, 1fr))`,
    role: "table",
    "aria-label": L("角色支线", "Character arcs"),
  });
  grid.append(h("div", { class: "arc-corner", role: "columnheader" }, L("支线", "Arc")));
  for (const col of columns) {
    grid.append(h("button", {
      class: `arc-colhead${col.wrap ? " wrap" : ""}${col.crossing ? " cross" : ""}`,
      title: `${col.title} · ${kindLabel(col.kind)}${col.wrap ? L(" · 收束", " · wrap") : ""}${col.crossing ? L(" · 交叉", " · crossing") : ""}`,
      onclick: () => onSelect(col.beat_id),
    }, col.title));
  }
  for (const row of rows) {
    const color = `hsl(${hue(row.arc.id)} 52% 62%)`;
    grid.append(h("div", {
      class: "arc-label",
      title: `${row.arc.name} (${row.arc.subject})`,
      style: `--arc:${color}`,
    },
      h("span", { class: "arc-swatch" }),
      h("span", {}, row.arc.name),
      h("span", { class: "pill kind" }, kindLabel(row.arc.kind)),
    ));
    for (const cell of row.cells) {
      const col = columns.find((c) => c.beat_id === cell.beat_id)!;
      grid.append(h("button", {
        class: `arc-cell${cell.hit ? " hit" : ""}${cell.cross ? " cross" : ""}${cell.wrap ? " wrap" : ""}`,
        style: cell.hit ? `--arc:${color}` : "",
        disabled: !cell.hit,
        title: cell.hit
          ? `${row.arc.name} · ${col.title}${cell.cross ? L("（交叉）", " (crossing)") : ""}${cell.wrap ? L("（收束）", " (wrap)") : ""}`
          : col.title,
        onclick: () => onSelect(cell.beat_id),
      }, cell.cross ? "✕" : cell.wrap && cell.hit ? "◆" : cell.lead ? "●" : cell.hit ? "○" : ""));
    }
  }

  const nameOf = (subject: string) => board.arcs.find((a) => a.subject === subject)?.name ?? subject;
  const legend = h("div", { class: "arc-legend" },
    h("span", {}, L(`${board.arcs.length} 条角色支线`, `${board.arcs.length} character arc(s)`)),
    board.crossings.length ? h("span", { class: "pill" }, L(`${board.crossings.length} 处交叉`, `${board.crossings.length} crossing(s)`)) : null,
    board.overlaps.length ? h("span", { class: "pill" }, L(`${board.overlaps.length} 处重叠`, `${board.overlaps.length} overlap(s)`)) : null,
    columns.some((c) => c.wrap) ? h("span", { class: "pill kind" }, L("收束", "wrap"), " ", columns.find((c) => c.wrap)?.title ?? "") : null,
  );
  const overlaps = board.overlaps.length
    ? h("ul", { class: "arc-overlaps" }, ...board.overlaps.map((o) => h("li", {},
      L(`${nameOf(o.a)} 与 ${nameOf(o.b)} 重叠：${o.beat_ids.map((id) => columns.find((c) => c.beat_id === id)?.title ?? id).join("、")}（${o.share}）`,
        `${nameOf(o.a)} overlaps ${nameOf(o.b)}: ${o.beat_ids.map((id) => columns.find((c) => c.beat_id === id)?.title ?? id).join(", ")} (${o.share})`),
    )))
    : h("p", { class: "hint" }, L("没有角色支线交叉或重叠。", "No character-arc crossings or overlaps."));

  const book = buildStorybook(ensureWrapBeat(sheet));
  const story = book.entries.length
    ? h("details", { class: "arc-storybook" },
      h("summary", { class: "hint" }, L("故事书阶段（主角视角）", "Storybook stages (protagonist POV)")),
      h("ul", {}, ...book.entries.map((ch) => h("li", {},
        h("strong", {}, ch.name),
        " ",
        h("span", { class: "hint" }, ch.intros.map((s) => kindLabel(s.stage)).join(" · ")),
        h("div", { class: "hint" }, ch.intros[0]?.text ?? ""),
      ))),
    )
    : null;

  return h("div", { class: "arc-board-wrap" },
    h("p", { class: "hint" }, L("横轴是节拍，纵轴是角色支线。同一列上的多条支线是交叉；重叠列在下方。◆ 为本章收束。", "Beats run across, character arcs down. Several filled cells in one column are a crossing; overlaps are listed below. ◆ is the chapter wrap.")),
    h("p", { class: "hint" }, h("code", {}, "_studio/arcs.json"), " ", L("与生成内容包同一份契约。", "is the same contract the generated pack writes.")),
    legend,
    h("div", { class: "arc-scroll" }, grid),
    overlaps,
    story,
  );
}
