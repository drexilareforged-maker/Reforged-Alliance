-- [aa112] (2026-12-31, two players' reports on the tier 3 mobile anti-air) test only, the sim side of ui/tests/aa_t3.lua: what each
-- faction's unit really does to aircraft. One of it, nothing else about; its targets have a million health and never shoot. Three
-- scenarios of 41 s each (the first three times over, begun a little apart, and the mean taken: one pass is some 25 of the Cybran unit's
-- hits, 168 to 198 a second by the moment it began): one gunship flying to and fro, one strategic bomber flying to and fro (fast), eight gunships close together.
-- Counts the damage taken and the shells, and says what a second is; the first scenario must come near the table's damage a second.
do
    local failed = 0
    local function Check(ok, what)
        if ok then LOG('TEST ok   ' .. what) else failed = failed + 1 LOG('TEST FAIL ' .. what) end
    end
    local function Site(along, across)
        local x0, z0 = ArmyBrains[1]:GetArmyStartPos()
        local dx, dz = ScenarioInfo.size[1] / 2 - x0, ScenarioInfo.size[2] / 2 - z0
        local n = math.max(1, math.sqrt(dx * dx + dz * dz))
        dx, dz = dx / n, dz / n
        return x0 + along * dx - across * dz, z0 + along * dz + across * dx
    end
    local function Pt(x, z) return { x, GetTerrainHeight(x, z), z } end
    local made = {}
    local function Spawn(bp, army, x, z)
        local u = CreateUnitHPR(bp, army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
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
    -- (the table's damage a second: one shot's damage times the shots of a cycle over its length)
    local Want = { ual0205 = false, ral0311 = 200, rel0311 = 206, rrl0311 = 235, rsl0311 = 274 }
    local Units = { 'ral0311', 'rel0311', 'rrl0311', 'rsl0311' }
    local Plans = { { 'one gunship', 'uea0203', 1, 26 }, { 'one strategic bomber', 'uea0304', 1, 45 }, { 'eight gunships', 'uea0203', 8, 26 } }

    local function One(id, plan, later)
        local bx, bz = Site(10, 0)
        local u = Spawn(id, 1, bx, bz)
        Spawn('urb3104', 1, Site(-30, 30))   -- (the omni sensor)
        local ts = {}
        for i = 1, plan[3] do
            local x, z = Site(30 + math.mod(i, 3) * 1.5, -plan[4] + math.floor(i / 3) * 1.5)
            table.insert(ts, Target(plan[2], x, z))
        end
        local shells, first, last = 0, nil, nil
        for i = 1, u:GetWeaponCount() do
            local w = u:GetWeapon(i)
            local Make = w.CreateProjectileAtMuzzle
            w.CreateProjectileAtMuzzle = function(self, muzzle)
                shells = shells + 1
                return Make(self, muzzle)
            end
        end
        local side = 1
        WaitTicks(1 + (later or 0))
        for k = 1, 3 + 41 do   -- (4 s to rise and to turn first)
            if math.mod(k, 5) == 1 then
                IssueClearCommands(ts)
                IssueMove(ts, Pt(Site(30, plan[4] * side)))
                side = -side
            end
            if k == 4 then sum, hits, shells = 0, 0, 0 end
            WaitTicks(10)
        end
        local a, h, n = sum / 41, hits, shells
        for _, x in made do if not x:BeenDestroyed() then x:Destroy() end end
        made = {}
        WaitTicks(10)
        LOG(string.format('TEST note: %s against %s: damage a second %.0f, hits %d, shells %d', id, plan[1], a, h, n))
        return a
    end

    local Before = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'TestAA' or not CheatsEnabled() then return Before(name, data, units) end
        ForkThread(function()
            -- (the other armies' own units away, for good: an AI among them came by after some minutes and shot at the targets)
            for a = 2, table.getn(ArmyBrains) do
                for _, u in ArmyBrains[a]:GetListOfUnits(categories.ALLUNITS, false) or {} do u:Destroy() end
            end
            WaitTicks(10)
            local worth, least, most = {}, nil, nil
            for _, id in Units do
                Check(__blueprints[id] ~= nil, id .. ' is in the game')
                local r = {}
                for i, plan in Plans do r[i] = One(id, plan) end
                r[1] = (r[1] + One(id, Plans[1], 7) + One(id, Plans[1], 14)) / 3
                -- (measured 0.59 to 0.73 of the table's: shells miss, and the target leaves the range at the turns)
                Check(r[1] >= 0.55 * Want[id] and r[1] <= 1.1 * Want[id], string.format('%s: near the table\'s %d a second on one gunship (%.0f)', id, Want[id], r[1]))
                -- (each shell reaches all eight at most: eight times the table's; the measured one is too coarse to compare with, the Aeon unit's six shells)
                Check(r[3] <= 8 * Want[id], string.format('%s: on eight close together at most eight times the table\'s (%.0f)', id, r[3]))
                local v = r[1] / __blueprints[id].Economy.BuildCostMass
                worth[id] = v
                least, most = math.min(least or v, v), math.max(most or v, v)
            end
            Check(most <= 1.35 * least, string.format('the four factions\' units level for their mass on one gunship (%.3f to %.3f a mass)', least, most))
            LOG('TEST done: ' .. failed .. ' failed')
        end)
    end
end
