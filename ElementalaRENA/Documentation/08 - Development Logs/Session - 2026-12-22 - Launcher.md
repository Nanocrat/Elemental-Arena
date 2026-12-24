# Session - 2026-12-22 - Launcher

## Objective
Friends download updates directly instead of getting a zip (owner request). Design: `Documentation/10 - Plans and Specs/plans/2026-12-22-launcher.md`, D66.

## Changes Made
- `tools/launcher/`: C# launcher (`Updater.cs` rules, `Launcher.cs` window), background from our fighter art, packer, tests.
- `tools/publish_update.sh`: build, number, pack, upload (`--dry-run` skips the upload).
- `NetworkManager`: version compared before joining; the join panel says why it refused. The main menu shows the real version instead of the fixed "v0.8".
- `HOW_TO_PLAY_ONLINE.txt`: update through the launcher.

## Tests Performed
See [[Testing Strategy]] → Latest run.

## Unresolved Issues
- Version 1 published the same day (the tested build); installing it from GitHub checked with the launcher.
- Not tried on another PC. The exe is unsigned, so SmartScreen may warn on first start.
