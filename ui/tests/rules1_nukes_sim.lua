-- Strategic missile launchers and submarines (builder rules1, 2026-12-19; players' 15.12 #17 and #18). TEST ONLY,
-- appended after ui/tests/reforged_q3_kit_sim.lua (run_test60.ps1 -SimTest). One click on the build button must keep
-- building missiles to the unit's store (automatic mode on from the start in a Reforged game, as the silo structures
-- have it: the three strategic missile submarines of the original start with it off), and two launches in a row
-- (the second with a clear while the first missile's launcher repacks, while the next missile builds) must both go.
-- A Vanilla game keeps the original: the submarines build one missile per click.
local function Feed(T)
    local brain = ArmyBrains[T.army]
    brain:GiveStorage('ENERGY', 1000000)
    brain:GiveStorage('MASS', 100000)
    local feed = { on = true }
    ForkThread(function()
        while feed.on do
            brain:GiveResource('ENERGY', 5000)
            brain:GiveResource('MASS', 500)
            WaitTicks(1)
        end
    end)
    return feed
end
local function Water(T)
    local o = T.origin
    for r = 40, 600, 20 do
        for k = 0, 35 do
            local a = k * math.pi / 18
            local x, z = o[1] + r * math.cos(a), o[3] + r * math.sin(a)
            if GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) > 8 then return x, z end
        end
    end
end
local function Settle(u, maxTicks)
    local last, since, t = -1, 0, 0
    while t < maxTicks and since < 1500 do
        WaitTicks(10) t = t + 10
        local c = u:GetNukeSiloAmmoCount()
        if c ~= last then last = c since = 0 else since = since + 10 end
    end
    return last, t
end
local function Case(T, bp, onWater)
    local u
    if onWater then
        local x, z = Water(T)
        if not x then T.note(bp .. ': no water found') return end
        u = CreateUnitHPR(bp, T.army, x, GetSurfaceHeight(x, z), z, 0, 0, 0)
    else
        u = T.spawn(bp, -20, 120)
    end
    WaitTicks(3)
    u:SetCanTakeDamage(false)
    u:SetBuildRate(20000)
    local sub = onWater
    local initial = u:GetBlueprint().AI and u:GetBlueprint().AI.InitialAutoMode == true
    T.note(bp .. ' starts in automatic mode: ' .. tostring(initial))
    if T.reforged then T.check(bp .. ': automatic mode on from the start (Reforged)', initial, true)
    elseif sub then T.check(bp .. ': automatic mode off from the start (Vanilla keeps the original)', initial, false) end
    IssueSiloBuildNuke({ u })  -- one click on the build button
    local settled, t = Settle(u, 30000)
    T.note(string.format('%s: one click, the store settled at %d missiles after %d s', bp, settled, t / 10))
    if T.reforged or not sub then
        T.check(bp .. ': one click builds on (more than one missile)', settled >= 2, true)
    else
        T.check(bp .. ': Vanilla one click = one missile', settled, 1)
    end
    -- two launches in a row, the second with a clear in the repack, with the next missile building
    local ex, ez = ArmyBrains[2]:GetArmyStartPos()
    local tgt = { ex + 60, GetTerrainHeight(ex + 60, ez + 60), ez + 60 }
    -- (Vanilla: the original's launches are not looked at here, its silo structures do not launch twice and its objects die under the test)
    if settled >= 2 and T.reforged then
        IssueClearCommands({ u })
        IssueNuke({ u }, tgt)
        T.waitFor(function() return u:GetNukeSiloAmmoCount() < settled end, 60)
        local after1 = u:GetNukeSiloAmmoCount()
        WaitTicks(10)
        IssueClearCommands({ u })
        IssueNuke({ u }, tgt)
        local went = T.waitFor(function() return u:GetNukeSiloAmmoCount() < after1 end, 90)
        T.note(bp .. ': second launch after the first (store ' .. after1 .. ' -> ' .. u:GetNukeSiloAmmoCount() .. ') ' .. (went and 'went' or 'NOT'))
        if T.reforged then T.check(bp .. ': the second launch goes', went, true)
        else T.note(bp .. ': Vanilla (the original), second launch goes: ' .. tostring(went)) end
        if T.reforged then
            local again = 0
            T.waitFor(function() again = u:GetNukeSiloAmmoCount() return again >= 1 end, 400)
            T.check(bp .. ': after two launches it builds the next missile on its own', again >= 1, true)
        end
    end
    T.clear({ u })
end
Q3Tests['rn 0 safe'] = function(T)
    ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]:SetCanTakeDamage(false)
    T.feed = Feed(T)
end
Q3Tests['rn 1 silos'] = function(T) for _, bp in { 'ueb2305', 'uab2305', 'urb2305', 'xsb2305' } do Case(T, bp, false) end end
Q3Tests['rn 2 subs'] = function(T) for _, bp in { 'ues0304', 'uas0304', 'urs0304' } do Case(T, bp, true) end end
Q3Tests['rn 9 end'] = function(T) T.feed.on = false end
