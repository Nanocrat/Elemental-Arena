# Add an Element
1. `resources/elements/<id>.tres`, abilities ([[Add an Ability]]), `<id>_basic_combo.tres`, `resources/actors/<id>_loadout.tres`.
2. Register in `MatchSettings.ELEMENT_IDS/ELEMENT_NAMES/ELEMENT_COLORS` and `UiKit.ELEMENT_IDS/ELEMENT_COLORS`; emblem in `UiKit.draw_emblem`.
3. Models ([[Hero Models]]) → `element_models` on `player.tscn` and `ai_fighter.tscn`.
4. Clips ([[Bending Animations]]); input action `element_<id>`.
5. Tests (Lightning followed this path: `lightning_test`). See [[Elements]].
