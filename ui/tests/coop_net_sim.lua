-- [coop] (TODO 265) TEST ONLY: the simulation's side of coop_net.lua, joined to a scratch SimCallbacks.lua. Several players in a
-- campaign mission: what stands, who commands what, and the mission's active main objectives fulfilled as a player could.
local CoopTargets = {}
do
    local O = import('/lua/SimObjectives.lua')
    for _, name in {'Kill', 'KillOrCapture', 'CategoriesInArea', 'Capture', 'Protect', 'Basic', 'Timer', 'SpecificUnitsInArea', 'Locate'} do
        local kind, make = name, O[name]
        O[kind] = function(a, b, c, d, e, f)
            local o = make(a, b, c, d, e, f)
            table.insert(CoopTargets, {kind = kind, type = a, objective = o, target = type(f) == 'table' and f or e, title = c})
            return o
        end
    end
end
local function CoopLook(tag)
    local L = ListArmies()
    for i, n in L do
        local rel = ''
        for j in L do rel = rel .. (i == j and '-' or IsAlly(i, j) and 'A' or IsEnemy(i, j) and 'E' or 'n') end
        local b = ArmyBrains[i]
        local now = {}
        for _, s in ReforgedArmySources(i - 1) or {} do table.insert(now, tostring(s + 1)) end
        local cdr = b:GetListOfUnits(categories.COMMAND, false)
        LOG(string.format('COOP %s army %d %s (%s) %s sources %s units %d commanders %d%s cap %s', tag, i, n, tostring(b.Nickname), rel, table.concat(now, '+'),
            table.getn(b:GetListOfUnits(categories.ALLUNITS, false)), table.getn(cdr),
            cdr[1] and string.format(' %s at %.0f, %.0f', cdr[1]:GetUnitId(), cdr[1]:GetPosition()[1], cdr[1]:GetPosition()[3]) or '', tostring(GetArmyUnitCap(i))))
    end
    LOG('COOP ' .. tag .. ' mission ' .. tostring(ScenarioInfo.MissionNumber) .. ', focus for scripts ' .. tostring(GetFocusArmy()) .. ', replay ' .. tostring(SessionIsReplay()))
end
Callbacks.CoopLook = function(data) CoopLook(tostring(data.tag)) end
Callbacks.CoopWho = function(data)
    local u = GetEntityById(data.id)
    LOG('COOP who: source ' .. tostring(GetCurrentCommandSource()) .. ' asks for ' .. tostring(u and u:GetUnitId()) .. ' of army ' .. tostring(u and u:GetArmy())
        .. ', allowed ' .. tostring(u and OkayToMessWithArmy(u:GetArmy())))
    if not u then return end
    -- (what it then has to do, and what its weapons aim at: an attack move stops to fight)
    ForkThread(function()
        for i = 1, 8 do
            WaitTicks(5)
            if u:IsDead() then return end
            local text = ''
            for _, c in u:GetCommandQueue() or {} do text = text .. ' ' .. tostring(c.commandType) .. (c.x and string.format('(%.0f, %.0f)', c.x, c.z) or '') end
            for w = 1, u:GetWeaponCount() do
                local t = u:GetWeapon(w):GetCurrentTarget()
                if t then text = text .. ', weapon ' .. w .. ' at ' .. tostring(t.GetUnitId and t:GetUnitId()) .. string.format(' %.0f away', VDist3(t:GetPosition(), u:GetPosition())) end
            end
            LOG('COOP orders at tick ' .. GetGameTick() .. ':' .. text)
            -- (who stands in its way)
            if i == 1 or i == 8 then
                local p, near = u:GetPosition(), ''
                for _, o in GetUnitsInRect(Rect(p[1] - 16, p[3] - 10, p[1] + 10, p[3] + 10)) or {} do
                    if o ~= u then near = near .. string.format(' %s of %d at %.0f, %.0f', o:GetUnitId(), o:GetArmy(), o:GetPosition()[1], o:GetPosition()[3]) end
                end
                LOG('COOP near it:' .. near)
            end
        end
    end)
