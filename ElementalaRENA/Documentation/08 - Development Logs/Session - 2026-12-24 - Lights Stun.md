# Session - 2026-12-24 - Lights Stun

## Objective
Owner: basic attacks should stun, with V (2 Flow) as the way out; no free escape from launches or a broken Balance; no parry fishing; Flow use and parries clear to the enemy.

## Changes Made
- **D95** → [[Combat Architecture]], [[Decision Log]].
- New tool `tools/balance/mash_duels.tscn`; `hud_capture -- --moments`.

## Problems Found and Fixed
- With the stun, Steel's slow swings never landed against someone mashing: his first swing and openers now go through a stun.
- Water's whip lights kept swinging through a stun.

## Tests Performed
See [[Testing Strategy]] → 2026-12-24 (D95).

## Unresolved Issues
- Not hand-played. In mash trades Air and Water come out ahead, Fire and Shadow behind.
- Open with the owner: should rolling up from a knockdown cost 1 Flow?
