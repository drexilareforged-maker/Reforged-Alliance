-- (TODO 276; test only) four factions' commanders capturing, reclaiming and building, on land and under water
Callbacks.Beams276 = function(data)
    local b = GetArmyBrain(1)
    ForkThread(function() while true do b:GiveResource('Mass', 5000) b:GiveResource('Energy', 500000) WaitTicks(5) end end)
    local sx, sz = b:GetArmyStartPos()
    local taken = {}
    local function Free(x, z) for _, p in taken do if VDist2(x, z, p[1], p[2]) < 17 then return false end end return true end
    local function Fits(x, z, wet)
        local low, high = 1e9, -1e9
        for dx = -9, 9, 3 do for dz = -6, 6, 3 do
            local d = GetSurfaceHeight(x + dx, z + dz) - GetTerrainHeight(x + dx, z + dz)
            local g = GetTerrainHeight(x + dx, z + dz)
            if wet and (d < 4 or d > 10) or not wet and d > 0 then return false end
            low, high = math.min(low, g), math.max(high, g)
        end end
        return high - low < 2.5
    end
    local w, h = GetMapSize()
    Sync.Beams276 = {}
    local scenes = {}
    for _, wet in { false, true } do
        for i, acu in { 'uel0001', 'ual0001', 'url0001', 'xsl0001' } do
            for _, what in { 'capture', 'reclaim', 'build' } do
                local x, z
                for r = 30, 600, 6 do
                    for a = 0, 47 do
                        local px, pz = math.floor(sx + r * math.sin(a * 0.1309)), math.floor(sz + r * math.cos(a * 0.1309))
                        if px > 30 and pz > 30 and px < w - 30 and pz < h - 30 and Free(px, pz) and Fits(px, pz, wet) then x, z = px, pz break end
                    end
                    if x then break end
                end
                if x then
                    table.insert(taken, { x, z })
                    local c = CreateUnitHPR(acu, 1, x - 4, GetTerrainHeight(x - 4, z), z, 0, 1.57, 0)
                    c:SetCanTakeDamage(false)
                    local target
                    if what != 'build' then
                        target = CreateUnitHPR(wet and 'xrb2308' or 'urb2301', 2, x + 2.5, GetSurfaceHeight(x + 2.5, z), z, 0, 0, 0)
                        for k = 1, target:GetWeaponCount() do target:GetWeapon(k):SetWeaponEnabled(false) end
                    end
                    table.insert(scenes, { c = c, target = target, what = what, wet = wet, x = x, z = z, site = (i == 4 and 'xs' or i == 3 and 'ur' or i == 2 and 'ua' or 'ue') .. (wet and 'b2109' or 'b1101') })
                    table.insert(Sync.Beams276, { x, GetTerrainHeight(x, z), z, (wet and 'wet' or 'dry') .. '-' .. acu .. '-' .. what })
                else LOG("TEST FAIL no place for " .. acu .. what .. tostring(wet)) end
            end
        end
    end
    ForkThread(function()
        WaitSeconds(2)
        for _, s in scenes do
            IssueClearCommands({ s.c })
            if s.what == 'capture' then IssueCapture({ s.c }, s.target)
            elseif s.what == 'reclaim' then IssueReclaim({ s.c }, s.target)
            else for k = 0, 3 do IssueBuildMobile({ s.c }, Vector(s.x + 3, GetSurfaceHeight(s.x + 3, s.z - 4 + k * 3), s.z - 4 + k * 3), s.site, {}) end end
        end
        WaitSeconds(7)
        for _, s in scenes do
            local busy = s.c:IsUnitState('Capturing') or s.c:IsUnitState('Reclaiming') or s.c:IsUnitState('Building')
            LOG("TEST " .. (busy and "ok  " or "note") .. " " .. s.what .. (s.wet and " under water " or " on land ") .. s.c:GetUnitId() .. ": working " .. tostring(busy))
        end
    end)
end
