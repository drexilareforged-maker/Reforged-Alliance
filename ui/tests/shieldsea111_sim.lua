-- (ours, 2026-12-26; TODO 111) test callback Sea111: shields on the coast of Haven Reef and ships before it
Callbacks.Sea111 = function(data)
    local function Put(id, x, z) return CreateUnitHPR(id, data.a, x, GetSurfaceHeight(x, z), z, 0, 0, 0) end
    for _, at in { {320, 170}, {330, 178}, {330, 160} } do Put('ueb1301', at[1], at[2]) end
    for _, u in { Put('ueb4301', 300, 178), Put('urb4207', 306, 156) } do u:SetMaintenanceConsumptionActive() end
    for _, at in { {266, 184}, {258, 172} } do Put('urs0302', at[1], at[2]) end
    Put('urs0201', 274, 170)
end
