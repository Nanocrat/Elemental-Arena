# Add an Arena
1. `scripts/arena/<name>/<name>_builder.gd` extending ArenaBuilder ([[Arena Architecture]]).
2. `scenes/arenas/<name>_environment.tscn` (WorldEnvironment, Sun, SkyFill, builder) + `duel_<name>.tscn` (Player z=+17, AIFighter z=-17, ArenaMatch).
3. **Append** to `MatchSettings.MAP_NAMES/MAP_SCENES` and `OnlineDuel.ENVIRONMENTS/SPAWNS`.
4. Hazards join `terrain_hazards` with `crosses()`; steps taller than ~0.3 m need hidden slope colliders; leave rail gaps where ramps arrive.
5. Write `<name>_test` (grounding, nav path, hazards, boundary) → [[Testing Strategy]]; screenshots → [[Preview Screenshots]].
