# Networking Architecture

ENet 1v1 (port 7777, one client).
- **Network** autoload (`scripts/net/network_manager.gd`): host/join/leave, lobby (peer → element), `start_match`, round-ready handshake, rematch votes, `route_hit()`.
- **NetworkFighterSync** ("NetSync" under each fighter): the owner streams position/yaw/velocity/flags/heat (30 Hz) and mirrors casts, releases, recasts, dodges, skids and element changes; other peers run a smoothed puppet. The host owns health, statuses and ultimate meter; knockback is forwarded to the owner.
- **Hit authority**: the attacker's machine decides hits; clients report to the host (`_report_hit`, light sanity checks); the host applies and broadcasts health.
- **OnlineDuel** (`scripts/net/online_duel.gd`): `ENVIRONMENTS` + `SPAWNS` per map index — keep aligned with `MatchSettings.MAP_SCENES`.

Verified by: `tools/run_online_test.sh` (two headless processes; uses map index 1 = Stone Arena).
