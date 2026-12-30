-- (ours, 2026-12-29; TODO 269) test callback Pointer269: a finished own generator, one that is damaged, a wreck, and an engineer.
Callbacks.Pointer269 = function()
    local h = GetArmyBrain(1):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
    local function Make(bp, dx, dz) return CreateUnitHPR(bp, 1, h[1] + dx, GetTerrainHeight(h[1] + dx, h[3] + dz), h[3] + dz, 0, 0, 0) end
    local whole, hurt, gone, eng = Make('ueb0101', 14, 0), Make('ueb0101', 0, -14), Make('ueb0101', -14, 0), Make('uel0105', 6, 6)
    hurt:SetHealth(hurt, hurt:GetMaxHealth() / 2)
    local at = gone:GetPosition()
    local places = { whole = whole:GetPosition(), hurt = hurt:GetPosition(), wreck = { at[1], at[2], at[3] }, open = { h[1] + 7, h[2], h[3] - 7 } }
    gone:Kill()
    Sync.Pointer269 = { places = places, eng = eng:GetEntityId(), home = { h[1], h[2], h[3] } }
end
