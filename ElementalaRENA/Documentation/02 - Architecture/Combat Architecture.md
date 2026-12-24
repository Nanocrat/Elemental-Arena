# Combat Architecture

- **DamageService** (`scripts/combat/damage_service.gd`, static): `apply_damage` (element `damage_taken`, `damage_taken_bonus` meta, ultimate charge both ways), `resolve_hit` (knockback, knockup, stun, knockdown, freeze, hit feel), `can_damage` (teams; no self/friendly hits), Fire burn and Lightning static on hit. Online routing via `Network.route_hit` → [[Networking Architecture]].
- **HealthComponent**: health, `team_id`, signals `health_changed/damaged/depleted`; `is_damage_blocked()` on online clients.
- **StatusEffects** (child created on demand): burn ticks, freeze (ice block), slow, static stacks; host broadcasts online. Visuals: `scripts/vfx/status_indicator.gd`, `scripts/vfx/heat_aura.gd`.
- **Spatial pieces**: `CombatQuery`, `ElementalProjectile` (swept, single hit), `ElementalHazard` (lingering ground effects), `Cyclone`, `StoneWall`, `IceTrack`, `GrassFire` (spreads on `flammable_terrain`), map hazards like `LavaZone` → [[Arena Architecture]].
- **GameFeel** autoload: `slow_motion()` (knockouts only), `shake()`, `screen_flash()`, `ultimate_moment()`, `on_hit()`. **No hitstop** (D40).
- **ElementFx** (`scripts/vfx/element_fx.gd`): shared CAST / WIND-UP / IMPACT / MARK / ULTIMATE tiers for every element (D40).

Verified by: `duel_ai_test`, `elemental_abilities_test`, `lightning_test`, `movement_rework_test`, `ultimate_test`.

## The duel layer (D88, 2026-12-23)
`Duelist` (`scripts/combat/duelist.gd`), one node per fighter, made on demand with `Duelist.of(body)`. Numbers are its constants. Players and bots call the same methods.
| Part | Input | What it does |
|---|---|---|
| **Catch** | V / mouse side / LT (`press_catch`) | Open 0.26 s, then 0.26 s of recovery. A caught melee blow throws the attacker back (0.55 s) and costs them 34 Balance; a caught shot stays in the hand up to 2 s and the next left click throws it back at 1.3x (10-46 damage) |
| **Heavies** | Hold left click; tap then hold = launcher; hold in the air = slam | `DuelStrikeDefinition` + `duel_strike_executor.gd`; 重 warns of it. The ground heavy can't be caught, only dodged |
| **Balance** | (automatic) | 100, strained by heavy blows and catches, returns 16/s after 1.6 s. Empty: 崩, 1.9 s open, then 4 s immune |
| **Final Stroke** | Left click on a broken enemy within 4.6 m | The element's own finisher; the world turns to ink (`ink_world.gdshader`) |
| **Chase** | Jump after a launch, within 0.9 s and 14 m | Meets the launched enemy in the air |
| **Stillness** | Dodge a blow at the last moment (0.34 s) | Stillness for 2.4 s: the next blow does 1.4x, the attacker is slowed, +1 Flow |
| **Flow** | (earned) | 3 strokes, from catches, Stillness, finishers and varied moves. 1 overdraws an ability on cooldown, 2 break free of a combo |

The five blows per element come from `resources/duel/<element>_moveset.tres` (`DuelMoveset`). Online: `Duelist` state travels in the net flags; strain, stagger and "float" go through `NetworkFighterSync`; the caught fighter's own machine decides the catch.

