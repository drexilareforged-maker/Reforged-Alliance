-- (for isle109.lua, ours, 2026-12-30) the test callback Isle109: each state is made in the game itself, or asked of the AI's own
-- functions on a copy of its army's state
local fails, keep = 0, {}
local function Check(what, got, want)
    local ok = tostring(got) == tostring(want)
    if not ok then fails = fails + 1 end
    LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(got) .. (ok and '' or ', want ' .. tostring(want)))
end
local function Make(id, army, x, z) return CreateUnitHPR(id, army, x, GetTerrainHeight(x, z), z, 0, 0, 0) end
local function Copy(st, with)
    local s = {}
    for k, v in with do s[k] = v end
    return setmetatable(s, { __index = st })
end
Callbacks.Isle109 = function(data)
    local w = data.what
    local isle, types = import('/moho64ui/reforged/isle.lua'), import('/moho64ui/reforged/types.lua')
    local st = ArmyBrains[2].Reforged
    local I = st.isle or {}
    local T = st.cmd and st.cmd.T
    if w == 'walk' then
        for i = 1, 3 do Make('uel0201', 2, st.x + 20 + 4 * i, st.z + 24) end
    elseif w == 'look' then
        local survival = ScenarioInfo.Options.ReforgedSurvival == 'on'
        Check(survival and 'Survival: the income does not go into the air' or 'no way by land, a wide water', I.air and true or false, not survival)
        Check('Survival: no missile plan', survival and I.on and true or false, false)
    elseif w == 'restrict' then
        -- what the lobby forbids, one case after the other
        local was = ScenarioInfo.ReforgedRestricted
        local function With(names)
            ScenarioInfo.ReforgedRestricted = names[1] and import('/moho64ui/reforged/restrictions.lua').Resolve(names).units or nil
            local s = Copy(st, { massIn = 200, energyIn = 5000, topEngineer = 3, isle = { on = true, air = true, way = {}, no = {}, tick = -9999, acu = {}, looks = {}, said = 0, n = { out = 0, home = 0, kill = 0 } } })
            s.r22types = false
            types.Read(s)
            local out = {}
            isle.Jobs(s, {}, {}, out)
            local L = Copy(st, { r22types = s.r22types, isle = { on = false, air = false, way = {}, no = {}, tick = -9999, acu = {}, looks = {}, said = 0, n = { out = 0, home = 0, kill = 0 } } })
            for i = 0, 4 do L.tick = st.tick + 100 * i isle.Look(L) end
            return s.isle.nukeSoon, out[1] and out[1].key, L.isle.air
        end
        local soon, job, air = With({})
        Check('nothing forbidden: energy for a launcher', soon, true) Check('nothing forbidden: a job for it', job, 'isle:nuke') Check('nothing forbidden: the income into the air', air, true)
        soon, job, air = With({ 'NUKET3ML' })
        Check('launchers forbidden: energy for one', soon, false) Check('launchers forbidden: a job for one', job, nil) Check('launchers forbidden: the income into the air', air, true)
        soon, job, air = With({ 'AIRT2', 'AIRT3' })
        Check('only tier-1 aircraft allowed: the income into the air', air, false)
        ScenarioInfo.ReforgedRestricted = was
    elseif w == 'scout' then
        local acu = GetArmyBrain(1):GetListOfUnits(categories.COMMAND, false)[1]
        local p = acu:GetPosition()
        keep.acu, keep.x, keep.z = acu, p[1], p[3]
        keep.scout = Make('uea0101', 2, p[1] + 10, p[3])
        for i = 0, 5 do Make('ueb1301', 1, p[1] - 40 + 10 * math.mod(i, 3), p[3] + (i > 2 and 50 or 40)) end
        Make('ueb0101', 1, 1539, 1423)   -- (far off: the missile must not end the game)
        IssueMove({ keep.scout }, { p[1] - 30, p[2], p[3] + 45 })
    elseif w == 'kill' then
        local c = I.acu and I.acu[1]
        Check('their commander was seen', c and c.unit == keep.acu, true)
        IssueMove({ keep.scout }, { keep.x, 0, keep.z })
        keep.acu:Kill()
    elseif w == 'silo' then
        Check('the game goes on without him', ArmyBrains[1]:IsDefeated() and true or false, false)
        keep.silo = Make('ueb2305', 2, st.x - 30, st.z - 30)
        keep.silo:GiveNukeSiloAmmo(1)
        keep.n = I.n.nuke or 0
        local shot
        ForkThread(function()
            while not shot and GetGameTick() < 2390 do
                if (I.n.nuke or 0) > keep.n and I.shot then shot = I.shot end
                WaitTicks(1)
            end
            keep.shot = shot
        end)
    elseif w == 'fired' then
        local s = keep.shot
        LOG('TEST note: commander died at ' .. keep.x .. ', ' .. keep.z .. '; the missile went to ' .. (s and (s.x .. ', ' .. s.z) or 'nothing'))
        Check('no missile at the start of a commander who is dead', s and VDist2(s.x, s.z, keep.x, keep.z) < 25 or false, false)
    elseif w == 'escort' then
        -- the fighters are out with the bombers when a way by land is found
        keep.f = Make('uea0102', 2, st.x, st.z)
        keep.f.R22Escort = true
        I.goal = { kind = 'building', army = 1, x = keep.x, z = keep.z, id = 'none', trip = 99, first = 1, tick = st.tick, n = 1 }
        I.goalWas = nil
        I.way[1], I.tick = true, -9999
    elseif w == 'escorted' then
        Check('a way by land: the air plan is over', I.air, false)
        Check('its fighters are the wing\'s again', keep.f.Dead or keep.f.R22Escort, nil)
    elseif w == 'wait' then
        -- a missile waited for the sight of a commander when its launcher was lost
        for _, u in ArmyBrains[2]:GetListOfUnits(categories.NUKE * categories.STRUCTURE, false) or {} do u:Destroy() end
        I.nukeWait, I.look = st.tick - 100, 1
    elseif w == 'waited' then
        Check('no launcher: the wait for the sight of him is over', I.nukeWait or I.look, nil)
    elseif w == 'done' then
        LOG('TEST done: ' .. fails .. ' failed, AI errors ' .. tostring(st.errors))
        Sync.Isle109Done = true
    end
end
