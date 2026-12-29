-- (ours, 2026-12-29; TODO 239, test only) commanders and support commanders with the later step of a line fitted
Callbacks.Panel239 = function()
    local x, z = GetArmyBrain(1):GetArmyStartPos()
    local out = {}
    for i, c in { { 'uel0001', 'LeftPod', 'RightPod' }, { 'ual0001', 'ResourceAllocation', 'ResourceAllocationAdvanced' }, { 'url0001', 'StealthGenerator', 'CloakingGenerator' },
        { 'xsl0001', 'ResourceAllocation', 'ResourceAllocationAdvanced' }, { 'uel0301', 'Shield', 'ShieldGeneratorField' }, { 'ual0301', 'Shield', 'ShieldHeavy' }, { 'url0301', 'StealthGenerator', 'CloakingGenerator' } } do
        local px, pz = x - 24 + i * 7, z + 14
        local u = CreateUnitHPR(c[1], 1, px, GetSurfaceHeight(px, pz), pz, 0, 0, 0)
        if u:GetBlueprint().Enhancements[c[3]] then
            u:CreateEnhancement(c[2]) u:CreateEnhancement(c[3])
            table.insert(out, { e = u:GetEntityId(), bp = c[1], ask = c[2], fit = c[3] })
        else LOG('TEST note: ' .. c[1] .. ' has no ' .. c[3]) end
    end
    ForkThread(function() WaitTicks(5) Sync.Panel239 = { list = out } end)
end
