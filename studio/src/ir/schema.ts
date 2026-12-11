import Ajv2020 from "ajv/dist/2020.js";
import type { ErrorObject, ValidateFunction } from "ajv";
import common from "./schema/common.schema.json";
import manifest from "./schema/manifest.schema.json";
import beats from "./schema/beats.schema.json";
import locations from "./schema/locations.schema.json";
import npcs from "./schema/npcs.schema.json";
import companions from "./schema/companions.schema.json";
import bestiary from "./schema/bestiary.schema.json";
import checks from "./schema/checks.schema.json";
import encounters from "./schema/encounters.schema.json";
import flags from "./schema/flags.schema.json";
import relationships from "./schema/relationships.schema.json";
import nsfwBeats from "./schema/nsfw_beats.schema.json";
import artSlots from "../../../packs/schema/art-slots.schema.json";
import scenes from "./schema/scenes.schema.json";
import branches from "./schema/branches.schema.json";
import type { TableName } from "./types";

const BASE = "https://ero-game.local/studio-ir/";
/** Art slots are validated with the shared contract in packs/schema/, never a Studio copy. */
const ART_ID = (artSlots as { $id: string }).$id;
const refFor = (table: TableName) => (table === "art_slots" ? ART_ID : `${BASE}${table}.schema.json`);

export const SCHEMAS = {
  common, manifest, beats, locations, npcs, companions, bestiary, checks,
  encounters, flags, relationships, nsfw_beats: nsfwBeats, art_slots: artSlots, scenes, branches,
} as const;

/** Item definition name inside each table schema's $defs. */
export const ITEM_DEF: Record<TableName, string> = {
  beats: "beat",
  locations: "location",
  npcs: "npc",
  companions: "companion",
  bestiary: "creature",
  checks: "check",
  encounters: "encounter",
  flags: "flag",
  relationships: "relationship",
  nsfw_beats: "nsfw_beat",
  art_slots: "slot",
  scenes: "scene",
  branches: "branch",
};

type AjvCtor = new (opts: object) => {
  addSchema(s: object): unknown;
  getSchema(ref: string): ValidateFunction | undefined;
};

let ajvInstance: InstanceType<AjvCtor> | undefined;

function ajv(): InstanceType<AjvCtor> {
  if (ajvInstance) return ajvInstance;
  const Ctor = ((Ajv2020 as unknown as { default?: AjvCtor }).default ?? Ajv2020) as unknown as AjvCtor;
  const a = new Ctor({ allErrors: true, strict: false });
  for (const s of Object.values(SCHEMAS)) a.addSchema(s as object);
  ajvInstance = a;
  return a;
}

function fn(ref: string): ValidateFunction {
  const v = ajv().getSchema(ref);
  if (!v) throw new Error(`schema not found: ${ref}`);
  return v;
}

export interface SchemaError {
  path: string;
  message: string;
}

function fmt(errors: ErrorObject[] | null | undefined, prefix: string): SchemaError[] {
  if (!errors) return [];
  // oneOf failures produce one error per branch; keep the most specific ones.
  const filtered = errors.filter((e) => e.keyword !== "oneOf" && e.keyword !== "if");
  const list = filtered.length ? filtered : errors;
  const seen = new Set<string>();
  const out: SchemaError[] = [];
  for (const e of list) {
    const path = `${prefix}${e.instancePath}`;
    const extra = e.keyword === "additionalProperties" ? ` (${(e.params as { additionalProperty: string }).additionalProperty})`
      : e.keyword === "enum" ? ` (${(e.params as { allowedValues: unknown[] }).allowedValues.join("|")})`
      : e.keyword === "const" ? ` (${JSON.stringify((e.params as { allowedValue: unknown }).allowedValue)})` : "";
    const key = `${path}|${e.message}${extra}`;
    if (seen.has(key)) continue;
    seen.add(key);
    out.push({ path, message: `${e.message ?? e.keyword}${extra}` });
  }
  return out;
}

export function validateManifest(m: unknown): SchemaError[] {
  const v = fn(`${BASE}manifest.schema.json`);
  return v(m) ? [] : fmt(v.errors, "manifest");
}

/** Validate a whole table file (`{ table, items }`). */
export function validateTableFile(table: TableName, file: unknown): SchemaError[] {
  const v = fn(refFor(table));
  return v(file) ? [] : fmt(v.errors, table);
}

/** Validate a single row against its table's item definition. */
export function validateRecord(table: TableName, record: unknown): SchemaError[] {
  const v = fn(`${refFor(table)}#/$defs/${ITEM_DEF[table]}`);
  return v(record) ? [] : fmt(v.errors, `${table}[${(record as { id?: string })?.id ?? "?"}]`);
}
