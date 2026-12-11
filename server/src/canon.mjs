// Byte-exact port of the checksum normalization in runtime/scripts/save/save_manager.gd:
// Godot 4.3 `JSON.stringify(JSON.parse_string(JSON.stringify(data)), "", true)`, i.e. compact,
// keys sorted by code point, every number parsed by Godot's strtod and printed as a Godot float.
// Payloads must be parsed with parseGodotJson so numbers carry Godot's (lossy) parse.
import { createHash } from "node:crypto";

const MAX_DECIMALS = 32;
const POWERS_OF_10 = [10, 100, 1e4, 1e8, 1e16, 1e32, 1e64, 1e128, 1e256];

// Port of built_in_strtod (core/string/ustring.cpp, Tcl heritage): at most 18 mantissa digits,
// leading zeros included, scaled by a product of binary powers of ten.
export function godotStrtod(src) {
  const m = /^(-|\+)?(\d*)(?:\.(\d*))?(?:[eE]([+-]?\d+))?$/.exec(src);
  if (!m) return Number(src);
  const neg = m[1] === "-";
  const intPart = m[2];
  const fracPart = m[3] ?? "";
  let digits = intPart + fracPart;
  const decPt = intPart.length;
  let mantSize = digits.length;
  let fracExp;
  if (mantSize > 18) {
    fracExp = decPt - 18;
    mantSize = 18;
  } else {
    fracExp = decPt - mantSize;
  }
  if (mantSize === 0) return neg ? -0 : 0;
  digits = digits.slice(0, mantSize);
  let frac1 = 0;
  let i = 0;
  for (; mantSize - i > 9; i++) frac1 = 10 * frac1 + (digits.charCodeAt(i) - 48);
  let frac2 = 0;
  for (; i < mantSize; i++) frac2 = 10 * frac2 + (digits.charCodeAt(i) - 48);
  let fraction = 1.0e9 * frac1 + frac2;
  let exp = m[4] ? fracExp + parseInt(m[4], 10) : fracExp;
  const expNeg = exp < 0;
  exp = Math.min(Math.abs(exp), 511);
  let dblExp = 1.0;
  for (let d = 0; exp !== 0; exp >>= 1, d++) if (exp & 1) dblExp *= POWERS_OF_10[d];
  fraction = expNeg ? fraction / dblExp : fraction * dblExp;
  return neg ? -fraction : fraction;
}

// Needs JSON.parse source text access (Node 22+); without it numbers would keep V8's exact parse.
export const HAS_SOURCE_TEXT = JSON.parse("1", (_k, v, ctx) => ctx?.source === "1") === true;

export function parseGodotJson(text) {
  return JSON.parse(text, (_k, v, ctx) => (typeof v === "number" && ctx?.source !== undefined ? godotStrtod(ctx.source) : v));
}

// JSON::_stringify calls String::num(x, 14 - floor(log10(x))). For x <= 0 that log10 is NaN or
// -inf, the int cast is INT_MIN and the decimals wrap negative, so String::num falls back to its
// own default: 14 decimals, minus floor(log10(|x|)) above 10. Decimals cap at 32; a negative
// count means "%lf" (6). printf output then loses trailing zeros and the dot.
export function godotNumber(x) {
  if (Number.isNaN(x)) return "nan";
  if (!Number.isFinite(x)) return x > 0 ? "inf" : "-inf";
  const neg = x < 0 || Object.is(x, -0);
  const abs = Math.abs(x);
  let dec;
  if (x > 0) dec = 14 - Math.floor(Math.log10(x));
  else dec = abs > 10 ? 14 - Math.floor(Math.log10(abs)) : 14;
  if (dec > MAX_DECIMALS) dec = MAX_DECIMALS;
  if (dec < 0) dec = 6;
  if (x === 0) return neg ? "-0" : "0";
  let s = fixed(Math.abs(x), dec);
  if (s.includes(".")) s = s.replace(/0+$/, "").replace(/\.$/, "");
  return (neg ? "-" : "") + s;
}

// Exact "%.<dec>f" of a positive double, round-half-even on the exact binary value (glibc).
function fixed(x, dec) {
  const view = new DataView(new ArrayBuffer(8));
  view.setFloat64(0, x);
  const bits = view.getBigUint64(0);
  const expBits = Number((bits >> 52n) & 0x7ffn);
  let mant = bits & ((1n << 52n) - 1n);
  let exp;
  if (expBits === 0) {
    exp = -1074;
  } else {
    mant |= 1n << 52n;
    exp = expBits - 1075;
  }
  let scaled = mant * 10n ** BigInt(dec);
  if (exp >= 0) {
    scaled <<= BigInt(exp);
  } else {
    const k = BigInt(-exp);
    const q = scaled >> k;
    const r = scaled - (q << k);
    const half = 1n << (k - 1n);
    scaled = r > half || (r === half && (q & 1n) === 1n) ? q + 1n : q;
  }
  let digits = scaled.toString();
  if (dec === 0) return digits;
  digits = digits.padStart(dec + 1, "0");
  return digits.slice(0, -dec) + "." + digits.slice(-dec);
}

const ESCAPES = { '"': '\\"', "\\": "\\\\", "\b": "\\b", "\f": "\\f", "\n": "\\n", "\r": "\\r", "\t": "\\t" };

export function godotString(s) {
  return '"' + s.replace(/["\\\b\f\n\r\t]/g, (c) => ESCAPES[c]) + '"';
}

function byCodePoint(a, b) {
  const x = Array.from(a);
  const y = Array.from(b);
  for (let i = 0; i < Math.min(x.length, y.length); i++) {
    const d = x[i].codePointAt(0) - y[i].codePointAt(0);
    if (d !== 0) return d;
  }
  return x.length - y.length;
}

export function canonical(v) {
  if (v === null || v === undefined) return "null";
  if (typeof v === "boolean") return v ? "true" : "false";
  if (typeof v === "number") return godotNumber(v);
  if (typeof v === "string") return godotString(v);
  if (Array.isArray(v)) return "[" + v.map(canonical).join(",") + "]";
  const keys = Object.keys(v).sort(byCodePoint);
  return "{" + keys.map((k) => godotString(k) + ":" + canonical(v[k])).join(",") + "}";
}

export function checksum(data) {
  return createHash("sha256").update(canonical(data), "utf8").digest("hex");
}
