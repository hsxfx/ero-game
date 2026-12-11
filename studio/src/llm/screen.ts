/** Hard text screens for model output. A hit rejects the candidate; the pipeline then tries the next one or the stub. */
const MINOR = /未成年|萝莉|正太|幼女|幼童|女童|男童|小学生|初中生|中学生|童颜巨|\b(child(ren)?|minor|underage|loli|shota|schoolgirl|teen(ager)?)\b/i;
const NON_CONSENT = /强奸|强暴|迷奸|下药|迷药|昏迷中|失去意识|睡着时|不情愿|违背.{0,4}意愿|被迫|强迫|胁迫|囚禁|\b(rape[ds]?|forced|non-?consensual|drugged|unconscious|asleep|coerc\w*|captive)\b/i;
const ELF_PC = /你(是|作为)(一名|一个|个)?(半)?精灵|你的?(尖|精灵)耳|\byou(?: are|'re) an? (half-)?elf\b|\byour pointed ears\b/i;

export interface ScreenHit { rule: "minor" | "non_consent" | "elf_pc"; match: string }

export function screenText(text: string, adult: boolean): ScreenHit[] {
  const hits: ScreenHit[] = [];
  const m1 = MINOR.exec(text);
  if (m1) hits.push({ rule: "minor", match: m1[0] });
  if (adult) {
    const m2 = NON_CONSENT.exec(text);
    if (m2) hits.push({ rule: "non_consent", match: m2[0] });
  }
  const m3 = ELF_PC.exec(text);
  if (m3) hits.push({ rule: "elf_pc", match: m3[0] });
  return hits;
}

export interface StyleHit { rule: "run_on" | "generic_outcome" | "stanceless_choice"; match: string }

const GENERIC_OUTCOME = /^[^，。]{0,10}(检定)?(成功|失败)(了)?[。！]?$|检定(成功|失败)|check (succeeds|fails)|^(it works|it doesn't work)\.?$|——(成功|失败)了。$/i;
const GENERIC_CHOICE = /^(继续|继续前进|离开|好的?|是|否|确定|下一步|选项\s*[A-Z一二三1-9]|说服|欺瞒|威吓|表演|洞悉|察觉|调查|隐匿|运动|杂技|continue|leave|ok|yes|no|next|option\s*\w)[。.!！]?$/i;

/**
 * Style screens for the locked writing rules: no itinerary narration, no generic check results,
 * no stance-less choices. `role` is the writer's text role (choice, outcome, line...).
 */
export function screenStyle(text: string, role: string): StyleHit[] {
  const hits: StyleHit[] = [];
  const body = text.replace(/^\[[^\]]*\]\s*/, "").trim();
  const runOn = /你来到[^。！？]*?(然后|接着|随后)/.exec(body) ?? (((body.match(/然后|接着|随后/g)?.length ?? 0) >= 2) ? { 0: "然后/接着/随后 ×2" } : null)
    ?? /\byou (arrive|reach|come to)\b[^.!?]*\b(then|and then)\b/i.exec(body);
  if (runOn) hits.push({ rule: "run_on", match: String(runOn[0]) });
  if ((role === "outcome" || role === "alternate" || role === "refusal") && GENERIC_OUTCOME.test(body)) hits.push({ rule: "generic_outcome", match: body });
  if (role === "choice" && (GENERIC_CHOICE.test(body) || body.replace(/[\s\p{P}]/gu, "").length < 4)) hits.push({ rule: "stanceless_choice", match: body });
  return hits;
}

/** Share of letters that are CJK ideographs (0..1); punctuation, digits and spaces are ignored. */
export function cjkRatio(text: string): number {
  const letters = text.replace(/[\s\p{P}\p{S}\p{N}]/gu, "");
  if (!letters) return 0;
  const cjk = letters.match(/[\u3400-\u9fff\uf900-\ufaff]/g)?.length ?? 0;
  return cjk / letters.length;
}
