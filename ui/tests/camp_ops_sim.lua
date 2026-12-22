-- [camp] (2026-12-12, builder camp) TEST ONLY: the simulation's side of ui/tests/camp_ops.lua (joined to a scratch copy of
-- the fixes' SimCallbacks.lua, never shipped). CampTest {what, seconds, round}: 'm1' (PR-01), 'rebuild' (PR-02), and the
-- measuring runs 'op2wrecks' / 'op2long' (PR-03's search): the operation's state logged as "CAMP ..." lines.
local function CampBrain(name)
    for _, b in ArmyBrains do
        if b.Name == name then return b end
    end
end
CampTownByUEF = 0
local function CampCheck(what, got, want)
    if got == want then LOG('TEST ok   ' .. what) else LOG('TEST FAIL ' .. what .. ': got ' .. tostring(got) .. ', want ' .. tostring(want)) end
end
local function CampAlive(list)
    local n = 0
    for _, u in list or {} do
        if u and not u:BeenDestroyed() and not u:IsDead() then n = n + 1 end
    end
    return n
end
local function CampCount(list)
    local n = 0
    for _ in list or {} do n = n + 1 end
    return n
end
local function CampHasCat(bp, name)
    for _, c in (bp and bp.Categories) or {} do
        if c == name then return true end
    end
    return false
end
-- every wreck prop on the map (a prop with AssociatedBP): how many, how many carry OBSTRUCTSBUILDING, how many a
-- structure of its own id may be placed on (by the given brain) and how many a different structure may
local function CampWrecks(tag, brain, other)
    local w, obs, own, diff = 0, 0, 0, 0
    local size = ScenarioInfo.size or {1024, 1024}
    for _, e in GetReclaimablesInRect(0, 0, size[1], size[2]) or {} do
        if IsProp(e) and not e:BeenDestroyed() and type(e.AssociatedBP) == 'string' then
            w = w + 1
            if CampHasCat(e:GetBlueprint(), 'OBSTRUCTSBUILDING') then obs = obs + 1 end
            local p = e:GetPosition()
            local id = string.lower(e.AssociatedBP)
            local bp = __blueprints[id]
            if bp and CampHasCat(bp, 'STRUCTURE') and brain:CanBuildStructureAt(id, p) then own = own + 1 end
            if brain:CanBuildStructureAt(other, p) then diff = diff + 1 end
        end
    end
    local dw = __blueprints['/props/defaultwreckage/defaultwreckage_prop.bp']
    LOG(string.format('CAMP %s wrecks %d, OBSTRUCTSBUILDING %d, own structure placeable %d, %s placeable %d; default wreck bp OBSTRUCTSBUILDING %s; option ReforgedMode %s',
        tag, w, obs, own, other, diff, tostring(CampHasCat(dw, 'OBSTRUCTSBUILDING')), tostring((ScenarioInfo.Options or {}).ReforgedMode)))
end
local function CampStructures(brain)
    local done, building = 0, 0
    for _, u in brain:GetListOfUnits(categories.STRUCTURE, false) do
        if u:GetFractionComplete() < 1 then building = building + 1 else done = done + 1 end
    end
    return done, building
end
local function CampOp2(data)
    local loy = CampBrain('Loyalist')
    CampWrecks('round ' .. tostring(data.round) .. ' start:', loy, 'uab1101')
    if data.what == 'op2wrecks' then
        -- the Loyalist base rebuilds its wrecked base (the operation's own M1P1Response, as when its first goal is met)
        import('/maps/X1CA_002/X1CA_002_m1loyalistai.lua').M1P1Response()
        LOG('CAMP the Loyalist base rebuilds M1_Loy_WreckedBase')
    end
    if data.what == 'op2long' then
        -- (an idle player would lose the commander: it is kept alive so the operation runs on)
        for _, u in CampBrain('Player'):GetListOfUnits(categories.COMMAND, false) do
            u:SetCanTakeDamage(false)
            u:SetCanBeKilled(false)
        end
    end
    local seconds = data.seconds or 120
    local t = 0
    local every = data.what == 'op2long' and 60 or 15
    while t < seconds do
        WaitSeconds(every)
        t = t + every
        local line = string.format('CAMP round %s t=%.0f mission %s', tostring(data.round), GetGameTimeSeconds(), tostring(ScenarioInfo.MissionNumber))
        for _, name in {'Player', 'Order', 'QAI', 'Loyalist', 'OrderNeutral'} do
            local b = CampBrain(name)
            if b then
                local d, bld = CampStructures(b)
                line = line .. string.format(' %s %d (structures %d+%d)', name, CampCount(b:GetListOfUnits(categories.ALL, false)), d, bld)
            end
        end
        LOG(line)
        if data.what == 'op2wrecks' then CampWrecks('round ' .. tostring(data.round) .. ' t=' .. t .. ':', loy, 'uab1101') end
    end
    LOG('CAMP end')
end
-- PR-02: a structure of the Loyalists' base (X1CA_002) is killed and another unit's wreck laid on its site too; the
-- other armies are made neutral to the Loyalists so that no fight gets in the way. The base manager must rebuild it:
-- Reforged after reclaiming the other wreck (its own wreck may stay: the rebuild exception), Vanilla as before.
local function CampRebuild(data)
    local loy = CampBrain('Loyalist')
    local li = loy:GetArmyIndex()
    for _, name in {'Player', 'Order', 'QAI', 'OrderNeutral'} do
        local b = CampBrain(name)
        if b then SetAlliance(li, b:GetArmyIndex(), 'Neutral') end
    end
    local reforged = (ScenarioInfo.Options or {}).ReforgedMode ~= 'vanilla'
    local victim = nil
    for _, u in loy:GetListOfUnits(categories.STRUCTURE * categories.TECH1 * categories.ENERGYPRODUCTION, false) do
        if u.UnitName and u:GetFractionComplete() >= 1 then victim = u break end
    end
    CampCheck('PR-02 round ' .. tostring(data.round) .. ': a finished power generator of the Loyalist base', victim ~= nil, true)
    if not victim then return end
    local id = victim:GetUnitId()
    local p = victim:GetPosition()
    local at = {p[1], p[2], p[3]}
    victim:Kill()
    local w = 0
    while not victim:BeenDestroyed() and w < 100 do WaitTicks(1) w = w + 1 end  -- (its death over: the site free)
    WaitTicks(2)
    local other = CreateUnitHPR('ual0201', li, at[1], at[2], at[3], 0, 0, 0)
    local foreign = other:CreateWreckageProp(0)
    other:Destroy()
    CampCheck('PR-02: a foreign wreck is made', foreign ~= nil, true)
    WaitTicks(2)
    local placeable = loy:CanBuildStructureAt(id, at)
    LOG(string.format('CAMP round %s rebuild %s at %.1f, %.1f: placeable with the other wreck on it %s', tostring(data.round), id, at[1], at[3], tostring(placeable)))
    -- [wreck2] (PR-42) a site where only a wreck is in the way is taken in both modes; in Reforged the build reclaims it first
    CampCheck('PR-02: another unit\'s wreck on the site does not refuse the placement', placeable, true)
    local rebuilt, cleared = nil, false
    local t = 0
    while t < (data.seconds or 480) and not rebuilt do
        WaitSeconds(5)
        t = t + 5
        for _, u in GetUnitsInRect(at[1] - 0.5, at[3] - 0.5, at[1] + 0.5, at[3] + 0.5) or {} do
            if not u:IsDead() and u:GetUnitId() == id and u:GetArmy() == li then rebuilt = u end
        end
        cleared = not foreign or foreign:BeenDestroyed()
    end
    LOG(string.format('CAMP round %s rebuild: started %s after %d s, the other wreck gone %s', tostring(data.round), tostring(rebuilt ~= nil), t, tostring(cleared)))
    CampCheck('PR-02 round ' .. tostring(data.round) .. ': the base manager rebuilds the structure on its site', rebuilt ~= nil, true)
    if reforged then
        CampCheck('PR-02 round ' .. tostring(data.round) .. ': Reforged: the other wreck was reclaimed first', cleared, true)
    end
end
Callbacks.CampTest = function(data)
    if data.what == 'rebuild' then
        ForkThread(CampRebuild, data)
        return
    end
    if string.sub(data.what or '', 1, 3) == 'op2' then
        ForkThread(CampOp2, data)
        return
    end
    ForkThread(function()
        local what = data.what or ''
        LOG('CAMP start ' .. what .. ' game time ' .. string.format('%.1f', GetGameTimeSeconds()) .. ' mission ' .. tostring(ScenarioInfo.MissionNumber))
        if what == 'm1' then
            for _, nm in {} do local orig = _G[nm]; _G[nm] = function(a, b, r) LOG('CAMP ' .. nm .. ' ' .. tostring(a) .. ' ' .. tostring(b) .. ' ' .. tostring(r) .. ' at ' .. string.format('%.1f', GetGameTimeSeconds()) .. ' ' .. tostring(debug and debug.traceback and debug.traceback('', 2))); return orig(a, b, r) end end
            -- the first mission's goal: every Order factory gone
            local order = CampBrain('Order')
            local n = 0
            for _, u in order:GetListOfUnits(categories.FACTORY, false) do u:Kill(); n = n + 1 end
            LOG('CAMP killed ' .. n .. ' Order factories')
            -- [fix-camp2] every UEF ueb2303 artillery's aimed target, every half second, last 12 samples (PR-51 stray shell)
            CampAim = {}
            ForkThread(function()
                while true do
                    for _, u in CampBrain('UEF'):GetListOfUnits(categories.STRUCTURE * categories.ARTILLERY, false) do
                        if u:GetUnitId() == 'ueb2303' and not u:IsDead() then
                            pcall(function()
                                local w = u:GetWeapon(1)
                                local tp = w:GetCurrentTargetPos()
                                local tg = w:GetCurrentTarget()
                                local list = CampAim[u] or {}
                                CampAim[u] = list
                                table.insert(list, { GetGameTimeSeconds(), tp and tp[1], tp and tp[3], tg and tg.GetUnitId and tg:GetUnitId() })
                                if table.getn(list) > 12 then table.remove(list, 1) end
                            end)
                        end
                    end
                    WaitTicks(5)
                end
            end)
            -- the town's buildings as the second mission makes them: who kills each, and when
            ForkThread(function()
                -- PR-01: the operation's armies as its save sets them: the UEF and the town's Civilians name no relation
                local uef, civ = CampBrain('UEF'):GetArmyIndex(), CampBrain('Civilians'):GetArmyIndex()
                CampCheck('PR-01: the UEF is no enemy of the town (Civilians)', IsEnemy(uef, civ) or IsEnemy(civ, uef), false)
                CampCheck('PR-51: the UEF and the town are allies (its shells pass the town)', IsAlly(uef, civ) and IsAlly(civ, uef), true)
                CampCheck('PR-01: the player and the town stay allies', IsAlly(CampBrain('Player'):GetArmyIndex(), civ), true)
                CampCheck('PR-01: the Order and the town stay enemies', IsEnemy(CampBrain('Order'):GetArmyIndex(), civ), true)
                while not ScenarioInfo.M2CivilianBuildings do WaitTicks(1) end
                local made = GetGameTimeSeconds()
                ForkThread(function()
                    while GetGameTimeSeconds() - made < 90 do WaitSeconds(1) end
                    CampCheck('PR-01: no town building killed by the UEF', CampTownByUEF, 0)
                    local alive = CampAlive(ScenarioInfo.M2CivilianBuildings)
                    LOG('CAMP town ' .. alive .. ' of ' .. CampCount(ScenarioInfo.M2CivilianBuildings) .. ' standing 90 s after it was made')
                    CampCheck('PR-01: the town still stands 90 s after it was made (the cinematic over, the player can act)', alive >= 20, true)
                    CampCheck('PR-01: the map expanded for the second mission', ScenarioInfo.MapData.PlayableRect[2], 280)
                    CampCheck('PR-01: the operation goes on', not ScenarioInfo.OpComplete and ScenarioInfo.M2P1 ~= nil and ScenarioInfo.M2P1.Active, true)
                end)
                for _, u in ScenarioInfo.M2CivilianBuildings do
                    if u and not u:IsDead() then
                        local was = u.OnKilled
                        LOG(string.format('CAMP town building %s health %.0f/%.0f', u:GetUnitId(), u:GetHealth(), u:GetMaxHealth()))
                        local wasDamage = u.OnDamage
                        u.OnDamage = function(self, instigator, amount, vector, damageType)
                            if instigator and instigator.GetArmy and instigator:GetArmy() == CampBrain('UEF'):GetArmyIndex() then
                                local ip = instigator:GetPosition(); local sp = self:GetPosition()
                                local order = 0
                                for _, o in GetUnitsInRect(sp[1] - 12, sp[3] - 12, sp[1] + 12, sp[3] + 12) or {} do if o.GetArmy and o:GetArmy() == CampBrain('Order'):GetArmyIndex() then order = order + 1 end end
                                LOG(string.format('CAMP UEF damage %s on %s: %.0f %s at %.1f, from %.0f away, Order units within 12: %d, instigator is a %s', tostring(instigator:GetUnitId()), tostring(self:GetUnitId()), amount, tostring(damageType), GetGameTimeSeconds(), VDist2(ip[1], ip[3], sp[1], sp[3]), order, tostring(instigator.Weapon and 'unit' or 'proj')))
                                if instigator:GetUnitId() == 'ueb2303' then
                                    for _, a in CampAim[instigator] or {} do
                                        if a[2] then LOG(string.format('CAMP ueb2303 aim at %.1f: %s at %.0f,%.0f, %.1f from the building (%.0f,%.0f)', a[1], tostring(a[4]), a[2], a[3], VDist2(a[2], a[3], sp[1], sp[3]), sp[1], sp[3])) end
                                    end
                                    pcall(function()
                                        local w = instigator:GetWeapon(1)
                                        local tg = w:GetCurrentTarget()
                                        local tp = w:GetCurrentTargetPos()
                                        local sp = self:GetPosition()
                                        LOG(string.format('CAMP ueb2303 shell on %s: weapon target %s (army %s) at %s, the building at %.0f,%.0f, %s from it', tostring(self:GetUnitId()), tostring(tg and tg.GetUnitId and tg:GetUnitId()), tostring(tg and tg.GetArmy and tg:GetArmy()), tp and string.format('%.0f,%.0f', tp[1], tp[3]) or 'nil', sp[1], sp[3], tp and string.format('%.1f', VDist2(tp[1], tp[3], sp[1], sp[3])) or '?'))
                                    end)
                                end
                            end
                            return wasDamage(self, instigator, amount, vector, damageType)
                        end
                        u.OnKilled = function(self, instigator, kind, overkill)
                            local by = instigator and instigator.GetUnitId and instigator:GetUnitId() or tostring(instigator)
                            local army = instigator and instigator.GetArmy and instigator:GetArmy() or -1
                            LOG(string.format('CAMP town building %s killed at %.1f by %s (army %d) %s, NIS %s', self:GetUnitId(), GetGameTimeSeconds(), tostring(by), army, tostring(kind), tostring(ScenarioInfo.OpEnded)))
                            if army == CampBrain('UEF'):GetArmyIndex() then CampTownByUEF = CampTownByUEF + 1 end
                            return was(self, instigator, kind, overkill)
                        end
                    end
                end
            end)
        end
        for i, b in ArmyBrains do LOG('CAMP army ' .. i .. ' ' .. tostring(b.Name)) end
        local seconds = data.seconds or 300
        local t = 0
        while t < seconds do
            WaitSeconds(5)
            t = t + 5
            local r = ScenarioInfo.MapData.PlayableRect
            local p = ScenarioInfo.M2P1
            LOG(string.format('CAMP t=%.0f mission %s rect %s town %s/%s M2P1 %s ended %s', GetGameTimeSeconds(),
                tostring(ScenarioInfo.MissionNumber), r and string.format('%d,%d,%d,%d', r[1], r[2], r[3], r[4]) or 'nil',
                tostring(CampAlive(ScenarioInfo.M2CivilianBuildings)), tostring(CampCount(ScenarioInfo.M2CivilianBuildings)),
                p and (p.Active and 'active' or 'done') or 'none', tostring(ScenarioInfo.OpEnded)) ..
                ' enemy UEF>Civ ' .. tostring(IsEnemy(CampBrain('UEF'):GetArmyIndex(), CampBrain('Civilians'):GetArmyIndex())) .. ' Civ>UEF ' .. tostring(IsEnemy(CampBrain('Civilians'):GetArmyIndex(), CampBrain('UEF'):GetArmyIndex())) .. ' units civ ' .. CampCount(CampBrain('Civilians'):GetListOfUnits(categories.ALL, false)) .. ' uef ' .. CampCount(CampBrain('UEF'):GetListOfUnits(categories.ALL, false)) .. ' order ' .. CampCount(CampBrain('Order'):GetListOfUnits(categories.ALL, false)))
        end
        CampCheck('PR-51: no town building killed by the UEF over the whole run', CampTownByUEF, 0)
        LOG('CAMP end')
    end)
end
