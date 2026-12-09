# Preview Screenshots
1. Temp scene `scenes/tests/_<name>_tmp.tscn` + script: load the duel or environment, disable the AI (`brain.active = false`), set `countdown_enabled = false`, place camera/fighters, wait, then `get_viewport().get_texture().get_image().save_png()` into `%TEMP%`.
2. Run **windowed** (headless renders nothing): `$GV --path . res://scenes/tests/_x_tmp.tscn --resolution 1280x720`.
3. Compose grids with Pillow; copy finals to `build/` (gitignored) to share.
4. Delete the temp scene and script before committing.
