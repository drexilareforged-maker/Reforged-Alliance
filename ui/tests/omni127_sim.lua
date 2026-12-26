-- (ours, 2026-12-26; TODO 127) test callback Omni127: when does a tier 3 radar really show things? Per case a target of another army
-- stands 110 cells from the radar; "seen" = the target is on the army's omni.
Callbacks.Omni127 = function(data)
    ForkThread(function()
        local a, b = data.a, data.b
        local A, B = GetArmyBrain(a), GetArmyBrain(b)
        SetAlliance(a, b, 'Enemy')
        local feed = true     -- false: the army's energy is held at 0
        ForkThread(function() while true do
            A:GiveResource('MASS', 100000)
            if feed then A:GiveResource('ENERGY', 1000000) else A:TakeResource('ENERGY', A:GetEconomyStored('ENERGY')) end
            WaitTicks(1)
        end end)
        local sx, sz = GetMapSize()
        local function spot(x, z) return { x, GetSurfaceHeight(x, z), z } end
        local home = A:GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local cx, cz = sx * 0.5, sz * 0.5
        local d = VDist2(cx, cz, home[1], home[3])
        local ux, uz = (cx - home[1]) / d, (cz - home[3]) / d
        local site = spot(math.floor(home[1] + ux * 40) + 0.5, math.floor(home[3] + uz * 40) + 0.5)
        local tpos = spot(site[1] + ux * 110, site[3] + uz * 110)
        local target = CreateUnitHPR('uel0101', b, tpos[1], tpos[2], tpos[3], 0, 0, 0)
        target:SetCanTakeDamage(false)
        IssueClearCommands({ target })
        local function seen(army)
            local blip = target:GetBlip(army or a)
            return blip and not blip:BeenDestroyed() and blip:IsOnOmni(army or a) or false
        end
        local function omniOf(army)
            for _, u in GetArmyBrain(army):GetListOfUnits(categories.OMNI * categories.STRUCTURE, false) do
                if not u:IsDead() and not u:IsBeingBuilt() then return u end
            end
        end
        -- waits until the state `want` holds; the ticks it took, or nil
        local function till(want, limit, army)
            for t = 0, limit do
                if seen(army) == want then return t end
                WaitTicks(1)
            end
        end
        local function why(u)
            local t = {}
            for k, v in (u and u.ReforgedIntelOff and u.ReforgedIntelOff.Omni) or {} do table.insert(t, k .. '=' .. v) end
            return table.concat(t, ',') .. (u and u:IsIntelEnabled('Omni') and ' on' or ' off')
        end
        local function clear()
            feed = true
            for _, army in { a, data.c } do
                for _, u in GetArmyBrain(army):GetListOfUnits(categories.INTELLIGENCE * categories.STRUCTURE, false) do u:Destroy() end
                for _, u in GetArmyBrain(army):GetListOfUnits(categories.ENGINEER * categories.MOBILE - categories.COMMAND, false) do u:Destroy() end
            end
            WaitTicks(60)
        end
        local bp = { '104', '201' }
        local function make(id) return CreateUnitHPR(id, a, site[1], site[2], site[3], 0, 0, 0) end
        local function report(name, t, u, limit) LOG('TEST ' .. (t and t <= limit and 'ok   ' or 'FAIL ') .. name .. ': ' .. tostring(t) .. ' ticks (limit ' .. limit .. '), reasons ' .. why(u)) end
        WaitTicks(50)
        for _, f in { 'e', 'a', 'r' } do
            local T3, T2 = 'u' .. f .. 'b3104', 'u' .. f .. 'b3201'
            clear() local u = make(T3) report(f .. ' finished', till(true, 600), u, 100)
            clear() u = make(T2) WaitTicks(20) IssueUpgrade({ u }, T3)
            for i = 1, 6000 do if omniOf(a) then break end u:SetBuildRate(4000) WaitTicks(1) end
            report(f .. ' upgraded from T2', till(true, 600), omniOf(a), 100)
            -- a short stall
            local o = omniOf(a) feed = false local offT = till(false, 200) feed = true
            LOG('TEST note: ' .. f .. ' stall: off after ' .. tostring(offT)) report(f .. ' back after a stall', till(true, 900), o, 100)
            -- a stall every 5 seconds, six times (an overcharge, a burst of building)
            for i = 1, 6 do feed = false WaitTicks(8) feed = true WaitTicks(42) end
            LOG('TEST note: ' .. f .. ' six short stalls, 5 s apart: seen at the end ' .. tostring(seen()) .. ' ' .. why(o)) report(f .. ' back after six stalls', till(true, 900), o, 100)
            -- switched off and on by the player, with and without a stall in it
            o:SetScriptBit('RULEUTC_IntelToggle', true) WaitTicks(20) feed = false WaitTicks(20) o:SetScriptBit('RULEUTC_IntelToggle', false) WaitTicks(20) feed = true
            report(f .. ' toggled round a stall', till(true, 900), o, 100)
            -- the T2 radar switched off, then upgraded
            clear() u = make(T2) WaitTicks(20) u:SetScriptBit('RULEUTC_IntelToggle', true) WaitTicks(10) IssueUpgrade({ u }, T3)
            for i = 1, 6000 do if omniOf(a) then break end u:SetBuildRate(4000) WaitTicks(1) end
            report(f .. ' upgraded while switched off', till(true, 600), omniOf(a), 100)
            -- finished during a stall
            clear() u = make(T2) WaitTicks(20) IssueUpgrade({ u }, T3) WaitTicks(20)
            for i = 1, 6000 do if omniOf(a) then break end u:SetBuildRate(4000) if u:GetWorkProgress() > 0.9 then feed = false WaitTicks(12) feed = true end WaitTicks(1) end
            report(f .. ' finished round a stall', till(true, 900), omniOf(a), 100)
            -- built by an engineer
            clear() local e = CreateUnitHPR('u' .. f .. 'l0309', a, site[1] - 8, site[2], site[3], 0, 0, 0) e:SetBuildRate(4000)
            IssueBuildMobile({ e }, site, T3, {})
            for i = 1, 6000 do if omniOf(a) then break end WaitTicks(1) end
            report(f .. ' built by an engineer', till(true, 600), omniOf(a), 100)
            -- given to an ally, whose energy is fine, while the giver stalls
            SetAlliance(a, data.c, 'Ally') SetAlliance(b, data.c, 'Enemy')
            feed = false WaitTicks(15) local g = ChangeUnitArmy(omniOf(a), data.c) feed = true
            for i = 1, 5 do GetArmyBrain(data.c):GiveResource('ENERGY', 100000) WaitTicks(1) end
            g = omniOf(data.c) report(f .. ' given to an ally', till(true, 900, data.c), g, 100)
        end
        LOG('TEST omni127 end')
        Sync.Omni127Done = true
    end)
end
