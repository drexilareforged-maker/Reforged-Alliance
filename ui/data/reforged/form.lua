-- Reforged AI: the army's formations (ours, round 20, 2026-12-28; requested: "different battle formations depending on the
-- situation"; the level flag r20Shape). archive/ai-plans/round-20-fortress.md, sections 8 and 15.

-- the units of a march (campaign.lua Run, fortress.lua) towards x, z; state: any table that lives as long as the march. Gives
-- 'shape' (marching in formation, the orders are given here), 'free' (just let go: the caller gives a plain attack-move), nil
function Step(st, state, units, x, z, fresh, tick) return nil end