end
-- (an idle player would lose their commander while the test waits)
Callbacks.CoopProtect = function()
    for i, b in ArmyBrains do
        if ListArmies()[i] == 'Player' or string.sub(ListArmies()[i], 1, 4) == 'Coop' then
            for _, u in b:GetListOfUnits(categories.COMMAND, false) do u:SetCanTakeDamage(false) u:SetCanBeKilled(false) end
        end
    end
end
-- the active main objectives: their targets destroyed
Callbacks.CoopFulfil = function()
    for _, t in CoopTargets do
        if t.type == 'primary' and t.objective.Active then
            local n = 0
            if t.kind == 'Kill' or t.kind == 'KillOrCapture' then
                for _, u in t.target.Units or {} do if not u:IsDead() then u:SetCanBeKilled(true) u:Kill() n = n + 1 end end
            elseif t.kind == 'CategoriesInArea' then
                for _, r in t.target.Requirements or {} do
                    if r.CompareOp == '<=' then
                        for _, u in GetUnitsInRect(r.Rect) or {} do
                            if not u:IsDead() and u:GetArmy() == r.ArmyIndex and EntityCategoryContains(r.Category, u) then u:SetCanBeKilled(true) u:Kill() n = n + 1 end
                        end
                    end
                end
            end
            LOG('COOP fulfil ' .. t.kind .. ' ' .. tostring(t.title) .. ': ' .. n .. ' destroyed at tick ' .. GetGameTick())
        end
    end
end
Callbacks.CoopExpect = function(data)
    local done, all = 0, 0
    for _, t in CoopTargets do
        if t.type == 'primary' then all = all + 1 if t.objective.Complete or not t.objective.Active then done = done + 1 end end
    end
    local ok = done >= 1
    LOG((ok and 'TEST ok   ' or 'TEST FAIL ') .. 'main objectives reached: ' .. done .. ' of ' .. all .. ' so far, mission ' .. tostring(ScenarioInfo.MissionNumber) .. ' at tick ' .. GetGameTick())
end
-- (TODO 340) an army for each player: the limit, the counting, a partner's commander killed
local function CoopCheck(what, got, want)
    LOG((got == want and 'TEST ok   ' or 'TEST FAIL ') .. 'sim: ' .. what .. ': ' .. tostring(got) .. (got == want and '' or ', want ' .. tostring(want)))
end
local function CoopPlayers()
    local list = {}
    for i, name in ListArmies() do if name == 'Player' or string.sub(name, 1, 4) == 'Coop' then table.insert(list, i) end end
    return list
end
Callbacks.CoopLimit = function(data)
    for _, i in CoopPlayers() do CoopCheck('the unit limit of ' .. ListArmies()[i], GetArmyUnitCap(i), data.units) end
end
Callbacks.CoopCount = function()
    local all, own = 0, table.getn(ArmyBrains[1]:GetListOfUnits(categories.ALLUNITS, false))
    for _, i in CoopPlayers() do all = all + table.getn(ArmyBrains[i]:GetListOfUnits(categories.ALLUNITS, false)) end
    local function Ask() return table.getn(ArmyBrains[1]:GetListOfUnits(categories.ALLUNITS, false)) end
    CoopCheck('another script counts the one army', Ask(), own)
    setfenv(Ask, ScenarioInfo.Env)
    CoopCheck('the operation counts all players (' .. own .. ' of them the first one\'s)', Ask(), all)
    local Conditions = import('/lua/editor/OtherArmyUnitCountBuildConditions.lua')
    local enemy = ArmyBrains[2]
    CoopCheck('a base of the enemy counts all', Conditions.BrainGreaterThanOrEqualNumCategory(enemy, 'Player', all, categories.ALLUNITS) and true or false, true)
    CoopCheck('and no more', Conditions.BrainGreaterThanOrEqualNumCategory(enemy, 'Player', all + 1, categories.ALLUNITS) and true or false, false)
    local fired, people = 0, table.getn(CoopPlayers())
    import('/lua/ScenarioTriggers.lua').CreateArmyStatTrigger(function() fired = fired + 1 end, ArmyBrains[1], 'CoopTest',
        {{StatType = 'Units_Active', CompareType = 'GreaterThanOrEqual', Value = people, Category = categories.COMMAND}})
    ForkThread(function() WaitSeconds(3) CoopCheck('a number awaited of the player is reached by all together, once', fired, 1) end)
