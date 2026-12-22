# Session - 2026-12-22 - Run Quality

**Owner request:** try faster backing away with sprint + S turning to run, and fix everything that held movement back from AAA. Decision D72.

**Found**
- `SPRINT_PACE` and `JOG_PACE` were about half the clips' real speed, so legs ran twice too fast and planted feet slid at 75-100 % of the running speed. Jogging already showed the sprint clip alone.
- `locomotion_test` passed anyway: it scored the best sixth of the frames. It now takes the middle of all planted moments, for all seven fighters.
- Mixamo's `GS_Run` steps backwards; nobody had seen it, because the jog slot was never shown.

**Done**
- One clock for the run clips, true strides, leg length per model; footstep sounds follow the steps.
- `backpedal_speed` 4.2; sprint + back turns and runs (Water can skate off that way).
- `bend/run_stop`, `bend/turn_step_l/r`; starts begin on a push-off.
- `RunStyle`: Fire leans in, Water glides, Earth is broad and heavy, Air drifts upright, Lightning takes quick short steps, Shadow streams his arms behind, Steel is steady.

- Shadow's streaming arms went through his back when a cast crossed them in front. `PoseSmoother` pushed a hand behind the body forwards, straight into it; now it goes round the side, and faster (`CLEAR_SPEED` 14).
- `living_body_test` read the feet on a step in one frame of a bouncing idle; it now takes the lowest over a second, like its flat-ground check.

**Measured:** planted feet slide 2-6 % of the speed (backing away 11-13 %). `anim_audit` locomotion, Fire: POP 18 to 1, SNAP 33 to 5. All fighters: nothing under the floor; the only arm in a body is Shadow's hand in a Shadow Double cast on the run (1.8 cm, 3 frames).

**Not checked:** hand play, how the faster backing away changes balance (`pacing_sim` not run).

**Next:** owner plays it and tunes `RunStyle.STYLES` and `backpedal_speed` by feel.
