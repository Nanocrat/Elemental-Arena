# Stillness fight HUD: design

_2026-12-22. The owner picked the "Stillness" direction and confirmed one fighter per element. Mockups: https://claude.ai/artifact/LF1WBBhA2kY23TM96XJduV. Copies of the fight screens, their source and the element marks: `references/ui/stillness/`. First stage of the UI overhaul; menus follow in later stages._

## Intent
A near-empty fight screen painted in ink: one brush stroke per health bar, one pigment per fighter, plain words. It must stay readable over every map, scale past seven fighters, and tell the player what they cannot see.

## Keeps
- Owner's layout: health on top (you left, enemies right), 3 abilities / ultimate / 3 at bottom centre. No single rival in free-for-all and teams (D43).
- Everything the current HUD tells the player: cooldown seconds, recast, charges, dodge / recover, element gauge with overheat, damage trail, stage and round counts, blind darkness, control hints for the first 10 s.
- `MatchHud`'s public API, so `ArenaMatch` keeps working.

## Look
- Ink `#14171a`, paper `#fdfefd`, seal red `#b3202a` (warnings only), cooldown wash `#aeb8b8`.
- Pigments: fire `#e8391b`, water `#1e6fd0`, earth `#a8691c`, air `#4db8b4`, lightning `#efae00`, shadow `#6a2bb5`, steel `#6d7f90`. Spares, in order: `#c23a74`, `#0f7f86`, `#4a5bc4`, `#8b4a2b`.
- Two fighters in one fight never share a pigment: you first, then enemies, then allies; whoever comes later takes the next free spare. With no spare left the fighter keeps its own pigment.
- Words are always ink with a paper outline, never pigment. Air and Lightning are too pale for text on paper (contrast 2.4 and 1.9).
- Titles and big numbers in Zen Antique, everything else in Zen Kaku Gothic New (both SIL OFL). Smallest text 14 px at 720p. Sentence case.
- The mockups are 1600x900 and the game is 1280x720: multiply mockup sizes by 0.8.
- **Mist:** the mockup's background is pale and real maps are not, so a soft, torn-edged paper wash sits behind each HUD group.

## Changes from the mockup, found by reading the code
| Mockup | Game | Decision |
|---|---|---|
| "Burning", 3 of 4 stacks, drawn on the HUD | Burn is on or off. Static and Dread stack, and both already float over heads (`FighterStatusIndicator`) | Keep the existing 3D markers; draw no second set |
| Ultimate fills the whole screen for 1.5 s | The fight goes on underneath | One stroke across the top third, in the banner's place; the middle and bottom stay clear |
| "2" on the dodge slot | Every fighter has one dodge | Show the dodge cooldown; a count only when a fighter has more than one |
| Names such as Kaz and Noor | Bots have no names | Online: player names. Offline: the element |
| Paper covers the screen at the knockout | The game plays the K.O. in slow motion | Keep the slow motion; the words change style only |

## New information for the player
- **Ultimate ready** beside an enemy's name. **Needs help** beside an ally under 25 % health. **Out** for the fallen.
- **Off-screen ally:** a brush arrow at the screen edge with name and distance.
- **Off-screen enemy holding a charge move** (Blazing Orb, Ice Snipe, Rail Shot, Hungering Dark, Sky Cleave): ink bleeds in from that edge with "<name> is charging <move>".
- Never revealed: anything about a melded Shadow, a Shadow behind Masquerade, or any enemy while you are blinded.

## Approaches
- **A (picked): repaint the existing HUD piece by piece, strokes drawn by canvas shaders.** Bars and rings stay sharp at any size, tear at their moving end, and need no art per fighter. Match code does not change.
- B: painted stroke images. Simpler to draw, but a cropped image ends in a straight cut, and every size needs its own art.
- C: a second HUD beside the old one with a switch. Safer to compare, but two HUDs to maintain and test.

## Not in this stage
Menus, character select, lobby, loading, pause, settings and results keep today's look, so the two styles will sit side by side for a while. Text-size, HUD-size and colour-safe settings come with the settings screen. No change to damage, timing or controls.
