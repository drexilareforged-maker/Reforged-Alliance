-- [reforged-rules] (2026-12-11, builder fact) Unfinished light defences decay quickly (clean-room sim.md group D:
-- F-sim-308, the blueprint half). Run by the Reforged blueprint layer in a Reforged game only. The tech 1 point
-- defences, anti-air turrets and torpedo launchers of the four factions (*b2101, *b2104, *b2109) get the flag
-- Reforged.QuickDecay; the Reforged hook package "decay" (data/fixes-stock/reforged-hook/decay/lua/sim/Unit.lua) reads
-- it. A mod's own blueprint may set the flag too.
local Prefixes = { 'ueb', 'uab', 'urb', 'xsb' }
local Kinds = { '2101', '2104', '2109' }

rawget(_G, 'ReforgedBlueprintStep')('quick decay', function(bps)
    local n = 0
    local units = (bps and bps.Unit) or {}
    for _, p in ipairs(Prefixes) do
        for _, k in ipairs(Kinds) do
            local bp = units[p .. k]
            if type(bp) == 'table' then
                bp.Reforged = bp.Reforged or {}
                bp.Reforged.QuickDecay = true
                n = n + 1
            end
        end
    end
    return n
end)
