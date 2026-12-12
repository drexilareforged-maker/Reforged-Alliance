-- Checks of group F's P3 entries, seventh shift part b: economy and building (builder bugs2, 2026-12-11; clean-room
-- sim.md group F). TEST ONLY: appended after ui/tests/fixes_kit_sim.lua (run_test.ps1 -SimTest). Armies as
-- -ThreeArmies (army 2 the ally, army 3 the enemy). The wanted answers are the fixed game's; a Vanilla run shows the
-- original's.
--   F-sim-596: a Cybran engineering station takes its normal time to capture an enemy tank.
--   F-sim-623: a tactical missile launcher given away mid-missile keeps that missile's progress.
--   F-sim-627: engineers assisting a full shield pay nothing; a hit shield is repaired at once.
--   F-sim-719: the Paragon's output follows the army's need every tick.
--   F-sim-720: capturing a factory that is building costs what an idle one does.
--   F-sim-721: a Hive told to build its next tier as a structure builds nothing.
--   F-sim-722: a factory whose upgrade finished starts its first unit at once.
--   F-sim-723: a factory whose mobile build order is cancelled leaves no unfinished unit on its pad.
--   F-sim-724: an air staging that dies lets its docked aircraft go.
do
    local function gone(u) return not u or u.Dead or u:BeenDestroyed() end
    local function at(T, bp, dx, dz, who)
        local x, z = math.floor(T.origin[1]) + dx, math.floor(T.origin[3]) + dz
        return CreateUnitHPR(bp, who or T.army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
    end
    local function abs(T, dx, dz)
        local x, z = math.floor(T.origin[1]) + dx, math.floor(T.origin[3]) + dz
        return { x, GetTerrainHeight(x, z), z }
    end
    local function topUp()
        for _, a in { 1, 2, 3 } do
            ArmyBrains[a]:GiveResource('MASS', 1000000)
            ArmyBrains[a]:GiveResource('ENERGY', 10000000)
        end
    end
    local function dry(T, list, r)
        local ox, oz = math.floor(T.origin[1]), math.floor(T.origin[3])
        for _, c in list do
            local ok = true
            for x = c[1] - r, c[1] + r, 2 do
                for z = c[2] - r, c[2] + r, 2 do
                    if GetSurfaceHeight(ox + x, oz + z) > GetTerrainHeight(ox + x, oz + z) then ok = false end
                end
            end
            if ok then return c[1], c[2] end
        end
        return list[1][1], list[1][2]
    end
    local spots = { { 0, -60 }, { 0, 60 }, { -60, 0 }, { 60, 0 }, { -60, -60 }, { 60, 60 } }
    local function hold(u)
        IssueStop({ u })
        u:SetFireState(1)
    end
    local function ofArmy(a, id)
        local list = {}
        for _, u in ArmyBrains[a]:GetListOfUnits(categories[id], false) do
            if not gone(u) then table.insert(list, u) end
        end
        return list
    end
    -- ticks until `id` is captured by army 1 from `target` (nil: not in `limit` seconds)
    local function captureTicks(T, capturer, target, limit)
        local id = target:GetUnitId()
        local before = table.getn(ofArmy(T.army, id))
        local t0 = GetGameTick()
        IssueCapture({ capturer }, target)
        local ok = T.waitFor(function()
            topUp()
            return table.getn(ofArmy(T.army, id)) > before
        end, limit)
        return ok and GetGameTick() - t0 or nil
    end

    FixTests['p7b01_capture'] = function(T)
        local cx, cz = dry(T, spots, 12)
        local hive = at(T, 'xrb0104', cx, cz)
        local tank = at(T, 'uel0303', cx + 8, cz, 3)
        hold(tank)
        tank:SetImmobile(true)
        WaitSeconds(1)
        local rate = hive:GetBuildRate()
        local bt = tank:GetBlueprint().Economy.BuildTime or 0
        local ticks = captureTicks(T, hive, tank, 120)
        T.note(string.format('596: a Hive (build rate %s) captured an enemy tech 3 bot (build time %s) in %s ticks (build time / rate / 2: %.0f ticks)',
            tostring(rate), tostring(bt), tostring(ticks), bt / math.max(rate, 0.01) / 2 * 10))
        T.check('596: the capture took time (not at once)', ticks ~= nil and ticks >= 10, true)
        for _, u in ofArmy(T.army, 'uel0303') do u:Destroy() end
        T.clear({ hive, tank })
    end

    FixTests['p7b02_silo'] = function(T)
        local SU = import('/lua/SimUtils.lua')
        local cx, cz = dry(T, spots, 8)
        local tml = at(T, 'ueb2108', cx, cz)
        WaitTicks(5)
        IssueSiloBuildTactical({ tml })
        T.waitFor(function()
            topUp()
            return tml:GetWorkProgress() >= 0.3
        end, 60)
        local p = tml:GetWorkProgress()
        local work = tml.ReforgedSiloWork
        local new = SU.TransferUnitsOwnership({ tml }, 2)
        local n = new and new[1]
        WaitTicks(6)
        local q = n and not gone(n) and n:GetWorkProgress() or -1
        local building = n and not gone(n) and n:IsUnitState('SiloBuildingAmmo')
        T.note(string.format('623: a tactical missile at %.2f when given (its record: %s beats); the new owner\'s at %.2f 6 ticks after (building: %s)',
            p, tostring(work and work.beats), q, tostring(building)))
        T.check('623: the set-up: the missile was under way', p >= 0.3, true)
        T.check('623: the given launcher keeps the missile\'s progress', q >= p - 0.02, true)
        T.clear({ n })
    end

    FixTests['p7b03_shieldassist'] = function(T)
        local cx, cz = dry(T, spots, 12)
        local gen = at(T, 'ueb4202', cx, cz)
        WaitSeconds(3)
        local engs = {}
        for i = 1, 3 do table.insert(engs, at(T, 'uel0105', cx - 6, cz - 6 + i * 3)) end
        WaitTicks(5)
        IssueGuard(engs, gen)
        WaitSeconds(3)
        local function use()
            local e = 0
            for _, u in engs do e = e + (u:GetConsumptionPerSecondEnergy() or 0) end
            return e
        end
        local full = use()
        local s = gen.MyShield
        local hitAt, workAt, payAt = nil, nil, nil
        if s then
            Damage(nil, s:GetPosition(), s, s:GetMaxHealth() * 0.5, 'Normal')
            hitAt = GetGameTick()
            for i = 1, 30 do
                for _, u in engs do
                    local q = u:GetCommandQueue() or {}
                    if not workAt and (u:IsUnitState('Repairing') or q[1] and q[1].type == 'Repair') then
                        workAt = GetGameTick()
                    end
                end
                if not payAt and use() > 0 then payAt = GetGameTick() end
                if workAt and payAt then break end
                WaitTicks(1)
            end
        end
        local again = s and T.waitFor(function() topUp() return s:GetHealth() >= s:GetMaxHealth() end, 60)
        WaitSeconds(2)
        local after = use()
        T.note(string.format('627: 3 engineers on a full shield pay %.1f energy/s; after a hit they are at work (a repair order or repairing) from %s ticks and pay from %s ticks; full again: %s, then they pay %.1f energy/s',
            full, tostring(workAt and hitAt and workAt - hitAt), tostring(payAt and hitAt and payAt - hitAt),
            tostring(again), after))
        T.check('627: the set-up: the generator has its shield', s ~= nil, true)
        T.check('627: assisting a full shield costs nothing', full < 0.5, true)
        -- (the order within a tick is F-sim-562's, checked in fixes_p4a_sim.lua; these engineers first walk into
        -- reach, so their start is a note: 7 ticks here, 14 in the original)
        T.check('627: the assisters of a hit shield get to work', workAt ~= nil, true)
        T.check('627: and they stop paying once it is full', again and after < 0.5, true)
        T.clear(engs)
        T.clear({ gen })
    end

    FixTests['p7b04_paragon'] = function(T)
        local cx, cz = dry(T, spots, 20)
        local par = at(T, 'xab1401', cx, cz)
        WaitSeconds(2)
        -- the army's need changes every 2 ticks (a storage asking for 5000 energy a second, then 3000: more than the
        -- army's income either way); the Paragon's energy output is read every tick
        local gen = at(T, 'uab1105', cx + 25, cz)
        WaitSeconds(1)
        gen:SetConsumptionPerSecondEnergy(4000)
        gen:SetConsumptionActive(true)
        WaitSeconds(2)
        local last, changes, gaps = par:GetProductionPerSecondEnergy(), {}, {}
        for i = 1, 60 do
            if math.mod(i, 4) == 0 then
                gen:SetConsumptionPerSecondEnergy(5000)
            elseif math.mod(i, 4) == 2 then
                gen:SetConsumptionPerSecondEnergy(3000)
            end
            WaitTicks(1)
            local now = par:GetProductionPerSecondEnergy()
            if math.abs(now - last) > 0.01 then table.insert(changes, GetGameTick()) end
            last = now
        end
        local least = 99
        for i = 2, table.getn(changes) do
            local g = changes[i] - changes[i - 1]
            table.insert(gaps, tostring(g))
            if g < least then least = g end
        end
        local brain = ArmyBrains[T.army]
        T.note('719: the Paragon\'s energy output changed ' .. table.getn(changes) .. ' times in 60 ticks; gaps ' ..
            table.concat(gaps, ' ') .. string.format(' (the army asks %.0f energy/s, income %.0f, the Paragon %.0f)',
            brain:GetEconomyRequested('ENERGY') * 10, brain:GetEconomyIncome('ENERGY') * 10,
            par:GetProductionPerSecondEnergy()))
        T.check('719: the set-up: its output changed', table.getn(changes) >= 2, true)
        T.check('719: the Paragon follows the need every tick (a gap under 5 ticks)', least < 5, true)
        T.clear({ par, gen })
    end

    FixTests['p7b05_factorycapture'] = function(T)
        local cx, cz = dry(T, spots, 16)
        local function one(building)
            local fac = at(T, 'ueb0101', cx + 10, cz, 3)
            WaitTicks(5)
            if building then
                IssueBuildFactory({ fac }, 'uel0303', 1)
                T.waitFor(function()
                    topUp()
                    local b = fac:GetFocusUnit()
                    return b and b:GetFractionComplete() > 0.3
                end, 60)
                fac:SetPaused(true)
            end
            local eng = at(T, 'uel0309', cx - 4, cz)
            WaitTicks(5)
            local ticks = captureTicks(T, eng, fac, 120)
            for _, u in ofArmy(T.army, 'ueb0101') do u:Destroy() end
            for _, u in ofArmy(3, 'uel0303') do u:Destroy() end
            T.clear({ fac, eng })
            WaitTicks(3)
            return ticks
        end
        local idle = one(false)
        local busy = one(true)
        T.note('720: capture of an idle factory ' .. tostring(idle) .. ' ticks, of one building a tech 3 bot ' .. tostring(busy))
        T.check('720: the set-up: both captured', idle ~= nil and busy ~= nil, true)
        T.check('720: a busy factory costs what an idle one does', idle ~= nil and busy ~= nil and busy <= idle + 2, true)
    end

    FixTests['p7b06_hive'] = function(T)
        local cx, cz = dry(T, spots, 16)
        local hive = at(T, 'xrb0104', cx, cz)
        WaitTicks(5)
        IssueBuildMobile({ hive }, abs(T, cx + 10, cz), 'xrb0204', {})
        for i = 1, 30 do
            topUp()
            WaitTicks(1)
        end
        local made = table.getn(ofArmy(T.army, 'xrb0204'))
        local left = 0
        for _, c in hive:GetCommandQueue() or {} do
            if c.commandType ~= 29 then left = left + 1 end  -- (29: AssistCommander, the engine's own order)
        end
        local busy = hive:IsUnitState('Building')
        T.note('721: a Hive told to build xrb0204 beside itself: 3 s later ' .. made .. ' xrb0204, ' .. left ..
            '  order(s) left besides its own assist order, building: ' .. tostring(busy))
        T.check('721: the Hive does not build its next tier as a structure', made, 0)
        T.check('721: the failed build order is gone from the queue', left, 0)
        T.check('721: the Hive is not left building', busy, false)
        for _, u in ofArmy(T.army, 'xrb0204') do u:Destroy() end
        T.clear({ hive })
    end

    FixTests['p7b07_upgrade'] = function(T)
        local cx, cz = dry(T, spots, 16)
        -- ticks from the order to building, for a factory given its order the beat it is there
        local function startAfter(fac)
            local t0 = GetGameTick()
            IssueBuildFactory({ fac }, 'uel0105', 1)
            local ok = T.waitFor(function()
                topUp()
                return gone(fac) or fac:IsUnitState('Building')
            end, 10)
            return ok and not gone(fac) and GetGameTick() - t0 or nil
        end
        local fresh = at(T, 'ueb0201', cx - 25, cz)
        WaitSeconds(1)
        local control = startAfter(fresh)
        T.clear({ fresh })
        local fac = at(T, 'ueb0101', cx + 10, cz)
        WaitTicks(5)
        IssueUpgrade({ fac }, 'ueb0201')
        local new = nil
        T.waitFor(function()
            topUp()
            for _, u in ofArmy(T.army, 'ueb0201') do
                if u:GetFractionComplete() >= 1 then new = u end
            end
            return new ~= nil
        end, 120)
        local after = new and startAfter(new)
        T.note('722: a new factory began its first unit ' .. tostring(control) .. ' ticks after the order; one just upgraded ' ..
            tostring(after))
        T.check('722: the set-up: the upgrade finished', new ~= nil, true)
        T.check('722: an upgraded factory starts as soon as a new one', after ~= nil and control ~= nil and after <= control, true)
        for _, id in { 'ueb0201', 'ueb0101', 'uel0105' } do
            for _, u in ofArmy(T.army, id) do u:Destroy() end
        end
    end

    FixTests['p7b08_mobilecancel'] = function(T)
        local cx, cz = dry(T, spots, 16)
        local fac = at(T, 'ueb0101', cx, cz)
        WaitTicks(5)
        local p = fac:GetPosition()
        IssueBuildMobile({ fac }, { p[1], p[2], p[3] }, 'uel0105', {})
        T.waitFor(function()
            topUp()
            return fac:GetFocusUnit() ~= nil
        end, 5)
        local started = fac:GetFocusUnit() ~= nil
        WaitTicks(3)
        IssueClearCommands({ fac })
        WaitSeconds(2)
        local left = 0
        for _, u in ofArmy(T.army, 'uel0105') do
            if u:GetFractionComplete() < 1 then left = left + 1 end
        end
        T.note('723: a factory given a mobile build order: begun ' .. tostring(started) .. '; unfinished units left after the cancel: ' .. left)
        if started then
            T.check('723: a cancelled mobile build leaves no unfinished unit', left, 0)
        else
            T.note('723: the factory took no mobile build order: nothing to leave')
        end
        for _, u in ofArmy(T.army, 'uel0105') do u:Destroy() end
        T.clear({ fac })
    end

    FixTests['p7b09_staging'] = function(T)
        local cx, cz = dry(T, spots, 16)
        local st = at(T, 'ueb5202', cx, cz)
        WaitSeconds(1)
        local planes = {}
        for i = 1, 4 do table.insert(planes, at(T, 'uea0102', cx + 15, cz + i * 4)) end
        WaitTicks(5)
        -- hurt and out of fuel, so they stay on the platform while it works on them (a whole one leaves at once)
        for _, p in planes do
            p:SetHealth(p, 1)
            p:SetFuelRatio(0)
        end
        IssueTransportLoad(planes, st)
        local function on(p)
            if p:IsUnitState('Attached') then return true end
            for _, c in st:GetCargo() or {} do if c == p then return true end end
            return false
        end
        -- (the first one docked, a moment for the others: a platform may let one go before the last comes in)
        T.waitFor(function()
            for _, p in planes do
                if on(p) then return true end
            end
            return false
        end, 40)
        WaitTicks(10)
        local docked, held = 0, {}
        for _, p in planes do if on(p) then docked = docked + 1 table.insert(held, p) end end
        st:Kill()
        WaitSeconds(3)
        local free = 0
        for _, p in held do
            if not gone(p) and not p:IsUnitState('Attached') then free = free + 1 end
        end
        T.note('724: ' .. docked .. ' fighters docked; ' .. free .. ' alive and free 3 s after the staging died')
        T.check('724: the set-up: fighters docked', docked > 0, true)
        T.check('724: the docked fighters fly off', free, docked)
        T.clear(planes)
    end
end
