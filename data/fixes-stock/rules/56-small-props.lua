-- [reforged-rules] (2026-12-11, builder fact) Small props do not hold up a structure's placement (clean-room sim.md
-- group D: F-sim-320, the blueprint half). Run by the Reforged blueprint layer in a Reforged game only, after the
-- balance's prop values (10-balance.lua). The removal of small props under a structure that starts is the Reforged
-- hook package "props" (data/fixes-stock/reforged-hook/props/lua/sim/Unit.lua), which uses the same test.
--   The engine's placement test refuses a spot only where a prop holds the occupancy grid (a prop blueprint with
--   Footprint.OccupancyCaps on a land or water bit); trees and most rocks hold none and never refused a structure.
--   A prop that holds it and is small (ReforgedSmallProp below: none of the categories OBSTRUCTSBUILDING, the
--   balance's earlier name REFORGEDBLOCKSBUILD and INVULNERABLE, and less than 10 mass) holds it no longer: its
--   OccupancyCaps become 0, so a structure may stand on it, and units walk over it (its Physics.BlockPath is already
--   gone in the balance's rows for those of the game). Rocks keep it through the category (Reader R-q3 Q13).
local Keep = { OBSTRUCTSBUILDING = true, REFORGEDBLOCKSBUILD = true, INVULNERABLE = true }

-- the prop blueprint `bp` (its id `id`) is small: none of the categories above, less than 10 mass
local function ReforgedSmallProp(id, bp)
    if type(bp) ~= 'table' or type(id) ~= 'string' then return false end
    for _, c in bp.Categories or {} do
        if Keep[c] then return false end
    end
    local mass = bp.Economy and tonumber(bp.Economy.ReclaimMassMax) or 0
    return mass < 10
end
rawset(_G, 'ReforgedSmallProp', ReforgedSmallProp)

rawget(_G, 'ReforgedBlueprintStep')('small props', function(bps)
    local n = 0
    for id, bp in (bps and bps.Prop) or {} do
        local fp = type(bp) == 'table' and bp.Footprint
        local caps = fp and tonumber(fp.OccupancyCaps) or 0
        if caps > 0 and math.mod(caps, 16) > 0 and ReforgedSmallProp(id, bp) then
            fp.OccupancyCaps = 0
            n = n + 1
        end
    end
    return n
end)
