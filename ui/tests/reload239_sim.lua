-- (ours, 2026-12-29; TODO 240, test only) one artillery of each kind, firing at the ground
Callbacks.Reload239 = function()
    local b = GetArmyBrain(1)
    local x, z = b:GetArmyStartPos()
    b:GiveStorage('Energy', 5000000) b:GiveStorage('Mass', 100000)
    ForkThread(function() while true do b:GiveResource('Energy', 5000000) WaitTicks(5) end end)
    local mx, mz = GetMapSize()
    local d = VDist2(x, z, mx / 2, mz / 2)
    local at = { x + (mx / 2 - x) / d * 200, 0, z + (mz / 2 - z) / d * 200 } at[2] = GetSurfaceHeight(at[1], at[3])
    local near = { x + (mx / 2 - x) / d * 100, 0, z + (mz / 2 - z) / d * 100 } near[2] = GetSurfaceHeight(near[1], near[3])
    local out = {}
    for i, id in { 'ueb2303', 'uab2303', 'urb2303', 'xsb2303', 'ueb2302', 'uab2302', 'urb2302', 'xsb2302' } do
        local px, pz = x - 40 + i * 10, z + 22
        local u = CreateUnitHPR(id, 1, px, GetSurfaceHeight(px, pz), pz, 0, 0, 0)
        IssueAttack({ u }, i > 4 and at or near)
        table.insert(out, { e = u:GetEntityId(), bp = id })
    end
    ForkThread(function() WaitTicks(5) Sync.Reload239 = out end)
end
