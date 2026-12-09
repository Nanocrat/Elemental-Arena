# Ability Architecture

- **AbilityDefinition** (`scripts/abilities/ability_definition.gd`, Resource): cooldown, damage, hit reaction, animation, sound, heat, `max_charges`, AI band (`ai_min_range`, `ai_max_range`, `ai_use_chance`, `ai_max_health_fraction`), `executor_scene`. Subclasses add fields (`DashStrikeDefinition`, `AreaBurstDefinition`, `GuardDefinition`, `UltimateDefinition`, `LightningDefinition`, …).
- **Executors** (`AbilityExecutor` subclasses, `scripts/abilities/executors/`; scenes in `scenes/abilities/`): one activation — start, hold/release, recast, finish.
- **AbilityController** (`scripts/abilities/ability_controller.gd`): slots `q e r f c rmb` + `x` (ultimate meter); cooldown rate bonuses (Fire heat, Overcharge), charges + recharge, recasts (Ball Lightning), heat/overheat; signals `ability_cast/ability_released/ability_recast/ultimate_cast/loadout_changed`.
- **Loadouts**: `resources/actors/<element>_loadout.tres`. Basic combos: `resources/abilities/<element>_basic_combo.tres` via `BasicAttackComboController`.

Inventory → [[Resource Inventory]]. How-to → [[Add an Ability]]. Icons → [[Ability Icons]].
