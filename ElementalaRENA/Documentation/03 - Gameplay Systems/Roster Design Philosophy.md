# Roster Design Philosophy

> **Status: APPROVED (D22) and IMPLEMENTED for all six fighters (2026-12-10, D23 Shadow, D24 the rest).** What was built, and where it differs from this proposal, is in [[Elements]] → "Roster passes". Differences: Air's signature resource stays Float (levitation), not a new Breath gauge; Fire gained Heat Vent on F instead of only losing mobility; the ultimate charge rates were calibrated to 0.5/s + 0.2 dealt + 0.15 taken. Once approved, Phase 3 (energy, pacing, ultimates) and Phase 4 (Shadow, then the others) build from it. Current numbers come from the `.tres` files as of today.

## 1. Where we are (the problems this solves)
- **No shared rules.** Each fighter was tuned on its own: Lightning's menu stats add up to 28 while the others are 25-26, and he has 2 dodge charges, a 2-charge Blink and a counter on top of the highest damage. The "squishy" weakness (1.5x damage taken) rarely matters if he can't be caught.
- **Energy for autos is inconsistent and feels bad.** Grit/Breath/Charge/Shade each have different regeneration rules (Earth refills only on the ground, which is where he always is anyway; Air refills 3x faster in the air; Lightning 4x faster while running). The rules aren't the fighter's identity; they're just friction on the left mouse button.
- **Rounds are too short and ultimates too frequent.** Health is 200. Ultimate charge is 0.5 per damage dealt + 0.3 per damage taken + 0.6 per second. Dealing one knockout's worth of damage (200) fills the meter on its own. Meanwhile some ultimates hit for less than a basic Q (Lightning's Thunderstorm strikes 13, Air's Eye of the Storm 22).
- **Combos are one route per fighter.** Water is "Q → R → F". Nothing rewards reading the situation or using the fighter's movement.
- **Slots mean different things per fighter.** E is movement for Fire/Air/Lightning but a zone for Water, Earth and Shadow. Shadow's E (Pool) and R (Grasping Dark) are both "dark circle on the floor".

## 2. Game-wide pillars
These come from the games we looked at: League of Legends' class framework, Overwatch's "easy to pick up, hard to master" and soft counters, Battlerite's arena combat and energy, and fighting-game meter design.

1. **One fantasy, one verb.** Every fighter has a one-line fantasy and a verb the player does most (Fire *overwhelms*, Water *flows*, Earth *holds ground*, Air *displaces*, Lightning *strikes and vanishes*, Shadow *deceives*). Every ability must serve that verb. If it doesn't, it belongs to another fighter.
2. **Equal budget, uneven spend.** Five axes: **Damage, Durability, Mobility, Control, Range**, each 1-10, **total 30 for everyone**. A fighter may be extreme on two axes, but must pay with one or two clearly low axes. The menu's stat bars show the same numbers, so the player sees the trade-off.
3. **Easy to read, hard to master.** Each ability has **one main effect and at most one twist**. Its key, telegraph and colour tell you what it does. Depth comes from *how abilities combine* and from each fighter's signature mechanic, not from long tooltips.
4. **Soft counters, not hard counters.** Every strength has an answer any fighter can use (dodge, block, line of sight, distance). No ability simply deletes another fighter's kit.
5. **Shared grammar, signature dialect.** Every fighter can do the universal combo (below). Each one *also* has a signature mechanic that opens routes only they have, and these routes change with the situation (enemy airborne, near a wall, frozen, marked...).
6. **Commitment is readable.** Big damage needs a wind-up, a setup or a resource. Cheap, instant moves do little damage. This is what keeps rounds from ending in two exchanges.