end
Callbacks.CoopGift = function()
    local p = ScenarioInfo.PlayerCDR:GetPosition()
    CreateUnitHPR('uel0101', 1, p[1] + 3, p[2], p[3] + 3, 0, 0, 0)
end
Callbacks.CoopKill = function()
    local i = CoopPlayers()[2]
    local cdr = i and ArmyBrains[i]:GetListOfUnits(categories.COMMAND, false)[1]
    CoopCheck('the partner has a commander', cdr ~= nil, true)
    if not cdr then return end
    cdr:SetCanTakeDamage(true)
    cdr:SetCanBeKilled(true)
    LOG('COOP kill: the commander of ' .. ListArmies()[i] .. ' at tick ' .. GetGameTick())
    cdr:DoTakeDamage(cdr, 1000000, nil, 'Normal')
end
Callbacks.CoopEnd = function(data) import('/lua/ScenarioFramework.lua').EndOperation(data.success, data.success, false) end
-- (second round) how a cinematic leaves the game: every army's units, the alliances, the area, the time it took
do
    local C = import('/lua/cinematics.lua')
    local enter, exit = C.EnterNISMode, C.ExitNISMode
    local began, n = 0, 0
    local function State(what)
        local s = ''
        for i, b in ArmyBrains do
            local rel = ''
            for j in ArmyBrains do rel = rel .. (i == j and '-' or IsAlly(i, j) and 'A' or IsEnemy(i, j) and 'E' or 'n') end
            s = s .. ' ' .. i .. ':' .. table.getn(b:GetListOfUnits(categories.ALLUNITS, false)) .. rel
        end
        local cdr = ScenarioInfo.PlayerCDR
        LOG(string.format('NIS %d %s: tick %d, lasted %d, mission %s, units%s, commander %s, films waiting %d', n, what, GetGameTick(), GetGameTick() - began,
            tostring(ScenarioInfo.MissionNumber), s, cdr and not cdr:IsDead() and string.format('%.0f, %.0f', cdr:GetPosition()[1], cdr:GetPosition()[3]) or 'none',
            table.getn(ScenarioInfo.DialogueQueue or {})))
    end
    C.EnterNISMode = function() enter() n = n + 1 began = GetGameTick() State('begins') end
    C.ExitNISMode = function() exit() State('ends') end
