# Combat Architecture

- **DamageService** (`scripts/combat/damage_service.gd`, static): `apply_damage` (element `damage_taken`, `damage_taken_bonus` meta, ultimate charge both ways), `resolve_hit` (knockback, knockup, stun, knockdown, freeze, hit feel), `can_damage` (teams; no self/friendly hits), Fire burn and Lightning static on hit. Online routing via `Network.route_hit` → [[Networking Architecture]].
- **HealthComponent**: health, `team_id`, signals `health_changed/damaged/depleted`; `is_damage_blocked()` on online clients.
- **StatusEffects** (child created on demand): burn ticks, freeze (ice block), slow, static stacks; host broadcasts online. Visuals: `scripts/vfx/status_indicator.gd`, `scripts/vfx/heat_aura.gd`.
- **Spatial pieces**: `CombatQuery`, `ElementalProjectile` (swept, single hit), `ElementalHazard` (lingering ground effects), `Cyclone`, `StoneWall`, `IceTrack`, `GrassFire` (spreads on `flammable_terrain`), map hazards like `LavaZone` → [[Arena Architecture]].
- **GameFeel** autoload: `slow_motion()` (knockouts only), `shake()`, `screen_flash()`, `ultimate_moment()`, `on_hit()`. **No hitstop** (D40).
- **ElementFx** (`scripts/vfx/element_fx.gd`): shared CAST / WIND-UP / IMPACT / MARK / ULTIMATE tiers for every element (D40).

Verified by: `duel_ai_test`, `elemental_abilities_test`, `lightning_test`, `movement_rework_test`, `ultimate_test`.
