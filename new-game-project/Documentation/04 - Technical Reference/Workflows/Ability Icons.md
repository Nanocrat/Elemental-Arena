# Ability Icons
`python tools/generate_ability_icons.py` → `assets/ui/icons/<ability>.png` (256 px). One painter function per ability, **named exactly like the ability resource**. Layers: `main` (gradient), `accent` (element colour), `cut` (holes in main); finished with ink outline, gloss, shade, glow. Pure Pillow code. Loaded by `UiKit.icon_for()`. Check a contact sheet before use.
