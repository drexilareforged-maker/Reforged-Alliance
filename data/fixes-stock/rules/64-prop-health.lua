-- [reforged-rules] (2026-12-12, builder fact) A prop's health follows its mass (clean-room sim.md group D: F-sim-321,
-- the blueprint half). Run by the Reforged blueprint layer in a Reforged game only, after the balance's prop values
-- (10-balance.lua). Every prop blueprint's Defense.MaxHealth becomes the larger of 50 and twice its
-- Economy.ReclaimMassMax (a prop with no mass: 50). The prop's script (/lua/sim/Prop.lua) still takes the larger of
-- 50 and that value when the prop is made. The rest of F-sim-321 is the Reforged hook package "trees"
-- (data/fixes-stock/reforged-hook/trees/lua/sim/Prop.lua).
rawget(_G, 'ReforgedBlueprintStep')('prop health', function(bps)
    local n = 0
    for id, bp in (bps and bps.Prop) or {} do
        if type(bp) == 'table' and type(id) == 'string' then
            local mass = bp.Economy and tonumber(bp.Economy.ReclaimMassMax) or 0
            bp.Defense = bp.Defense or {}
            bp.Defense.MaxHealth = math.max(50, 2 * mass)
            n = n + 1
        end
    end
    return n
end)
