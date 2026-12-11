# House rules (not SRD)

ero-game layers these on SRD 5.1. All are data-driven by the pack, and each one has an entry in the in-game wiki marked "house rule".

## Charm and stamina

- **Charm** (0+): every 20 Charm adds +1 to all Charisma checks, max +3. It does not apply to attacks or saves.
- **Stamina** (default 10/10): spent by intimate-scene options and some story actions. At 0 the character is *Spent*: disadvantage on Strength, Dexterity and Constitution checks. A long rest restores it.

## Intimate scenes

Node `type: "intimate"`, part of the main flow with no toggle. The validator requires:

- `consent: true`, at least 2 `participants`, all of them adult characters (age 18+, never monsters)
- play-style `tags` (e.g. `playful`, `game`, `power_play`, `corruption`), counted per run in `flags._intimacy_tags` so the Studio can measure variety
- at least one numeric effect somewhere: stamina cost, charm/stat changes, modifiers, affinity, reputation or alignment
- real choice: at least two choices, each with a `role`:
  - `accept`: take part (at least one required);
  - `refuse`: decline (at least one required). It is always available (no `requires`), never depends on a roll, costs no stamina, and its `next` must not lead into an intimate node, even through forced single-path nodes. Refusing never skips into a sex scene;
  - `alternate`: a non-sexual option such as talking, cuddling or business (at least one required).

Options may cost `stamina_cost` (the PC pays it, and so does any participating companion), may call for a check, and may branch on the moral die. `afterglow` effects and the play-style tag tally apply after any option except a refusal, since a refused scene didn't happen. Affinity of 10+ with a partner gives advantage on checks in that scene.

## Morality

- **Alignment axes** `good_evil` and `law_chaos`, each from -100 to 100. At ±25 or beyond, the SRD alignment name shifts (e.g. Neutral Evil). Path label: heroic (≥50), decent, pragmatic, ruthless, villainous (≤-50).
- **Reputation** per pack faction, from -100 to 100. Tiers: Hated (below -60), Distrusted (below -20), Neutral, Trusted (20+), Revered (60+). Every 20 points is ±1 on Charisma checks with that faction's members (max ±3).
- **NPC `values`** (e.g. `{"good_evil": 1}`): (alignment × value) / 50 summed over axes, as a ±2 Charisma bonus. This is how a good NPC cools toward an evil PC, and how an evil NPC warms to one.
- **Mutually exclusive branches:** choices that share an `exclusive` group. Picking one records `exclusive[group] = choice id` and hides or locks the others for the rest of the run. Requirements `exclusive_open` and `exclusive_is` let later content branch on it.
- **Conditional effects:** `{"kind": "if", "requires": [...], "then": [...], "else": [...]}`, e.g. a lawful companion leaves if she watched you rob the tavern.

Heroic, grey and villainous routes are all fully playable, including their adult content. Every participant is a consenting adult on every route.

## Classes and tendency

Class and tendency are coupled: each class has common skills plus distinct good-track and evil-track skills; tendency is good at good_evil >= +10, evil at <= -10, neutral between. Clerics refuse evil, warlocks refuse good. Learned skills are permanent across class changes, multiclassing and alignment swings. Details: [`class-system.md`](class-system.md).

## Moral die (locked mechanic)

Rolled alongside the d20 of a check (`check.moral`), or alone on a choice (`choice.moral` / `moral_branches`) or a `type: "moral"` node.

```
moral total = signed die + alignment/25 + lean + "moral" modifiers + companion pull
```

| Term | Rule |
| --- | --- |
| Signed die | Pack `moral_die` (default `1d6`), mapped around 0. A d6 gives -2, -1, 0, 0, +1, +2 |
| Alignment | Value on the configured `axis` / 25, truncated toward 0 (-4..+4) |
| Lean | `moral.lean` on the choice: the player's stated intent (e.g. "Spare her" +2) |
| Modifiers | Modifier keys `moral` / `moral.<axis>` (e.g. a corruption afterglow −1) |
| Companion pull | Each party companion with affinity 5+ whose `values` has the axis adds ±1 by its sign (cap ±2) |

The total is looked up in a band table: inline `moral.table`, a named table in manifest `moral_tables`, or the default (≤-3 evil, -2..+2 grey, ≥+3 heroic). The d20 still decides success or failure; the branch decides **how** it plays out. Branch outcomes live in `moral_branches: {heroic, grey, evil}` inside the success/failure outcome (or on the choice), and apply after the base outcome. A branch's `next` overrides the base `next`; a missing branch falls back to `grey`, then to the base outcome alone.

