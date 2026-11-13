# Elemental Arena

Godot 4.4 third-person elemental combat project. The current playable slice contains a capsule character controller and a primitive test arena; elemental abilities are not implemented yet.

## Project organization

- `scripts/actors`: character locomotion and actor-side capabilities.
- `scripts/abilities`: resource definitions, loadouts, and per-activation executors.
- `scripts/elements`: independent element kit data.
- `scripts/combat`: aim context, health, and shared damage entry point.
- `scenes/`: reusable actor, ability, arena, and UI scenes.
- `resources/`: authored element, ability, actor, and structure resources.
- `assets/`: imported art, animation, audio, and visual effects.

Player input and AI should call `AbilityController` and `CharacterMovement`; neither should own ability rules. Ability definitions provide shared tuning and an executor scene. Executors implement their own activation lifecycle and call shared combat or movement APIs as needed. Element definitions only group a character's independent ability kit and identity.

Movement abilities use `CharacterMovement` modes and requests. Terrain abilities should instantiate bounded wall or pillar scenes with collision rather than deforming arena geometry. Elemental combinations and networking are not part of this foundation.

## Play the prototype

Open this folder in Godot 4.4 and press **F5**. `scenes/arenas/test_arena.tscn` is configured as the main scene.

- **WASD:** move relative to the camera
- **Mouse:** rotate camera
- **Space:** jump
- **Shift:** sprint
- **Ctrl:** dodge/dash
- **Escape:** release the mouse; click the game window to capture it again