## Guard, parry, passives, feel (D91, 2026-12-23)
- **Guard** (`Duelist.press_guard / raise_guard / release_guard`): V held. 20 % of a blow gets through (55 % of an uncatchable one), strain ×1.5 / ×3, 80° to either side, walking at 0.42. White-hot Steel goes through.
- **Parry** replaces the Catch of the table above: same 0.26 s window, but the blow is reflected at once (`_reflect`, 75 %, 5 to 32 damage) and shots are thrown straight back (`BasicAttackComboController.throw_back`).
- **Passives**: one `ElementPassive` node per fighter (`scripts/combat/passives/`), chosen by `ElementDefinition.passive_id`. `DamageService` asks it (`dealing`, `taking`, `dealt`), `Duelist.note_hit` tells it (`struck`), abilities spend it (`spend`, `brace`), the HUD draws `gauge()`. State travels in `Duelist.pack()`.
- **Feel**: `HitFeel` (`scripts/combat/hit_feel.gd`) weighs every landed blow: the attacker's bite, the victim's held pose and recoil, a camera shove and zoom, layered impact sounds that climb through a string. Only poses freeze.
- **Aim up close**: `AutoAim.find_blow_target`. Toe to toe, the spot under the crosshair can lie far to the side of the enemy; heavies and lights then swung past someone squarely in front. They now fall back on whoever stands in front within 3.2 m.

## Tactics and the air (D93, 2026-12-23)
- **Commit, link, fumble** (`AbilityController`, `PlayerInput`): an ability refuses others (`&"committed"`) until it lands or its body is done. A press within `LINK_MEMORY` (0.22 s) of that moment flows on; much earlier it fumbles, shown on the reticle.
- **Holds lose worth** (`Duelist.HOLD_WORTH`): the second hold of a combo keeps 75 %, then 45, 15, 0. Comes on top of `wear_out`.
- **Air**: launchers throw higher; Jump after one (`chase`) dashes to them; near a launched enemy the lights become `air_string` (three techniques in each `<element>_basic_combo.tres`; `BasicAttackComboController.is_air_fight`). The third spikes.
- **Stillness** now all but stops the attacker (`CharacterMovement.be_stilled`, pace 0.08, 1.15 s, at most every 4 s, ends on any hit; `NET_STILLED` online). The next left click is the element's `answer` (`<element>_moveset.tres`).
- **Recovery**: rolling up from the ground, 20 s cooldown (`get_wakeup_cooldown`). The air recovery is gone (D95).
- Tests: `air_combat_test`, `signature_test`.

## Lights stun (D95, 2026-12-24)
- `auto_hitstun_seconds` (with a small `auto_knockback`, which the stun needs) on each `<element>_light_*.tres`. `Duelist.wear_out(..., light)` counts light stun apart: it wears out over about one string, below 0.1 s it is nothing, and it counts only half against abilities and never as a hold. Clients send `light` with the hit (`NetworkFighterSync._report_hit`).
- A stun cuts a light still winding up (`BasicAttackComboController.advance_time`); `unbreakable` ones (Steel's first swing, rush and dodge attack) go through.
- `CharacterMovement.dodge` and `jump` refuse while stunned or launched. Only `Duelist.break_free` gets out; it also calls `forget_combo`, on every machine.
- Guard: `GUARD_COOLDOWN` and `CATCH_COOLDOWN` 2 s, cleared by a parry that works. The prompt counts it down while the key is held.
- `DuelMarks.announce` puts parries and Flow spent into words; `InkPlate` shows an enemy's Flow and burns the strokes they spend.
- Tests: `duel_test`, `kit_test`, `guard_passive_test`. Trades: `tools/balance/mash_duels.tscn` (`--nostun` for before).

## Combos wear out (D90)
`Duelist.wear_out` is asked once per blow in `DamageService`. After 25 damage in one unbroken hold, each blow does less (down to 30 %), and after about 1.7 s of stun the victim can't be held any longer. It resets 0.9 s after they are back in control. Without it the new kits could kill in about 5 s. Constants are at the top of `duelist.gd`. Tested in `duel_test`.

## Movement per element (D90)
Each element dodges with its own step. Jumping out of a dodge gives a long jump that keeps the dodge's speed; running at a low wall vaults it (also thin walls). `movement_rework_test`.
