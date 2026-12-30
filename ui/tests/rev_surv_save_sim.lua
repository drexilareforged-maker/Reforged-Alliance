-- (ours, 2026-12-30) The simulation's side of survsurprise109.lua. TEST ONLY. Options of the game:
--   S109Limit    game seconds of the test
--   S109Reap     'on': every wave unit is killed 5 s after it was made (perfect defenders); the first commander takes no damage
--   S109Clock    minutes put on the mode's clock (Tuning.ClockAdd), as if the game had run so long
--   S109Base     '6' | '10' | '15': the base a player usually has at that minute, round the first army's start
--   S109Targets  what each squad of the waves goes for first is noted
--   S109EdgeKill the long game's site near the map's edge is destroyed 100 s after it was built
--   S109Cap      the most wave units alive (Tuning.Cap): at the limit no surprise comes
--   S109Dead     at this second the first army's commander is killed (a game with several players goes on)
--   S109BaseArmy the army that gets the base (1)
--   S109Kind     drop | beetle | tml | commander | edge: this surprise is made at 20 s, and nothing by itself
-- Everything begins at a fixed tick, so two runs of the same game are the same step by step.
Callbacks.RevSurv = function()
    local o = ScenarioInfo.Options
    local Sv = import('/moho64ui/reforged/survival_sim.lua')
    local function Alive(u) return u and not u.Dead and not u:BeenDestroyed() end
    local limit = (tonumber(o.S109Limit) or 600) * 10
    ForkThread(function()
        while GetGameTick() < 150 do WaitTicks(1) end
        local S = Sv.State
        local brain = ArmyBrains[1]
        local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
        if o.S109Cap then Sv.Tuning.Cap = tonumber(o.S109Cap) end
        if o.S109Dead then
            ForkThread(function()
                while GetGameTick() < tonumber(o.S109Dead) * 10 do WaitTicks(5) end
                cdr:SetCanTakeDamage(true)
                cdr:Kill()
                WaitTicks(50)
                LOG('TEST ' .. (brain:IsDefeated() and 'ok   ' or 'FAIL ') .. 'the first player is out of the game')
            end)
        end
        if o.S109Clock then Sv.Tuning.ClockAdd = tonumber(o.S109Clock) * 60 end
        if o.S109Reap == 'on' then
            cdr:SetCanTakeDamage(false)
            ForkThread(function()
                while not IsGameOver() do
                    WaitTicks(10)
                    for _, u in S.units do if Alive(u) and u.ReforgedWave and GetGameTick() - u.SvBorn >= 50 then u:Kill() end end
                end
            end)
        end
        if o.S109Targets then cdr:SetCanTakeDamage(false) end   -- (a lost game would stand still before the test is done)
        local base = {}
        if o.S109Base then
            local minute = tonumber(o.S109Base)
            local list = { 'ueb0101', 'ueb0101', 'ueb1101', 'ueb1101', 'ueb1101', 'ueb1101', 'ueb1101', 'ueb1101', 'ueb1103', 'ueb1103', 'ueb1103', 'ueb1103', 'ueb1105',
                'ueb2101', 'ueb2101', 'ueb2104', 'ueb2104', 'uel0201', 'uel0201', 'uel0201', 'uel0201', 'uel0201', 'uel0201', 'uel0105', 'uel0105', 'uel0105', 'uel0105' }
            local function More(t) for _, id in t do table.insert(list, id) end end
            if minute >= 10 then More({ 'ueb1202', 'ueb1202', 'ueb1105', 'ueb2301', 'ueb2301', 'ueb2101', 'ueb2101', 'ueb2104', 'uel0201', 'uel0201', 'uel0201', 'uel0201', 'uel0201', 'uel0201' }) end
            if minute >= 15 then More({ 'ueb1201', 'ueb1104', 'ueb4202', 'ueb4201', 'ueb2204', 'ueb2204', 'uel0202', 'uel0202', 'uel0202', 'uel0202', 'uel0202', 'uel0202' }) end
            local owner = ArmyBrains[tonumber(o.S109BaseArmy) or 1]
            local p = owner:GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
            for i, id in list do
                local r, a = 9 + 3.6 * math.sqrt(i), i * 2.39996
                local x, z = S.clamp(p[1] + r * math.cos(a), p[3] + r * math.sin(a))
                local ok, u = pcall(CreateUnitHPR, id, owner.Name, x, GetTerrainHeight(x, z), z, 0, 0, 0)
                if ok and u then table.insert(base, u) end
            end
            brain:GiveResource('ENERGY', 4000)
        end
        local kind, launched = o.S109Kind, nil
        local U = import('/moho64ui/reforged/survival_units.lua')
        while GetGameTick() < 200 do WaitTicks(1) end
        local foes = {}
        if kind then
            launched = GetGameTick()
            local ok = import('/moho64ui/reforged/survival_surprises.lua').Do(S, kind)
            LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. 'surprise ' .. kind .. ' made: ' .. tostring(ok))
        end
        if o.S109Wreck then
            -- what a tank's wreck is worth, by its wave
            local X = import('/moho64ui/reforged/survival_surprises.lua')
            local mass = {}
            for i, w in { 14, 15, 20, 40 } do
                local u = CreateUnitHPR('uel0303', S.armies[1].Name, S.gates[1].x, GetTerrainHeight(S.gates[1].x, S.gates[1].z), S.gates[1].z, 0, 0, 0)
                X.LessWreck(u, w)
                mass[i] = u:CreateWreckageProp(0).MassReclaim
                u:Destroy()
            end
            LOG(string.format('TEST %s a wreck of wave 14, 15, 20, 40: %.0f, %.0f, %.0f, %.0f mass', mass[2] < mass[1] and mass[3] < mass[2] and math.abs(mass[4] - mass[1] / 2) < 1 and 'ok  ' or 'FAIL', mass[1], mass[2], mass[3], mass[4]))
        end
        local least, seen = 1, {}
        while GetGameTick() < limit and not IsGameOver() do
            WaitTicks(10)
            if Alive(cdr) then least = math.min(least, cdr:GetHealth() / cdr:GetMaxHealth()) else least = 0 end
            for _, a in S.armies do
                for _, u in a:GetListOfUnits(categories.ALLUNITS, false) or {} do
                    if u.SvSurprise and not seen[u:GetEntityId()] then seen[u:GetEntityId()] = u; table.insert(foes, u) end
                end
            end
            if o.S109EdgeKill then
                -- the site near the map's edge falls 100 s after it stood up: the next one comes after a rest
                local p = S.surprise and S.surprise.edge
                if p and p.state == 'active' and GetGameTick() - p.born >= 1000 then
                    for _, u in p.guns do if Alive(u) then u:Kill() end end
                end
            end
            if o.S109Targets then
                -- what each squad goes for first
                for _, sq in S.squads do
                    if sq.target and Alive(sq.target.u) and not sq.told then
                        sq.told = true
                        LOG(string.format('TEST note: squad %d (%s, wave %d) goes for a %s', sq.id, sq.class, sq.wave, tostring(sq.target.u:GetUnitId())))
                    end
                end
            end
            if base[1] and not kind and math.mod(GetGameTick(), 1500) < 10 then
                local n = 0
                for _, u in base do if not Alive(u) then n = n + 1 end end
                LOG(string.format('TEST note: at tick %d the base has lost %d of %d', GetGameTick(), n, table.getn(base)))
            end
            if o.S109Dead and math.mod(GetGameTick(), 300) < 10 then   -- (who is hurt by what is near)
                local t = {}
                for i, b in S.players do
                    local c = b:GetListOfUnits(categories.COMMAND, false)[1]
                    if Alive(c) then
                        local p, near = c:GetPosition(), {}
                        for _, a in S.armies do
                            for _, u in a:GetUnitsAroundPoint(categories.ALLUNITS, p, 45, 'Ally') or {} do if u:GetArmy() == a:GetArmyIndex() then table.insert(near, u:GetUnitId()) end end
                        end
                        table.insert(t, string.format('%d: %d%% (%s)', i, 100 * c:GetHealth() / c:GetMaxHealth(), table.concat(near, ' ')))
                    end
                end
                LOG(string.format('TEST note: tick %d commanders %s', GetGameTick(), table.concat(t, ', ')))
            end
            if kind and math.mod(GetGameTick(), 300) < 10 then
                local t = {}
                for _, u in foes do if Alive(u) then local p = u:GetPosition(); table.insert(t, string.format('%s(%d,%d)%d%%', u:GetUnitId(), p[1], p[3], 100 * u:GetHealth() / u:GetMaxHealth())) end end
                LOG(string.format('TEST note: tick %d: %s', GetGameTick(), table.concat(t, ' ')))
                -- (what one that stands still is about)
                for _, u in foes do
                    if Alive(u) and u.SvBorn and EntityCategoryContains(categories.LAND * categories.MOBILE, u) then
                        local p, w = u:GetPosition(), {}
                        if u.S109At and math.abs(u.S109At[1] - p[1]) + math.abs(u.S109At[3] - p[3]) < 1 then
                            for i = 1, u:GetWeaponCount() do
                                local wp = u:GetWeapon(i)
                                local tg = wp:GetCurrentTarget()
                                table.insert(w, tostring(wp:GetBlueprint().Label) .. '=' .. tostring(tg and tg.GetUnitId and Alive(tg) and tg:GetUnitId() or tg and 'thing' or '-') .. (tg and tg.GetPosition and math.floor(VDist2(p[1], p[3], tg:GetPosition()[1], tg:GetPosition()[3])) or ''))
                            end
                            local sq
                            for _, q in S.squads do for _, v in q.units do if v == u then sq = q end end end
                            local tp = sq and sq.target and sq.target.pos
                            LOG(string.format('TEST note: %s stands at (%d, %d): idle %s, moving %s, attacking %s, orders %d; %s; squad target %s at (%d, %d)', u:GetUnitId(), p[1], p[3], tostring(u:IsIdleState()), tostring(u:IsUnitState('Moving')),
                                tostring(u:IsUnitState('Attacking')), table.getn(u:GetCommandQueue()), table.concat(w, ' '), tostring(tp and sq.target.u and Alive(sq.target.u) and sq.target.u:GetUnitId()), tp and tp[1] or 0, tp and tp[3] or 0))
                        end
                        u.S109At = { p[1], p[2], p[3] }
                    end
                end
            end
        end
        local lost, whole, gone = 0, 0, {}
        for _, u in base do
            local c = 0
            pcall(function() c = U.Cost(u:GetUnitId()) end)
            if not Alive(u) then lost = lost + 1; table.insert(gone, tostring(u.UnitId or (u.GetUnitId and '?'))) end
        end
        local left = 0
        for _, u in foes do if Alive(u) then left = left + 1 end end
        LOG(string.format('TEST note: base of minute %s against %s: %d of %d lost, the commander at least at %d%%; of %d surprise units %d left; mass lost %d', tostring(o.S109Base), tostring(kind),
            lost, table.getn(base), least * 100, table.getn(foes), left, Sv.Api().PlayerStat(S, 'Units_MassValue_Lost')))
        if kind and o.S109Base then
            LOG('TEST ' .. (Alive(cdr) and least > 0.4 and 'ok   ' or 'FAIL ') .. 'the commander lives: ' .. math.floor(least * 100) .. '%')
            LOG('TEST ' .. (lost < table.getn(base) / 2 and 'ok   ' or 'FAIL ') .. 'less than half of the base lost: ' .. lost .. ' of ' .. table.getn(base))
        end
        if not o.S109News then LOG('TEST done at tick ' .. GetGameTick()) end
    end)
end
