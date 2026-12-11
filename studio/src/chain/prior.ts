import { textOf } from "../core/ids";
import type { Pack, Scene } from "../ir/types";
import type { RtNode, RuntimePack } from "../runtime/types";

/**
 * What an earlier chapter already said, so the next one can say something else: every
 * player-visible line, the line each scene opens on, and each scene's beat shape. Read from the
 * runtime pack (the only form a hand-authored chapter has), so Studio output and hand-authored
 * packs compare the same way.
 */
export interface PriorChapter {
  pack_id: string;
  lines: string[];
  openers: string[];
  shapes: string[];
}

/** Hub menu kinds in a beat shape: branch decision, check, intimate beat, recruit, plain talk/leave. */
export type MenuKind = "B" | "C" | "N" | "R" | "M";

/**
 * A beat's shape: the order its hub menu offers kinds of play (runs of one kind collapsed), how many
 * fights follow, and whether it ends on a moral roll — e.g. `BCN M|f1|m`. Two beats with the same
 * shape play the same way whatever their words.
 */
export function shapeKey(menu: readonly MenuKind[], fights: number, moral: boolean): string {
  const runs = menu.filter((k, i) => i === 0 || menu[i - 1] !== k).join("");
  return `${runs}|f${fights}|${moral ? "m" : "-"}`;
}

/** Player-visible text with a leading check tag (「[说服·难度12] …」) removed. */
export function visibleLine(t: string): string {
  return t.replace(/^\s*[[【][^\]】]*[\]】]\s*/, "").trim();
}

const sceneOf = (id: string) => id.split("__")[0]!;

function runtimeShape(nodes: RtNode[], byId: Map<string, RtNode>): string {
  const hub = nodes.filter((n) => n.type !== "intimate").reduce<RtNode | undefined>((best, n) => ((n.choices?.length ?? 0) > (best?.choices?.length ?? 0) ? n : best), undefined);
  const menu: MenuKind[] = (hub?.choices ?? []).map((c) => {
    const to = c.next ? byId.get(c.next) : undefined;
    if (c.exclusive) return "B";
    if (c.check || to?.type === "check") return "C";
    if (to?.type === "intimate") return "N";
    if ([...(c.effects ?? []), ...(to?.effects ?? [])].some((e) => e.kind === "recruit")) return "R";
    return "M";
  });
  const fights = nodes.filter((n) => n.type === "combat").length;
  const moral = nodes.some((n) => n.type === "moral");
  return shapeKey(menu, fights, moral);
}

export function priorFromRuntime(pack: RuntimePack): PriorChapter {
  const byId = new Map(pack.nodes.map((n) => [n.id, n]));
  const scenes = new Map<string, RtNode[]>();
  for (const n of pack.nodes) (scenes.get(sceneOf(n.id)) ?? scenes.set(sceneOf(n.id), []).get(sceneOf(n.id))!).push(n);
  const lines: string[] = [];
  for (const n of pack.nodes) {
    if (n.text) lines.push(visibleLine(n.text));
    for (const c of n.choices ?? []) if (c.text) lines.push(visibleLine(c.text));
  }
  const openers = [...scenes.values()].map((ns) => visibleLine(ns.find((n) => n.text)?.text ?? "")).filter(Boolean);
  const shapes = [...scenes.values()].map((ns) => runtimeShape(ns, byId));
  return { pack_id: pack.manifest.id, lines: lines.filter(Boolean), openers, shapes };
}

/** The same shape for a Studio scene before it is compiled (see `runtimeShape`). */
export function irSceneShape(scene: Scene): string {
  const byId = new Map(scene.nodes.map((n) => [n.id, n]));
  const hub = scene.nodes.filter((n) => n.kind === "choice").reduce<Scene["nodes"][number] | undefined>((best, n) => ((n.choices?.length ?? 0) > (best?.choices?.length ?? 0) ? n : best), undefined);
  const menu: MenuKind[] = (hub?.choices ?? []).map((c) => {
    const to = c.goto?.node ? byId.get(c.goto.node) : undefined;
    if (c.effects?.some((e) => e.op === "branch")) return "B";
    if (c.check_id) return "C";
    if (to?.kind === "nsfw") return "N";
    if (to?.effects?.some((e) => e.op === "companion" && e.action === "join")) return "R";
    return "M";
  });
  return shapeKey(menu, scene.nodes.filter((n) => n.kind === "encounter").length, scene.nodes.some((n) => n.kind === "moral"));
}

/** Every earlier chapter folded into one corpus for the generators. */
export function mergePriors(priors: readonly PriorChapter[]): PriorChapter {
  return {
    pack_id: priors.map((p) => p.pack_id).join("+"),
    lines: priors.flatMap((p) => p.lines),
    openers: priors.flatMap((p) => p.openers),
    shapes: priors.flatMap((p) => p.shapes),
  };
}

/** The same profile for a Studio model (used by tests and the UI before export). */
export function priorFromPack(pack: Pack): Pick<PriorChapter, "shapes" | "openers"> {
  const lang = pack.manifest.language;
  return {
    shapes: pack.tables.scenes.map(irSceneShape),
    openers: pack.tables.scenes.map((s) => visibleLine(textOf(s.nodes.find((n) => n.id === s.entry)?.text ?? "", lang))).filter(Boolean),
  };
}
