# Technical Debt

- `README.md` is outdated (4 elements, 2 maps, says no networking).
- Element colours defined twice with different values: `MatchSettings.ELEMENT_COLORS` and `UiKit.ELEMENT_COLORS`.
- `ValleyBuilder` duplicates heightfield/navigation code now in `ArenaBuilder`.
- Stone Arena is legacy, but the online test depends on its index (D7 in [[Decision Log]]).
- Chain Lightning (`resources/abilities/lightning_chain.tres` + executor) is in no loadout (kept for possible multi-player modes).
- `assets/animations/Wall_Parkour/` and `wall_parkour_*_preview` scenes are only used by previews.
- `scenes/arenas/test_arena.tscn` training room isn't reachable from menus.
- `character_movement.gd` and `player_animation_controller.gd` are ~1k lines each.
- No automated HUD/menu tests; visual tests are manual.
- Export templates not installed (D8).