end
-- (second round) the mission played to its end as a player's success would: each main objective some seconds after it is given
Callbacks.CoopAuto = function()
    if ScenarioInfo.CoopAuto then return end
    ScenarioInfo.CoopAuto = true
    ForkThread(function()
        local seen, last, mission = {}, GetGameTick(), nil
        local function Safe(u) if u and not u:IsDead() then u:SetCanTakeDamage(false) u:SetCanBeKilled(false) end end
        local function Kill(u)
            if not u or u:IsDead() then return 0 end
            -- (a commander whose death the mission holds up, ScenarioFramework.PauseUnitDeath: by damage, as in a fight)
            if rawget(u, 'DoTakeDamage') then u:SetCanTakeDamage(true) u:DoTakeDamage(u, 1000000, nil, 'Normal') return 1 end
            u:SetCanTakeDamage(true) u:SetCanBeKilled(true) u:Kill()
            return 1
        end
        while not ScenarioInfo.CoopOver do
            for i, name in ListArmies() do
                if name == 'Player' or string.sub(name, 1, 4) == 'Coop' then
                    for _, u in ArmyBrains[i]:GetListOfUnits(categories.COMMAND, false) do Safe(u) end
                end
            end
            if ScenarioInfo.MissionNumber ~= mission then
                mission = ScenarioInfo.MissionNumber last = GetGameTick()
                LOG('AUTO mission ' .. tostring(mission) .. ' at tick ' .. last)
                -- (TODO 340: the operation's own changes of the units allowed leave the chosen limit alone)
                local units = tonumber(ScenarioInfo.Options.ReforgedCampaignUnits)
                if units and last > 20 then Callbacks.CoopLimit({units = units}) end
            end
            for i, t in CoopTargets do
                local o = t.objective
                if not seen[i] then
                    seen[i] = {at = GetGameTick()} last = GetGameTick()
                    LOG('AUTO ' .. t.type .. ' ' .. t.kind .. ' ' .. tostring(t.title) .. ' given at tick ' .. last)
                elseif not o.Active and not seen[i].over then
                    seen[i].over = true last = GetGameTick()
                    LOG('AUTO ' .. t.type .. ' ' .. t.kind .. ' ' .. tostring(t.title) .. (o.Complete and ' DONE' or ' over, not done') .. ' at tick ' .. last)
                end
                if o.Active and t.kind == 'Protect' then for _, u in t.target.Units or {} do Safe(u) end end
                if o.Active and t.type == 'primary' and not ScenarioInfo.OpEnded and GetGameTick() - seen[i].at > 200 then
                    if t.kind == 'Kill' or t.kind == 'KillOrCapture' then
                        for _, u in t.target.Units or {} do Kill(u) end
                    elseif t.kind == 'CategoriesInArea' then
                        for _, r in t.target.Requirements or {} do
                            if r.CompareOp == '<=' then
                                for _, u in GetUnitsInRect(type(r.Area) == 'string' and import('/lua/sim/ScenarioUtilities.lua').AreaToRect(r.Area) or r.Rect) or {} do
                                    if u:GetArmy() == r.ArmyIndex and EntityCategoryContains(r.Category, u) then Kill(u) end
                                end
                            end
                        end
                    elseif t.kind == 'Capture' and not seen[i].sent then
                        seen[i].sent = true
                        for _, u in t.target.Units or {} do
                            Safe(u)
                            local p = u:GetPosition()
                            local e = CreateUnitHPR('uel0301', 1, p[1] + 5, p[2], p[3] + 5, 0, 0, 0)
                            Safe(e)
                            IssueCapture({e}, u)
                        end
                    elseif t.kind == 'SpecificUnitsInArea' then
                        local r = import('/lua/sim/ScenarioUtilities.lua').AreaToRect(t.target.Area)
                        for _, u in t.target.Units or {} do
                            local x, z = (r.x0 + r.x1) / 2, (r.y0 + r.y1) / 2
                            if u and not u:IsDead() then Warp(u, {x, GetTerrainHeight(x, z), z}) end
                        end
                    end
                end
            end
            if GetGameTick() - last > 15000 then last = GetGameTick() LOG('TEST FAIL AUTO nothing new for 1500 s at tick ' .. last .. ', mission ' .. tostring(mission)) end
            WaitSeconds(5)
        end
    end)
end
do
    local F = import('/lua/ScenarioFramework.lua')
    local over = F.EndOperation
    F.EndOperation = function(success, primary, secondary)
        if ScenarioInfo.CoopOver then LOG('TEST FAIL sim: the operation ends a second time at tick ' .. GetGameTick()) end
        ScenarioInfo.CoopOver = true
        LOG('AUTO the operation ends at tick ' .. GetGameTick() .. ', success ' .. tostring(success) .. ', all main objectives ' .. tostring(primary) .. ', mission ' .. tostring(ScenarioInfo.MissionNumber))
        return over(success, primary, secondary)
    end
end
