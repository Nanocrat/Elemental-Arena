# Match Flow

`ArenaMatch` (`scripts/arena/arena_match.gd`): countdown → fight → slow-motion K.O. → round result → match end (Victory/Defeat, Rematch, Main Menu); pause menu on Esc. Rounds reload the scene; score lives in MatchSettings. Online: round-ready handshake and rematch votes via Network.
Menu options (`MatchSettings`): player element, rival element (or random), difficulty (Easy/Normal/Hard), map, rounds to win, mid-fight element switching.
Verified by: `match_flow_test`, `duel_ai_test`, online test.
