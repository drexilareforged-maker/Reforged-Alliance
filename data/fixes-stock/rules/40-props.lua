-- [cmd] Rocks give mass only (ours, 2026-12-11; task Q3-sim area "Engineering and economy", from the plain-words
-- description in the clean-room notes sim.md F-sim-134). A file of the Reforged blueprint layer (data/fixes-stock/rules;
-- its hook of /lua/system/Blueprints.lua runs it in a Reforged game only, after the game's own blueprints, before any
-- mod's). The game's own rocks already give no energy, but one: the swamp boulder (env/Swamp/Props/Rocks/boulder01,
-- 1 mass and 10 energy), which now gives 15 mass and no energy. A prop's reclaim values come from its blueprint (a
-- map maker's own prop blueprints keep theirs).

local Boulder = 'env/swamp/props/rocks/boulder01_prop'

local function ReforgedRockRows(bps)
    local n = 0
    for id, bp in (bps and bps.Prop) or {} do
        if type(id) == 'string' and string.find(string.lower(id), Boulder, 1, true) and type(bp) == 'table' then
            bp.Economy = bp.Economy or {}
            bp.Economy.ReclaimMassMax = 15
            bp.Economy.ReclaimEnergyMax = 0
            n = n + 1
        end
    end
    if n == 0 then WARN('Reforged rules: the swamp boulder\'s blueprint was not found') end
    return n
end
rawset(_G, 'ReforgedRockRows', ReforgedRockRows)

rawget(_G, 'ReforgedBlueprintStep')('rocks give mass only', ReforgedRockRows)
