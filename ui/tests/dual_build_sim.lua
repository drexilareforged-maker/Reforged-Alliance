-- (ours, 2026-12-26; TODO 84) test callback DualBuild: engineers of one or two armies are ordered onto one spot in many ways; every
-- 10 beats all structures are compared pairwise: "DUAL OVERLAP" for two whose footprints overlap by more than a cell.
Callbacks.DualBuild = function(data)
    ForkThread(function()
        local a, b = data.a, data.b
        local A, B = GetArmyBrain(a), GetArmyBrain(b)
        SetAlliance(a, b, 'Ally')
        for _, br in { A, B } do br:SetResourceSharing(false) end
        ForkThread(function() while true do for _, br in { A, B } do br:GiveResource('MASS', 100000) br:GiveResource('ENERGY', 1000000) end WaitTicks(5) end end)
        local home = GetArmyBrain(a):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local sites = {}
        for r = 30, 200, 26 do
            for k = 0, 11 do
                local x, z = math.floor(home[1] + r * math.cos(k * 0.5236)), math.floor(home[3] + r * math.sin(k * 0.5236))
                local far = true
                for _, s in sites do if VDist2(x, z, s[1], s[3]) < 26 then far = false end end
                local all = far
                if all then for dx = -8, 8, 4 do for dz = -8, 8, 4 do
                    if not A:CanBuildStructureAt('urb1301', { x + dx, GetTerrainHeight(x + dx, z + dz), z + dz }) then all = false end
                end end end
                if all then table.insert(sites, { x, GetTerrainHeight(x, z), z }) end
            end
        end
        LOG("TEST note: sites " .. table.getn(sites))
        local n = 0
        local function site() n = n + 1 return sites[n] end
        local function eng(bp, army, s, dx, dz) return CreateUnitHPR(bp, army, s[1] + dx, s[2], s[3] + dz, 0, 0, 0) end
        local function build(u, bp, s, dx, dz) IssueBuildMobile({ u }, { s[1] + (dx or 0), s[2], s[3] + (dz or 0) }, bp, {}) end
        local cases = {
            { 'one army, one spot', function(s) build(eng('url0309', a, s, -9, 0), 'urb1301', s) build(eng('url0309', a, s, 9, 0), 'urb1301', s) end },
            { 'two armies, one spot', function(s) build(eng('url0309', a, s, -9, 0), 'urb1301', s) build(eng('url0309', b, s, 9, 0), 'urb1301', s) end },
            { 'two armies, 2 cells aside', function(s) build(eng('url0309', a, s, -9, 0), 'urb1301', s) build(eng('url0309', b, s, 9, 0), 'urb1301', s, 2, 0) end },
            { 'one army, 2 cells aside', function(s) build(eng('url0309', a, s, -9, 0), 'urb1301', s) build(eng('url0309', a, s, 9, 0), 'urb1301', s, 2, 2) end },
            { 'two armies, two kinds', function(s) build(eng('url0309', a, s, -9, 0), 'urb1301', s) build(eng('uel0309', b, s, 9, 0), 'ueb1301', s) end },
            { 'small inside large', function(s) build(eng('url0309', a, s, -9, 0), 'urb1301', s) build(eng('url0309', b, s, 9, 0), 'urb1101', s, 2, 2) end },
            { 'finished, given away, built again', function(s)
                local u = CreateUnitHPR('urb1301', a, s[1], s[2], s[3], 0, 0, 0)
                WaitTicks(20)
                ChangeUnitArmy(u, b)
                build(eng('url0309', a, s, -9, 0), 'urb1301', s)
                build(eng('url0309', b, s, 9, 0), 'urb1301', s)
                WaitTicks(30)
                build(eng('url0309', b, s, 0, 9), 'urb1301', s) end },
            { 'half built, given away, built again', function(s)
                local e = eng('url0309', a, s, -9, 0) build(e, 'urb1301', s)
                WaitTicks(40)
                local u = e:GetFocusUnit()
                if u then ChangeUnitArmy(u, b) else LOG("TEST note: nothing half built") end
                build(eng('url0309', a, s, 0, 9), 'urb1301', s) build(eng('url0309', b, s, 9, 0), 'urb1301', s) end },
            { 'on its wreck, two armies', function(s)
                local u = CreateUnitHPR('urb1301', a, s[1], s[2], s[3], 0, 0, 0)
                WaitTicks(20) u:Kill() WaitTicks(80)
                build(eng('url0309', a, s, -12, 0), 'urb1301', s) build(eng('url0309', b, s, 12, 0), 'urb1301', s) end },
            { 'queued behind each other', function(s)
                local e, f = eng('url0309', a, s, -9, 0), eng('url0309', b, s, 9, 0)
                for i = 0, 3 do build(e, 'urb1301', s, i, 0) build(f, 'urb1301', s, 0, i) end end },
            { 'captured while a second is ordered', function(s)
                local u = CreateUnitHPR('urb1301', a, s[1], s[2], s[3], 0, 0, 0)
                WaitTicks(10)
                SetAlliance(a, b, 'Enemy')
                IssueCapture({ eng('url0309', b, s, 9, 0), eng('url0309', b, s, 9, 3) }, u)
                build(eng('url0309', a, s, -9, 0), 'urb1301', s) end },
        }
        local owner = {}
        ForkThread(function()
            local told = {}
            while true do
                WaitTicks(10)
                local L = {}
                for _, br in { A, B } do for _, u in br:GetListOfUnits(categories.STRUCTURE, false) do if not u:IsDead() then table.insert(L, u) end end end
                for i, u in L do for j = i + 1, table.getn(L) do
                    local v = L[j]
                    local p, q = u:GetPosition(), v:GetPosition()
                    local fu, fv = u:GetBlueprint().Footprint, v:GetBlueprint().Footprint
                    local ox = (fu.SizeX + fv.SizeX) / 2 - math.abs(p[1] - q[1])
                    local oz = (fu.SizeZ + fv.SizeZ) / 2 - math.abs(p[3] - q[3])
                    if ox > 1 and oz > 1 then
                        local key = u:GetEntityId() .. '/' .. v:GetEntityId()
                        if not told[key] then told[key] = true
                            local where = '?'
                            for name, s in owner do if VDist2(p[1], p[3], s[1], s[3]) < 13 then where = name end end
                            LOG("TEST FAIL DUAL OVERLAP at beat " .. GetGameTick() .. ": " .. where .. ": " .. u:GetUnitId() .. " of " .. u:GetArmy() .. " and " .. v:GetUnitId() .. " of " .. v:GetArmy()
                                .. ", " .. u:GetFractionComplete() .. " / " .. v:GetFractionComplete())
                        end
                    end
                end end
            end
        end)
        for i, c in cases do
            local s = site()
            if not s then LOG("TEST note: no site for " .. c[1]) else owner[c[1]] = s c[2](s) end
        end
        WaitTicks(1500)
        for name, s in owner do
            local t = ''
            for _, br in { A, B } do for _, u in br:GetListOfUnits(categories.STRUCTURE, false) do
                local p = u:GetPosition()
                if VDist2(p[1], p[3], s[1], s[3]) < 13 then t = t .. ' ' .. u:GetUnitId() .. '(' .. u:GetArmy() .. ' ' .. string.format('%.2f', u:GetFractionComplete()) .. ')' end
            end end
            LOG("TEST note: " .. name .. ":" .. t)
        end
        LOG("TEST note: DUAL END")
        Sync.DualEnd = true
    end)
end