## Companion modes

| Mode | In combat | On the map |
| --- | --- | --- |
| follow | Focus-fires the PC's last target; heals allies under the role's threshold (healer 50%, support 35%, others 25%) | Trails behind the PC |
| attack | Picks targets by role (below) and spends slots on damage; heals only downed allies (healers: under 25%) | Ranges ahead toward hostile hotspots |
| defend | Guards the PC (Protection reaction: disadvantage on the first attack against the PC each round); heals the PC under 50%; strikes whoever hit the PC | Sticks at the PC's side |

### Combat roles

Each companion plays a role inside its mode. The role is the character's `combat_role` (`tank` / `damage` / `control` / `support`; `dps`, `striker`, `controller` and `healer` are accepted too), else its class (fighter, paladin, barbarian → tank; rogue, ranger, monk, warlock, sorcerer → damage; wizard → control; bard → support; cleric, druid → healer), else its stat block. A support with ally heals plays as a healer.

| Role | Behaviour |
| --- | --- |
| tank | Hits whoever is hurting the most wounded ally, else the biggest threat it is engaged with |
| damage | Takes a secure kill (the most dangerous foe one hit drops), else the weakest foe; spends slots when it has two or more |
| control | Opens with a concentration condition (Hold Person) on the biggest threat |
| support | Casts its buff, and uses Help on the PC when its own attack is weak |
| healer | Heals early and keeps its last slot for healing |

All companions:

- Use self-only heals (Second Wind) at half HP and never on someone else. Without a heal feature they pour a healing potion from the shared inventory into a downed ally, or one under 25% (not in attack mode, which saves potions for downed allies).
- Never start a second concentration spell over a running one.
- Take opportunity attacks with their reaction, and don't provoke them: an engaged companion keeps hitting the foes it is engaged with instead of walking to a new melee target.
- At 25% HP or less (and not the last one standing) they Disengage and step back, keep shooting from range, or Dodge.

### Soft failure and the 死战令

- When the encounter has a surrender rule, companions steer damage onto the surrender foe (attack mode, or when the PC has no target), and a companion's killing blow on that foe is pulled to leave it at 1 HP, so the fight ends in surrender rather than a slaughter.
- When the PC is down and dying, nobody in the party can heal them, the fight is being lost (expected rounds to win > rounds to lose) and the surrender foe is not one round from giving up, a companion **yields** for the party; the scene takes `on_yield`.
- A PC on an evil track (good/evil ≤ −25) gets the **死战令** toggle in the combat panel: companions then never retreat, yield or pull blows. The order is a run flag (`_order_last_stand`) and is ignored while the PC is not on an evil track.

## Defeat

A lost story fight is never a game over: the party comes to with 1 HP and the pack's `on_defeat` branch plays. After a won fight, downed allies are stabilized at 1 HP.

## Check crits

SRD 5.1 gives natural 20s and 1s no special effect on ability checks. Packs may opt in per check with `on_crit_success` / `on_crit_failure`. A natural 20 that also meets the DC uses the crit success outcome, and a natural 1 that also misses uses the crit failure outcome. The roll itself is never changed: a natural 20 that misses the DC is still a failure. Saving throws and contests use the same rule; group and passive checks have no crits.

## Defeat, yielding and death

Only PC death is game over. Under SRD 5.1 that means three failed death saves, or damage that drops the PC to 0 HP with at least their hit point maximum left over. The scene ends with reason `game_over`, nothing autosaves, and the player can load the last autosave. Everything else is a soft outcome, and the story continues:

- **Defeat** (the whole party is down, the PC still alive): downed members come to at 1 HP. The PC, plus anyone who was down, gets *Injured*: −1 to checks and attacks until a long rest, via the `injury` effect. Set `on_defeat.injury: false` to skip it. The scene then takes `on_defeat`, where packs express capture (`next`), reputation, a companion leaving (`dismiss`), lost gold or locked branches (`exclusive`, flags).
- **Yield**: a combat action available on any player turn. The scene takes `on_yield`, or falls back to `on_defeat`, with no injury.
- Both set a flag, `defeated:<encounter>` or `yielded:<encounter>`, so later content can branch on the loss.
- **Failed checks** route to `on_failure`. They never end the game.
- **Damage effects outside combat** are never lethal: the target is left at 1 HP.

A combat node without `on_defeat` gets a validator warning, because losing would then only injure the party and return to the map.
