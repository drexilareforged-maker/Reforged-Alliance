do
    local Before = DoCallback
    local T = {}
    function DoCallback(name, data, units)
        if name ~= 'A103' then return Before(name, data, units) end
        local o = ArmyBrains[1]:GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local s, sz = o[1] < 512 and 1 or -1, o[3] < 512 and 1 or -1
        local function Mk(bp, army, dx, dz) local x, z = o[1] + s * dx, o[3] + sz * dz return CreateUnitHPR(bp, army, x, GetTerrainHeight(x, z), z, 0, 0, 0) end
        if data.what == 'rig' then
            for i = 0, 3 do Mk('ueb1301', 1, -20, 12 * i) end
            Mk('ueb3201', 1, 6, 10)
            for i, bp in { 'uel0101', 'uea0101', 'uea0104', 'uea0304', 'uaa0310', 'xsa0402', 'ura0401', 'uea0303' } do
                T[i] = Mk(bp, 2, 60 + 24 * math.mod(i - 1, 3), 30 + 24 * math.floor((i - 1) / 3))
                T[i].Tag = bp
                T[i]:SetFireState(1)
            end
        elseif data.what == 'eye' then for i, u in T do local p = u:GetPosition() CreateUnitHPR('uel0101', 1, p[1] + 4, p[2], p[3] + 4, 0, 0, 0) end
        end
        local at = {}
        for i, u in T do local p = u:GetPosition() local b = u:GetBlip(1) table.insert(at, { bp = u.Tag, p[1], p[2], p[3], up = p[2] - GetTerrainHeight(p[1], p[3]), seen = b and b:IsSeenNow(1) or false, blip = b and true or false }) end
        Sync.A103 = at
    end
end
