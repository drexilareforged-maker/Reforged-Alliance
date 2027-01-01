-- [aa113] (2026-12-31, two players' reports on the Cybran carrier, TODO 177) test only, the sim side of ui/tests/aa_carriers.lua: each
-- carrier alone on deep water, its targets with a million health, never shooting. Scenarios of 41 s: one gunship flying to and fro
-- (three times, begun a little apart, and the mean taken), one strategic bomber (fast), eight gunships close together. Written down: the
-- damage a second the unit list gives (damage x shells x shots a second of every anti-air gun) and the one measured.
do
    local failed = 0
    local function Check(ok, what)
        if ok then LOG('TEST ok   ' .. what) else failed = failed + 1 LOG('TEST FAIL ' .. what) end
    end
    local cx, cz
    local function Deep(x, z) return GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) end
    -- (the deep water nearest to the map's middle: 8 and more deep for 12 around)
    local function Find()
        local sx, sz = ScenarioInfo.size[1], ScenarioInfo.size[2]
        local best, bd = nil, nil
        for x = 64, sx - 64, 8 do
            for z = 64, sz - 64, 8 do
                local d = math.sqrt((x - sx / 2) * (x - sx / 2) + (z - sz / 2) * (z - sz / 2))
                if (not bd or d < bd) and Deep(x, z) >= 8 and Deep(x - 12, z) >= 8 and Deep(x + 12, z) >= 8 and Deep(x, z - 12) >= 8 and Deep(x, z + 12) >= 8 then
                    best, bd = { x, z }, d
                end
            end
        end
        if best then cx, cz = best[1], best[2] end
        return best
    end
    local made = {}
    local function Spawn(bp, army, x, z)
        local u = CreateUnitHPR(bp, army, x, GetSurfaceHeight(x, z), z, 0, 0, 0)
        table.insert(made, u)
        return u
    end
    local sum, hits = 0, 0
    local function Target(bp, x, z)
        local u = Spawn(bp, 3, x, z)
        u:SetMaxHealth(1000000)
        u:SetHealth(u, 1000000)
        for i = 1, u:GetWeaponCount() do u:GetWeapon(i):SetWeaponEnabled(false) end
        u.OnDamage = function(self, instigator, amount, vector, dtype)
            sum, hits = sum + (amount or 0), hits + 1
        end
        return u
    end
    local function Listed(id)
        local n = 0
        for _, w in __blueprints[id].Weapon or {} do
            if w.WeaponCategory == 'Anti Air' and not (w.Reforged and w.Reforged.Removed) then
                n = n + w.Damage * (w.MuzzleSalvoSize or 1) * (w.ProjectilesPerOnFire or 1) * (w.RateOfFire or 1)
            end
        end
        return n
    end
    local Plans = { { 'one gunship', 'uea0203', 1, 40 }, { 'one strategic bomber', 'uea0304', 1, 60 }, { 'eight gunships', 'uea0203', 8, 40 } }
    local function One(id, plan, later)
        Spawn(id, 1, cx, cz)
        Spawn('urb3104', 1, cx, cz - 30)   -- (the omni sensor)
        local ts = {}
        for i = 1, plan[3] do
            table.insert(ts, Target(plan[2], cx + 30 + math.mod(i, 3) * 1.5, cz - plan[4] + math.floor(i / 3) * 1.5))
        end
        local side = 1
        WaitTicks(1 + (later or 0))
        for k = 1, 3 + 41 do   -- (4 s to rise and to turn first)
            if math.mod(k, 8) == 1 then
                IssueClearCommands(ts)
                IssueMove(ts, { cx + 30, GetSurfaceHeight(cx + 30, cz + plan[4] * side), cz + plan[4] * side })
                side = -side
            end
            if k == 4 then sum, hits = 0, 0 end
            WaitTicks(10)
        end
        local a, h = sum / 41, hits
        for _, x in made do if not x:BeenDestroyed() then x:Destroy() end end
        made = {}
        WaitTicks(10)
        LOG(string.format('TEST note: %s against %s: damage a second %.0f, hits %d', id, plan[1], a, h))
        return a
    end

    local Before = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'TestAA' or not CheatsEnabled() then return Before(name, data, units) end
        ForkThread(function()
            for a = 2, table.getn(ArmyBrains) do
                for _, u in ArmyBrains[a]:GetListOfUnits(categories.ALLUNITS, false) or {} do u:Destroy() end
            end
            WaitTicks(10)
            Check(Find() ~= nil, 'the map has deep water')
            if not cx then LOG('TEST done: ' .. failed .. ' failed') return end
            local reforged = __blueprints.uas0303.Weapon[1].Damage ~= 120
            LOG(string.format('TEST note: %s rules, the carriers at %d, %d', reforged and 'Reforged' or 'Vanilla', cx, cz))
            local one, list = {}, {}
            for _, id in { 'uas0303', 'urs0303', 'xss0303' } do
                list[id] = Listed(id)
                local r = (One(id, Plans[1]) + One(id, Plans[1], 7) + One(id, Plans[1], 14)) / 3
                local b, e = One(id, Plans[2]), One(id, Plans[3])
                one[id] = r
                LOG(string.format('TEST note: %s: in the unit list %.0f a second; measured on one gunship %.0f, on one strategic bomber %.0f, on eight gunships %.0f', id, list[id], r, b, e))
                Check(r > 0 and r <= 1.1 * list[id], id .. ' hits, and no harder than the list says')
            end
            if reforged then
                Check(math.abs(list.urs0303 - 560) < 1, string.format('the Cybran carrier shows 560 a second (%.0f)', list.urs0303))
                Check(list.urs0303 < 1.25 * list.xss0303 and list.urs0303 < 1.25 * list.uas0303, 'the Cybran carrier is level with the other two in the list')
            else
                Check(list.urs0303 == 320 and list.uas0303 == 240 and list.xss0303 == 200, string.format('Vanilla keeps the original\'s numbers (%.0f, %.0f, %.0f)', list.uas0303, list.urs0303, list.xss0303))
            end
            LOG('TEST done: ' .. failed .. ' failed')
        end)
    end
end
