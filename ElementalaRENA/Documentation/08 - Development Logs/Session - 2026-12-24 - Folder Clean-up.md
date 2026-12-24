# Session - 2026-12-24 - Folder Clean-up

## Objective
Owner: "fix the project folder structure. It has way too many files and it's difficult to navigate."

## Changes Made
- Four top-level folders moved into `references/`: `Concept Art` to `concept_art`, `ElementalArena_Texture_StarterPack` to `texture_starter_pack`, `Models` to `meshy_models`, `previews` to `previews`. Mentions in the notes, skills and Python tools follow.
- `build/`: old preview folders, pictures and backups moved to `build/old/`. Nothing deleted; `build/old/moved_2026-12-24.json` lists every move.
- The portrait tool that lived in `build/` is now `tools/fighter_portrait/`.
- Folder guide in `README.md`.

- Second part, after the effects session finished: `resources/abilities/`, `assets/ui/icons/` and `scripts/abilities/executors/` have one folder per element (`shared/` for executors several elements use), `scripts/arena/` one per map plus `shared/` and `older_maps/`, and `docs/superpowers/` became `Documentation/10 - Plans and Specs/`. File names did not change. 722 files moved, 296 files had their paths rewritten.
- To undo: `build/old/sorted_2026-12-24.json` lists every move and `build/old/backups/before_folder_sort_2026-12-24.tgz` holds every touched file as it was.

## Not Moved
`resources/vfx/materials/` (248 files): the effect tools write there by file name, and nobody browses it by hand. `assets/audio/sfx/` and `generated/`: `Sfx` reads each folder flat.
`tools/balance/balance_duels.gd` does not load: its inner class `Duelist` clashes with `scripts/combat/duelist.gd`. Older than this work.

## Tests Performed
See [[Testing Strategy]], latest run.
