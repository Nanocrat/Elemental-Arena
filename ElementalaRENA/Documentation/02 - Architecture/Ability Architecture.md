# Ability Architecture

- **AbilityDefinition** (`scripts/abilities/ability_definition.gd`, Resource): cooldown, damage, hit reaction, animation, sound, heat, `max_charges`, AI band (`ai_min_range`, `ai_max_range`, `ai_use_chance`, `ai_max_health_fraction`), `executor_scene`. Subclasses add fields (`DashStrikeDefinition`, `AreaBurstDefinition`, `GuardDefinition`, `UltimateDefinition`, `LightningDefinition`, …).
- **Executors** (`AbilityExecutor` subclasses, `scripts/abilities/executors/`; scenes in `scenes/abilities/`): one activation — start, hold/release, recast, finish.
- **AbilityController** (`scripts/abilities/ability_controller.gd`): slots `q e r f c rmb` + `x` (ultimate meter); cooldown rate bonuses (Fire heat, Overcharge), charges + recharge, recasts (Ball Lightning), heat/overheat; signals `ability_cast/ability_released/ability_recast/ultimate_cast/loadout_changed`.
- **Loadouts**: `resources/actors/<element>_loadout.tres`. Basic combos: `resources/abilities/<element>_basic_combo.tres` via `BasicAttackComboController`.

## Cancel rules (D69)
- `AbilityController.get_refusal(id)` says why a cast would fail (empty = it works).
- `AbilityExecutor.is_winding_up()`: true until the blow lands or leaves the hand. A new basic-attack executor must implement it, and `cancel()` must drop the blow.
- `BasicAttackComboController.cut_wind_up()` runs when the fighter dodges or starts another ability, on every machine. The combo resumes from the cut blow.
- `AbilityDefinition.urgent` marks escapes and guards: they cut in at once. Others wait up to 0.15 s for the blow (`PlayerInput`, players only).

Inventory → [[Resource Inventory]]. How-to → [[Add an Ability]]. Icons → [[Ability Icons]].

## Stances (forms, D56; unused since D57)
A slot can have more than one version: `AbilityDefinition.form` (empty = base). While `AbilityController.form` is set (Steel's Forged Blade used `&"sword"` until D57 removed it; no kit uses forms now), `get_ability(id)` returns that form's version if there is one, else the base. Each version keeps its own cooldown (key `id@form`), so a stance is a burst window. The HUD refreshes slots every frame, so icons follow the form automatically. Changing the loadout resets the form. See [[Steel Design]].

## Per-cast damage bonus (D65)
`AbilityExecutor.damage_scale` is set by the controller before `activate` (Steel's Temper: 1.4). An executor that should benefit multiplies its own damage by it; only Steel's do. `AbilityDefinition.sword_move` marks the moves that build Temper instead of spending it.
