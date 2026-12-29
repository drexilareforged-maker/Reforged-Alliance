-- (ours, 2026-12-29; TODO 243) callback Stall243: every unit whose intel needs energy is finished while the army's energy is empty. Its own
-- OnStopBeingBuilt must come to its end, its intel goes dark within a second, and works again when there is energy.
Callbacks.Stall243 = function(data)
    ForkThread(function()
        local fails, brain, empty = 0, GetArmyBrain(1), true
        local function Check(what, ok, got) if not ok then fails = fails + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(got)) end
        local h = brain:GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        ForkThread(function() while true do
            if empty then brain:TakeResource('ENERGY', brain:GetEconomyStored('ENERGY')) else brain:GiveResource('ENERGY', 100000) end
            WaitTicks(1)
        end end)
        local first = CreateUnitHPR('ueb3101', 1, h[1] + 20, h[2], h[3] + 20, 0, 0, 0)
        WaitSeconds(12)
        Check('the army is short of energy', not first:IsIntelEnabled('Radar'), 'radar ' .. tostring(first:IsIntelEnabled('Radar')))
        local uses = import('/lua/sim/Unit.lua').ReforgedIntelUsesEnergy
        local ids, units, Kinds = {}, {}, { 'Radar', 'Sonar', 'Omni', 'RadarStealth', 'SonarStealth', 'RadarStealthField', 'SonarStealthField', 'Cloak', 'CloakField', 'Spoof', 'Jammer' }
        for id, bp in __blueprints do
            if type(id) == 'string' and string.len(id) == 7 and bp.Physics and bp.Economy and bp.Intel and uses(bp) and not (bp.Physics.MotionType == 'RULEUMT_Air') then table.insert(ids, id) end
        end
        table.sort(ids)
        for i, id in ids do
            local x, z = h[1] - 40 + 12 * math.mod(i, 9), h[3] - 40 + 12 * math.floor(i / 9)
            local ok, u = pcall(CreateUnitHPR, id, 1, x, GetSurfaceHeight(x, z), z, 0, 0, 0)
            if ok and u then
                units[id] = { u = u, on = {} }
                -- (what works at the very moment it is made)
                for _, k in Kinds do if u:IsIntelEnabled(k) then units[id].on[k] = true end end
            end
            WaitTicks(1)
        end
        WaitSeconds(1)
        -- (the three whose scripts turn dishes: the rotators exist and stand)
        for id, r in { urb3101 = 'Dish1Rotator', urb3104 = 'MainRotator' } do
            local e = units[id]
            Check(id .. ' is made and has its rotator', e and not e.u:BeenDestroyed() and e.u[r] ~= nil, e and tostring(e.u[r]))
        end
        local bad, n = {}, 0
        for _, id in ids do local e = units[id] if e and not e.u:BeenDestroyed() then
            n = n + 1
            for k, _ in e.on do if not (e.u.ReforgedIntelAlways and e.u.ReforgedIntelAlways[k]) and e.u:IsIntelEnabled(k) then table.insert(bad, id .. ' ' .. k) end end
        end end
        Check('of ' .. n .. ' kinds none has intel without energy', table.getn(bad) == 0, table.concat(bad, ', '))
        empty = false
        WaitSeconds(20)
        local dark = {}
        for _, id in ids do local e = units[id] if e and not e.u:BeenDestroyed() then
            for k, _ in e.on do if not e.u:IsIntelEnabled(k) then table.insert(dark, id .. ' ' .. k) end end
        end end
        Check('with energy all of it works again', table.getn(dark) == 0, table.concat(dark, ', '))
        LOG('TEST done: ' .. fails .. ' failed') Sync.Stall243Done = true
    end)
end
