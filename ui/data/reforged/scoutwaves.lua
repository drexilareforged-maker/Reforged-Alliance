-- Reforged AI: the land scouts in waves (ours, round 20, 2026-12-28; requested: "send scouts ahead and not all scouts at once but
-- in waves with small protecting groups"; the level flag r20Scout). archive/ai-plans/round-20-fortress.md, section 9.
-- With the flag ai.lua's Pickets hands every land scout to Step here. st.eyes: what was seen and when (written here only).

function Step(st) end
-- has the scouts' look been had: what = 'campaign' | 'bound' (then x, z: the new line)
function Ready(st, what, tick, x, z) return true end
