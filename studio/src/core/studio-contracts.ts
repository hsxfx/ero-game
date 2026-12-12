import { arcBoardFromPack, buildArcBoard, type ArcBoard } from "./arcs";
import { attachStorybook, buildStorybook, storybookFromPack, type StorybookBook } from "./storybook";
import type { BeatSheet } from "../analyzer/types";
import type { Pack } from "../ir/types";

/** Sidecars the runtime ignores and sibling workers consume (arc board, storybook). */
export interface StudioContracts {
  arcs: ArcBoard;
  storybook: StorybookBook;
}

export function attachStudioContracts(pack: Pack, sheet?: BeatSheet): StudioContracts {
  const arcs = sheet ? buildArcBoard(sheet) : arcBoardFromPack(pack);
  const storybook = sheet ? buildStorybook(sheet) : storybookFromPack(pack);
  attachStorybook(pack, storybook);
  pack.studio = { arcs, storybook };
  return { arcs, storybook };
}
