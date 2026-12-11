/** Stable 53-bit string hash (cyrb53). Same input → same output on every platform. */
export function hashString(str: string, seed = 0): number {
  let h1 = 0xdeadbeef ^ seed;
  let h2 = 0x41c6ce57 ^ seed;
  for (let i = 0; i < str.length; i++) {
    const ch = str.charCodeAt(i);
    h1 = Math.imul(h1 ^ ch, 2654435761);
    h2 = Math.imul(h2 ^ ch, 1597334677);
  }
  h1 = Math.imul(h1 ^ (h1 >>> 16), 2246822507) ^ Math.imul(h2 ^ (h2 >>> 13), 3266489909);
  h2 = Math.imul(h2 ^ (h2 >>> 16), 2246822507) ^ Math.imul(h1 ^ (h1 >>> 13), 3266489909);
  return 4294967296 * (2097151 & h2) + (h1 >>> 0);
}

export function hashHex(str: string): string {
  return hashString(str).toString(16).padStart(14, "0");
}

/**
 * Deterministic PRNG (mulberry32). Generators never use Math.random: each slot gets
 * `root.fork(slotKey)`, so a slot's output depends only on (root seed, slot key, inputs),
 * not on how many other slots ran before it.
 */
export class Rng {
  private state: number;
  readonly seed: string;

  constructor(seed: string | number) {
    this.seed = String(seed);
    this.state = hashString(this.seed) >>> 0;
  }

  fork(label: string): Rng {
    return new Rng(`${this.seed}/${label}`);
  }

  next(): number {
    let t = (this.state = (this.state + 0x6d2b79f5) >>> 0);
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  }

  /** Integer in [min, max] inclusive. */
  int(min: number, max: number): number {
    return min + Math.floor(this.next() * (max - min + 1));
  }

  pick<T>(items: readonly T[]): T {
    if (items.length === 0) throw new Error("Rng.pick on empty list");
    return items[Math.floor(this.next() * items.length)] as T;
  }

  /** Pick n distinct items (or all if fewer). */
  sample<T>(items: readonly T[], n: number): T[] {
    return this.shuffle(items).slice(0, Math.min(n, items.length));
  }

  shuffle<T>(items: readonly T[]): T[] {
    const out = items.slice();
    for (let i = out.length - 1; i > 0; i--) {
      const j = Math.floor(this.next() * (i + 1));
      [out[i], out[j]] = [out[j] as T, out[i] as T];
    }
    return out;
  }

  chance(p: number): boolean {
    return this.next() < p;
  }

  /** Roll a dice expression like "2d6+1". */
  roll(expr: string): number {
    const m = /^(\d+)d(\d+)([+-]\d+)?$/.exec(expr);
    if (!m) return Number(expr);
    let total = Number(m[3] ?? 0);
    for (let i = 0; i < Number(m[1]); i++) total += this.int(1, Number(m[2]));
    return total;
  }
}
