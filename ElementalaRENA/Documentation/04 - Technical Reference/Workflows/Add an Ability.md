# Add an Ability
1. Definition class in `scripts/abilities/*_definition.gd` (reuse one if it fits).
2. Executor in `scripts/abilities/executors/<element>/` (`shared/` if several elements use it) + scene in `scenes/abilities/executors/`.
3. Resource `resources/abilities/<element>/<element>_<name>.tres` (the file name must start with the element: its icon is found by it; include the AI band).
4. Add to `resources/actors/<element>_loadout.tres`.
5. Icon → [[Ability Icons]]; online special cases → [[Networking Architecture]]; AI → [[AI Opponent]].
6. Extend a test → [[Testing Strategy]]. Background → [[Ability Architecture]].
