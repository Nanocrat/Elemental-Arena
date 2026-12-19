# Ability Architecture

- **AbilityDefinition** (`scripts/abilities/ability_definition.gd`, Resource): cooldown, damage, hit reaction, animation, sound, heat, `max_charges`, AI band (`ai_min_range`, `ai_max_range`, `ai_use_chance`, `ai_max_health_fraction`), `executor_scene`. Subclasses add fields (`DashStrikeDefinition`, `AreaBurstDefinition`, `GuardDefinition`, `UltimateDefinition`, `LightningDefinition`, …).
- **Executors** (`AbilityExecutor` subclasses, `scripts/abilities/executors/`; scenes in `scenes/abilities/`): one activation — start, hold/release, recast, finish.
- **AbilityController** (`scripts/abilities/ability_controller.gd`): slots `q e r f c rmb` + `x` (ultimate meter); cooldown rate bonuses (Fire heat, Overcharge), charges + recharge, recasts (Ball Lightning), heat/overheat; signals `ability_cast/ability_released/ability_recast/ultimate_cast/loadout_changed`.
- **Loadouts**: `resources/actors/<element>_loadout.tres`. Basic combos: `resources/abilities/<element>_basic_combo.tres` via `BasicAttackComboController`.

Inventory → [[Resource Inventory]]. How-to → [[Add an Ability]]. Icons → [[Ability Icons]].

## Stances (forms, D56; unused since D57)
A slot can have more than one version: `AbilityDefinition.form` (empty = base). While `AbilityController.form` is set (Steel's Forged Blade used `&"sword"` until D57 removed it; no kit uses forms now), `get_ability(id)` returns that form's version if there is one, else the base. Each version keeps its own cooldown (key `id@form`), so a stance is a burst window. The HUD refreshes slots every frame, so icons follow the form automatically. Changing the loadout resets the form. See [[Steel Design]].

## Charges back on landing (D57)
`AbilityDefinition.refill_on_landing`: the controller refills every charge of that ability when the fighter lands (Steel's Grapple, so swings chain in the air).
