-- Hotbuild for structures starts at the highest tier the builder can build (players' report PR-09; /moho64ui/reforged/
-- hotbuild.lua Choices: a building family's highest tier first, then down). Run with TestSpawn (-ThreeArmies -Callbacks).
--   1. a tech 1, a tech 2 and a tech 3 engineer selected in turn, the anti-air defense key (reforged_hb_antiair, the
--      Hotbuild preset's C) pressed: tech 1 places ueb2104; tech 2 places ueb2204, pressed again ueb2104, again ueb2204;
--      tech 3 places the tech 3 one, then ueb2204, then ueb2104 (the cycle of the first press runs its reset time);
--   2. the Alternative preset's own keys (reforged_hotbuild_antiair) and the mass extractor key do the same;
--   3. every structure family of the list: what a tech 3 engineer can build of it is in falling tiers, the pieces of an
--      `ordered` family aside (each piece on its own);
--   4. the factories' unit families keep the lowest tier first (a tech 3 factory's engineer key: tech 1 engineer first).
-- Vanilla (-Options ReforgedMode=vanilla): the keys do nothing at all, as before. Every check logs "TEST ok ..." or
-- "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function done()
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end

ForkThread(function()
    WaitSeconds(5)
    local HB = import('/moho64ui/reforged/hotbuild.lua')
    local CM = import('/lua/ui/game/commandmode.lua')
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    local cdr = GetArmyAvatars()[1]
    local home = cdr and cdr:GetPosition() or { 100, 0, 100 }
    local function spawn(bp, dx, dz)
        SimCallback({ Func = 'TestSpawn', Args = { bp = bp, army = 1, x = home[1] + dx, z = home[3] + dz, count = 1 } }, false)
    end
    spawn('uel0105', 8, 8)
    spawn('uel0208', 12, 8)
    spawn('uel0309', 16, 8)
    spawn('ueb0301', -20, 12)
    WaitSeconds(3)
    local function pick(bp)
        UISelectionByCategory('ALLUNITS', false, false, false, false)
        local out = {}
        for _, u in GetSelectedUnits() or {} do
            if string.lower(u:GetBlueprint().BlueprintId) == bp then table.insert(out, u) end
        end
        SelectUnits(out)
        WaitSeconds(0.3)
        return out
    end
    local function WANT(id) if vanilla then return nil end return id end
    local function placing()
        local m = CM.GetCommandMode()
        return m and m[1] == 'build' and m[2] and m[2].name or nil
    end
    local function press(action)
        HB.Press(action)
        WaitSeconds(0.3)
        return placing()
    end
    local function cancel()
        CM.EndCommandMode(true)
        HB.ResetCycle()
        WaitSeconds(0.3)
    end
    local function tierOf(id)
        if EntityCategoryContains(categories.EXPERIMENTAL, id) then return 4 end
        if EntityCategoryContains(categories.TECH3, id) then return 3 end
        if EntityCategoryContains(categories.TECH2, id) then return 2 end
        return 1
    end

    local t1, t2, t3 = pick('uel0105'), pick('uel0208'), pick('uel0309')
    check("the three engineers were made", (t1[1] and 1 or 0) + (t2[1] and 1 or 0) + (t3[1] and 1 or 0), 3)

    for _, action in { 'reforged_hb_antiair', 'reforged_hotbuild_antiair' } do
        pick('uel0105')
        local got = press(action)
        check(action .. ": a tech 1 engineer places the tech 1 anti-air", got, WANT('ueb2104'))
        cancel()
        pick('uel0208')
        got = press(action)
        check(action .. ": a tech 2 engineer starts at the tech 2 anti-air", got, WANT('ueb2204'))
        if not vanilla then
            check(action .. ": again, the tech 1", press(action), 'ueb2104')
            if action == 'reforged_hotbuild_antiair' then check(action .. ": again, round to the tech 2", press(action), 'ueb2204') end
        end
        cancel()
        pick('uel0309')
        got = press(action)
        check(action .. ": a tech 3 engineer starts at a tech 3 anti-air", vanilla and 0 or tierOf(got or 'ueb2104'), vanilla and 0 or 3)
        if not vanilla then
            check(action .. ": again, the tech 2", tierOf(press(action) or 'ueb2104'), 2)
        end
        cancel()
    end

    -- the mass extractor key
    pick('uel0105')
    check("extractor key, tech 1 engineer: the tech 1 extractor", press('reforged_hotbuild_extractor'), WANT('ueb1103'))
    cancel()
    pick('uel0208')
    check("extractor key, tech 2 engineer: the tech 2 extractor first", press('reforged_hotbuild_extractor'), WANT('ueb1202'))
    cancel()
    pick('uel0309')
    check("extractor key, tech 3 engineer: the tech 3 extractor first", press('reforged_hotbuild_extractor'), WANT('ueb1302'))
    cancel()

    if vanilla then
        done()
        return
    end

    -- every structure family: falling tiers for what a tech 3 engineer can build
    local sel = pick('uel0309')
    local families, bad = 0, {}
    for _, f in HB.Families do
        if f.kind == 'build' then
            local list = HB.Choices(f, sel)
            if list[1] then
                families = families + 1
                for i = 2, table.getn(list) do
                    if not f.ordered and tierOf(list[i - 1]) < tierOf(list[i]) then
                        table.insert(bad, f.action .. ' ' .. list[i - 1] .. '<' .. list[i])
                    end
                end
            end
        end
    end
    check("structure families checked: more than twelve", families > 12, true)
    check("none of them rises in tier along its cycle", table.concat(bad, ', '), '')

    -- factories: the units' families keep the lowest tier first
    local fac = pick('ueb0301')
    if fac[1] then
        local f = HB.Family('reforged_hotbuild_engineer')
        local list = f and HB.Choices(f, fac) or {}
        check("a tech 3 land factory: the engineer family starts at the tech 1 engineer", list[1], 'uel0105')
    end
    SelectUnits(nil)
    done()
end)
