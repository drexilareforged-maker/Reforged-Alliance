-- (ours, 2026-12-26; TODO 132) test callback Contrail132: aircraft of every faction flying across the middle of the map
Callbacks.Contrail132 = function(data)
    local sx, sz = GetMapSize()
    for i, id in { 'xsa0304', 'xsa0303', 'uea0303', 'uaa0303', 'ura0303' } do
        local x, z = sx / 2 - 90, sz / 2 - 24 + i * 9
        local u = CreateUnitHPR(id, data.a, x, GetSurfaceHeight(x, z) + 18, z, 0, 1.5708, 0)
        IssueMove({ u }, { sx / 2 + 260, GetSurfaceHeight(sx / 2, z), z })
    end
end