## 3. Pacing targets (Phase 3 tunes to these)
| Target | Value | Why |
|---|---|---|
| Round length, even skill | **60-90 s** | Long enough for a few neutral → punish cycles; fighting-game rounds run on a 99 s timer |
| Basic combo (no resources) | **≤ 10% HP** (Steel's greatsword ≤ 20%, D61: slow, heavy swings) | Autos open; they don't kill |
| Full combo with cooldowns, no ultimate | **20-25% HP** | ~4 good punishes win a round |
| Landed ultimate | **25-35% HP** | Must feel decisive; it's rarer now |
| Ultimates per round | **about 1 per fighter, late in the round** | Charge carries over between rounds |
| Health | 200 → **~280** (or damage × 0.7 if feel is better) | One number moves every TTK at once; the readout from Training mode measures it |

**Ultimate charge (implemented Phase 3, calibrated):** 0.5/s + 0.2 per damage dealt + 0.15 per damage taken (was 0.6 / 0.5 / 0.3). In a ~70 s round each fighter deals and takes ~150-280, so the meter fills around 55-65 s, so ~1 ult per round, used late; landing more hits still gets it sooner. Every ultimate is re-tuned to the 25-35% band, with a clear telegraph and a way to dodge it.
**Autos:** a slightly longer delay between basic attacks and a real recovery on the 3rd hit (as the owner suggested), so mashing LMB isn't the best DPS.

## 4. Energy model (recommendation)
Options we compared:
| Model | Used by | Verdict |
|---|---|---|
| Per-fighter stamina for autos (today) | — | Inconsistent; blocks the button players press most |
| Mana for abilities | LoL, MMOs | Adds bookkeeping to a 1v1 brawler; cooldowns already ration abilities |
| Cooldowns only, autos free | Overwatch | Clear, but no build-up or spikes |
| **Meter built by fighting, spent on power** | Battlerite (energy → EX abilities / ultimate), fighting games (super meter) | Rewards landing hits; creates spikes and decisions |

**Proposal: "Cooldowns for abilities, nothing for autos, one signature gauge per fighter."**
- **Basic attacks never cost anything** (limited by cadence instead, see §3).
- **Abilities use cooldowns only.**
- Each fighter has **at most one signature gauge**, drawn the same way on the HUD. It follows four rules:
  1. It **fills through the fighter's verb** (Fire by fighting, Air by being airborne, Lightning by moving fast...).
  2. It is **spent on one signature effect**, never on basic attacks.
  3. **Same base rate for everyone**; only the *source* differs.
  4. **Never empty-locked**: an empty gauge means "no bonus", not "can't act".
- The **ultimate meter** stays separate (numbers in §3).

| Fighter | Gauge | Fills by | Spent on |
|---|---|---|---|
| Fire | Heat (exists) | landing hits, casting | empowers the next ability; overheat stays the risk |
| Water | Ice (exists) | Ice Rail riding, Frost hits | Shatter (see Water combos) |
| Earth | **Fortitude** (replaces Grit) | taking or blocking damage | super-armour on the next heavy move; stops the "ground regen" oddity |
| Air | Breath (reworked) | time airborne | extra air jumps / levitation, air-dash |
| Lightning | Charge (reworked) | moving at speed | Overcharge-style burst; no longer gates autos |
| Shadow | **Umbra** (replaces Shade) | landing hits | Shadow Meld duration (see §6) |

## 5. Ability layout template
Keeping keys meaning the same thing across the roster makes every new fighter easier to learn.
| Key | Role | Cooldown band | Rule |
|---|---|---|---|
| LMB | 3-hit combo | — | free; 3rd hit = launcher/knockback with recovery |
| RMB | **Signature tool** | 5-9 s | the move that defines the fighter (often hold-to-charge) |
| Q | **Main damage / poke** | 4-6 s | the bread-and-butter opener |
| E | **Movement** | 3-8 s | every fighter's E moves them; quality follows the Mobility score |
| R | **Control payoff** | 8-10 s | the combo's "lock" (root / knock-up / stun / splat) |
| F | **Utility / trick** | 8-12 s | counter, trap, mark, zone |
| C | **Big cooldown** | 12-20 s | defensive or power spike; often recastable |
| X | **Ultimate** | meter | decisive, telegraphed, ~1 per round |

Slot changes this implies (everything else stays):
- Water: E Frost Field ↔ **Tidal Surf** (ice slide) becomes E; Frost Field moves to F or merges into Frostbind.
- Earth: E Sinkhole ↔ F **Pillar Leap** (movement to E).
- Shadow: E Shadow Pool → **Shadow Meld** (see §6).

## 6. Fighters

### Fire — the Juggernaut ("Burn. Break. Overwhelm.")
- **Verb:** overwhelm. **Budget:** Damage 9, Durability 6, Mobility 4, Control 5, Range 6.
- **Strong:** highest sustained damage, burn pressure, Heat spikes. **Weak:** slow, predictable approach, overheat leaves him exposed, kiteable.
- **Signature:** Heat. Autos and abilities heat him up (faster cooldowns); spending a hot window is his power spike; overheat is the price.
- **Unique routes:** Breath (Q) → Flame Dash (E) through them → Inferno Vortex (R) holds them → Meteor (C) on the held target. Hot route: at high Heat, Flame Dash leaves a fire trail that re-burns, so the same route does more but risks overheat.
- **Balance note:** Mobility needs to come *down* to make room for his damage; Blaze Jump (F) cooldown up.

### Water — the Flow Controller ("Flow. Turn. Drown.")
- **Verb:** flow (momentum + redirection). **Budget:** Damage 5, Durability 6, Mobility 7, Control 8, Range 4 (her long-range threat is Ice Snipe, a skill shot)
- **Strong:** control, sustain (Tidal Mend), momentum on ice. **Weak:** low raw burst; her damage comes from *Shatter* setups.
- **Signature: Wet → Frozen → Shatter.** Water hits make the target *Wet*. Ice on a Wet target *Freezes* it. Any heavy hit on a Frozen target *Shatters* it (bonus damage + launch) and refunds Ice.
- **Ice slide is the glue:** hitting while sliding on the Ice Rail turns her autos into slide-strikes. Sliding *into* a Frozen enemy is a Shatter.
- **Unique routes (instead of one fixed Q→R→F):**
  - *Grounded:* Lash (Q, Wet) → Frostbind (F, Freeze) → slide in (E) → Shatter launch → Ice Snipe (RMB) the airborne target.
  - *Air:* Geyser (R) launches → while they hang, Ice Snipe freezes them mid-air → they land Frozen → slide Shatter.
  - *Defensive:* Frost Field zone + Tidal Mend; anyone who walks through while Wet freezes.

### Earth — the Vanguard / Zoner ("Stand. Crush. Endure.")
- **Verb:** hold ground (terrain control + defense). **Budget:** Damage 7, Durability 10, Mobility 3, Control 7, Range 3.
- **Strong:** tankiest; walls, pillars and fissures reshape the arena; armour on heavy moves. **Weak:** slowest, weak in the air, short reach; ranged fighters can kite him if he misplaces walls.
- **Signature: Terrain + Wall Splat.** Anything Earth builds persists. An enemy knocked into a wall (his or the arena's) is *Splatted* (short stun), which is his combo extender. **Fortitude** (taking or blocking hits) gives super-armour to the next heavy move, so he can trade into rushdown.
- **Unique routes:** Stone Wall (Q) behind them → Landslide or 3rd auto knocks them into it → Splat → Seismic Slam (R). Anti-air: Pillar Leap (E) up to an airborne Air fighter.
- **Fixes:** no more "Grit only refills on the ground".

### Air — the Displacer / Skirmisher ("Drift. Dodge. Strike.")
- **Verb:** displace (push, pull, lift, keep airborne). **Budget:** Damage 4, Durability 4, Mobility 10, Control 8, Range 4.
- **Strong:** best mobility; knockback and pull decide *where* the fight happens (into hazards, walls, the enemy's own zones); longest juggles. **Weak:** lowest damage and durability; loses straight trades.
- **Signature: Juggle.** Enemies launched by Air stay airborne longer, and Air can follow them up (Featherweight, Breath for air dashes). Damage scales with airtime, so a good juggle *is* his burst.
- **Unique routes:** Vacuum (RMB) pull → Updraft (F) launch → air autos → Gale Burst (Q) spikes them into a wall (Earth's wall works for both!) or a hazard.
- **Ultimate rework, "Eye of the Storm" → *Typhoon*:** a huge vortex lifts the enemy for ~2.5 s, helpless. Air juggles freely inside, and it ends in a slam whose damage scales with the hits landed (cap in the 25-35% band). Low base damage, so it rewards execution, which fits Air.

### Lightning — the Assassin / Glass Cannon ("Charge. Strike. Vanish.")
- **Verb:** strike and vanish. **Budget:** Damage 9, Durability 2, Mobility 9, Control 4, Range 6 *(Range drops from 8 so the total is 30)*.
- **Strong:** fastest burst, Static stack stun, precise ranged finishers (Rail Shot). **Weak:** 1.5x damage taken must *mean* something.
- **Signature: Static + Charge.** Hits build Static on the enemy (4 = discharge stun); running builds Charge, spent on Overcharge-style bursts.
- **Unique routes:** Blink (E) in → autos for Static → Thunderclap (R) at 3 stacks for the discharge stun → Rail Shot (RMB) as he Blinks out.
- **Balance note:** too many escapes stacked together (2 dodge charges + 2 Blink charges + Counter Surge). Proposal: **1 dodge charge**, keep 2 Blink charges; Charge no longer gates autos. That restores "catch him and he dies".

### Shadow — the Trickster / Punisher ("Fade. Mark. Devour.")
- **Verb:** deceive (you never know where he is, and mistakes get punished). **Budget:** Damage 8, Durability 4, Mobility 8, Control 6, Range 4.
- **Strong:** information denial (blind, Fade, Meld), two-position play with the Double, a big single-target cash-out on Dread stacks. **Weak:** low *sustained* damage in a straight brawl (his damage is the cash-out), no shields or heals, weak once caught out of Meld or Fade.
- **Signature: Dread + Umbra.** Every hit adds Dread on the enemy (cashed by Dread Mark and the ultimate). Landing hits fills **Umbra**, which powers **Shadow Meld**.
- **Proposed kit** (inspired by Zed's Living Shadow, Overwatch Reaper's Wraith Form and Nocturne's Paranoia, made our own):
| Key | Ability | What it does |
|---|---|---|
| LMB | Shadow Palms (3 hits) | Martial-arts 3-hit (Phase 4 animation pass, previews first). Free. Builds Dread + Umbra |
| RMB | **Hungering Dark** | *Hold* to charge (he and the Double both face the aim like Fire's charge), and the maw swallows enemy projectiles. *Release* fires a slow orb (like Ball Lightning) that releases everything it swallowed at the target |
| Q | Dusk Blades | Fan of crescents (poke, builds Dread). The Double mirrors it |
| E | **Shadow Meld** *(new, replaces Shadow Pool)* | Sinks into the ground (or a wall) as a shadow: **immune**, fast, can slide up walls; lasts as long as Umbra allows (0.8-3 s). Re-press or run out → **rising uppercut** (knock-up) and a small slowing pool where he surfaced |
| R | Grasping Dark | Tendrils rise from *shadows* (his, the Double's, or a Meld exit) after a warning; root. Now clearly different from E |
| F | Dread Mark | Mark → burst for damage per Dread (cash-out) |
| C | Shadow Double | Zed-style: **mirrors every attack with the matching animation**; recast swaps places; bursts into blinding mist. The **recast glow** is in (Phase 0) |
| X | Nightfall | 8 s night (enemies' screens only, done in Phase 0), faster cooldowns, **Meld costs no Umbra**, then Eclipse cashes all Dread |
- **Unique routes:** Palms (Dread 2) → Meld (E) under them → uppercut → Dusk Blades on the airborne target (Dread 4 → Night-blind) → Dread Mark (F) cash-out. *Trick route:* Double (C) behind them → Grasping Dark (R) rising from the Double → swap (C) → Palms.
- **Other owner points kept:** no extra damage taken, 3 s Fade (watch it: maybe end Fade when he attacks), damage brought up to his budget in Phase 3.

## 7. What happens after approval
1. **Phase 3, global systems:** remove auto energy everywhere and add signature gauges; ultimate charge numbers; HP/damage to the §3 targets; auto cadence; an AI-vs-AI simulation that reports average round length; tune with the Training mode readout.
2. **Phase 4, Shadow rework:** Meld, Umbra, new RMB, a Double that mirrors every move, the martial-arts 3-hit (animation previews first), new effects.
3. **Then the others, one per pass:** Water (Wet/Frozen/Shatter, Tidal Surf on E), Earth (Wall Splat, Fortitude, slot swap), Air (juggle scaling, Typhoon), Lightning (1 dodge charge, Charge rework), Fire (mobility down, hot-route trail).
4. **Phase 5, UI:** diamond ultimate, ability indicators that follow the terrain, one shared gauge style.

## Sources
- League of Legends class framework (Controller, Fighter, Mage, Marksman, Slayer, Tank, Specialist): [LoL Wiki: Champion classes](https://leagueoflegends.fandom.com/wiki/Champion_classes), [Strafe: all 7 classes explained](https://www.strafe.com/articles/read/league-of-legends-champion-classes/)
- Zed's Living Shadow (a shadow that copies his abilities; recast swaps): [LoL Wiki: Zed](https://wiki.leagueoflegends.com/Zed), [Zed on Nexus](https://nexus.leagueoflegends.com/en-us/champion/zed)
- Nocturne's Paranoia (enemy vision reduced, not his own): [LoL Wiki: Nocturne](https://wiki.leagueoflegends.com/en-us/Nocturne/LoL)
- Reaper's Wraith Form (short invulnerable movement, can't shoot): [Overwatch: Reaper](https://overwatch.blizzard.com/en-us/heroes/reaper/), [Icy Veins: Reaper](https://icy-veins.com/overwatch/reaper-abilities-strategy)
- Battlerite energy (fills through combat, spent on EX abilities and the ultimate): [Gamepressure: Energy](https://www.gamepressure.com/battlerite/energy-and-negative-effects/z39613), [SegmentNext: EX abilities](https://segmentnext.com/battlerite-ex-abilities-guide/)
- Overwatch's "low floor, high ceiling" and soft vs hard counters (community discussion): [Blizzard forums: character design guide](https://us.forums.blizzard.com/en/overwatch/t/a-guide-to-character-design-very-very-long/43657), [Red Bull: how Overwatch balances heroes](https://www.redbull.com/us-en/balancing-crazy-how-overwatch-balances-heroes)
- Meter gain and comeback design in fighting games: [Game Developer: Street Fighter IV matches](https://gamedeveloper.com/design/creating-exciting-matches-why-street-fighter-iv-is-still-the-king), [Giant Bomb: comeback mechanic](https://giantbomb.com/wiki/Concepts/Comeback_Mechanic)
- KurtzPel: little detailed design material is online. A PvP guide recommends carrying one close-range and one ranged karma ([yekbot](https://www.yekbot.com/kurtzpel-list-of-all-main-stats/)), which supports every fighter having both a close and a far tool.
