# HUD and Menus

- `scripts/ui/match_hud.gd` (`MatchHud`): top-left player plate and mirrored top-right opponent plate (medallion + wrapping health bar — **placeholder look**), round + score diamonds top centre, bottom centre 3 ability slots / ultimate dial / 3 slots with painted icons, ultimate banner, messages. API used by `ArenaMatch`: `setup`, `set_score`, `message`, `sub_message`, `fade`. **Uncommitted at audit time.**
- `scripts/ui/ui_kit.gd`: theme, fonts, colours, emblems, glyphs, `icon_for()` (loads `assets/ui/icons/<ability>.png`).
- `scripts/ui/main_menu.gd`: title, character select (kit list with icons), match options, online lobby, settings.
- Status: verified by screenshots only (no automated UI test). Known layout bug → [[Known Bugs]].
