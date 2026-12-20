-- [rules1] (2026-12-19; players' report 15.12 no. 8) Orders for the tier to come, queued behind an upgrade. Reforged: a commander
-- with AdvancedEngineering (then T3Engineering) in its orders is offered the T2 (then T3) buildings, and the orders given
-- with Shift wait behind the enhancement and are carried out when it is done; a cancelled enhancement drops them without
-- an error; a factory with an upgrade order is offered the next tier's units and the order for them waits behind the
-- upgrade and is carried out by the upgraded factory; Vanilla: nothing is offered early (the game's own panel).
-- Run as the game with ui/tests/rules1_shiftqueue_sim.lua as the sim test file (go.ps1 -Sim rules1_shiftqueue_sim.lua);
-- game option R1Pics=yes (with a window) takes pictures of the panel into D:/sc64-build/rules1/orders/pics.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local function note(what) LOG("TEST note: " .. what) end

ForkThread(function()
    WaitSeconds(5)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    note("a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local pics = false
    pcall(function() pics = SessionGetScenarioInfo().Options.R1Pics == 'yes' end)
    local picTag = vanilla and 'V' or 'R'
    local function shot(name)
        if not pics or not moho64ui_CaptureForTests then return end
        WaitSeconds(0.8)
        pcall(function() moho64ui_CaptureForTests('D:/sc64-build/rules1/orders/pics/' .. (rawget(_G, 'R1PicPrefix') or '') .. picTag .. '-' .. name .. '.png') end)
        WaitSeconds(0.3)
    end
    local E = import('/moho64ui/reforged/enhance.lua')
    local C = import('/lua/ui/game/construction.lua')
    local CM = import('/lua/ui/game/commandmode.lua')
    local EC = import('/lua/enhancementcommon.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    local id = cdr:GetEntityId()
    local P = string.sub(cdr:GetBlueprint().BlueprintId, 1, 2)   -- the faction's letters: ue, ua, ur, xs

    local function orders(u)
        local out = {}
        for _, c in (u or cdr):GetCommandQueue() or {} do table.insert(out, tostring(c.type)) end
        return table.concat(out, " ")
    end
    -- a factory's build queue (the interface's GetQueueOrders): "Upgrade:ueb0201 BuildFactory:uel0202x2"
    local function facQueue(u)
        local out = {}
        local ok, q = pcall(function() return GetQueueOrders(u) end)
        for _, e in (ok and q) or {} do table.insert(out, tostring(e.order) .. ":" .. tostring(e.id) .. "x" .. tostring(e.count)) end
        return table.concat(out, " ")
    end
    local function cats(sel) local _, _, c = GetUnitCommandData(sel or { cdr }) return c end
    local function offers(bp, sel) return EntityCategoryContains(cats(sel), bp) and true or false end
    local function tabOff(n) return C.GetTabByID('t' .. n):IsDisabled() end
    local function panelIds(tab)
        C.SetCurrentTechTab(tab)
        WaitSeconds(0.4)
        local ids = {}
        for _, it in C.controls.choices.Items or {} do
            if it.Data and it.Data.id and not it:IsHidden() then ids[tostring(it.Data.id)] = true end
        end
        return ids
    end
    local function fitted(slot) return (EC.GetEnhancements(id) or {})[slot] end
    local function near(bp, x, z, r)
        local out = {}
        UISelectionByCategory('ALLUNITS', false, false, false, false)
        local list = GetSelectedUnits() or {}
        SelectUnits(nil)
        for _, u in list do
            local p = u:GetPosition()
            if u:GetBlueprint().BlueprintId == bp and (p[1] - x) * (p[1] - x) + (p[3] - z) * (p[3] - z) <= r * r then table.insert(out, u) end
        end
        return out
    end
    -- the panel's button of a unit (its tab opened first), or nil
    local function button(bp, tab)
        C.SetCurrentTechTab(tab)
        WaitSeconds(0.4)
        for _, it in C.controls.choices.Items or {} do
            if it.Data and it.Data.id == bp and not it:IsHidden() then return it end
        end
        return nil
    end
    -- a click on the panel's button (the game's own handler), false when the panel has no such button
    local function click(bp, tab, shift)
        local b = button(bp, tab)
        if not b then return false end
        C.OnClickHandler(b, { Left = true, Shift = shift and true or nil })
        WaitSeconds(0.3)
        return true
    end
    -- a structure of the panel, placed with Shift by the build mode and a click on the ground at (x, z)
    local function place(bp, tab, x, z, shift)
        local had = click(bp, tab, false)
        if not had then note("no panel button for " .. bp) end
        GetCamera("WorldCamera"):SnapTo({ x, home[2], z }, nil, 60)   -- the spot in the middle of the screen, clear of the panel
        WaitSeconds(0.6)
        local s = view:Project({ x, home[2], z })
        local m = CM.GetCommandMode()
        note("place " .. bp .. ": mode " .. tostring(m and m[1]) .. " " .. tostring(m and m[2] and m[2].name) .. ", at " .. math.floor(s.x) .. "," .. math.floor(s.y) .. ", selected " .. table.getn(GetSelectedUnits() or {}))
        moho64ui_MouseMove(s.x, s.y)
        WaitSeconds(0.3)
        moho64ui_MouseButton("Left", true, s.x, s.y, shift and "Shift" or nil)
        moho64ui_MouseButton("Left", false, s.x, s.y, shift and "Shift" or nil)
        WaitSeconds(0.4)
        CM.EndCommandMode(true)
        WaitSeconds(0.6)
        return had
    end
    local function waitFor(what, fn, seconds)
        local t = 0
        while t < seconds do
            if fn() then return true end
            WaitSeconds(1)
            t = t + 1
        end
        return fn() and true or false
    end

    SimCallback({ Func = 'R1Rich', Args = { army = 1, ticks = 20000 } })
    GetCamera("WorldCamera"):SnapTo(home, nil, 60)
    SelectUnits({ cdr })
    WaitSeconds(1.5)

    -- 1. before anything is queued: only the tier the commander has
    check("the T2 tab is off", tabOff(2), true)
    check("a T2 power generator is not offered", offers(P .. 'b1201'), false)
    shot('1-before')

    if vanilla then
        E.Click({ type = 'enhancement', id = 'AdvancedEngineering' }, { Shift = true }, { cdr })   -- (Vanilla: not taken)
        IssueUnitCommand({ cdr }, "UNITCOMMAND_Script", { TaskName = "EnhanceTask", Enhancement = 'AdvancedEngineering' }, true)
        WaitSeconds(1.5)
        check("Vanilla: with the upgrade ordered, a T2 power generator is still not offered", offers(P .. 'b1201'), false)
        check("Vanilla: the T2 tab stays off", tabOff(2), true)
        shot('2-queued')
        IssueUnitCommand({ cdr }, "UNITCOMMAND_Stop")
        WaitSeconds(0.5)
        LOG("TEST done: " .. failed .. " failed")
        return
    end

    -- 2. the upgrade queued: the T2 tier is offered at once, the T3 not yet
    E.Click({ type = 'enhancement', id = 'AdvancedEngineering' }, { Shift = true }, { cdr })
    WaitSeconds(1.5)
    check("one order, the upgrade", orders(), "Script")
    check("a T2 power generator is offered", offers(P .. 'b1201'), true)
    check("a T2 radar is offered", offers(P .. 'b3201'), true)
    check("a T3 power generator is not offered", offers(P .. 'b1301'), false)
    check("the T2 tab is on", tabOff(2), false)
    local ids2 = panelIds(2)
    check("the T2 tab lists the T2 power generator", ids2[P .. 'b1201'], true)
    shot('2-queued')
    -- the hotbuild key of the power generators: the highest tier on offer is the T2 one, and the press starts that build
    local HB = import('/moho64ui/reforged/hotbuild.lua')
    local choice = HB.Choices(HB.Family('reforged_one_power'), { cdr })
    check("the hotbuild power key offers the T2 generator first", choice[1], P .. 'b1201')
    check("the hotbuild press is taken", HB.Try('reforged_one_power', { cdr }, true), true)
    WaitSeconds(0.5)
    local hm = CM.GetCommandMode()
    check("... and starts the T2 generator's build mode", hm and hm[2] and hm[2].name, P .. 'b1201')
    CM.EndCommandMode(true)
    WaitSeconds(0.3)

    -- 3. cancelled: the order behind it is dropped with no error and the commander goes idle
    place(P .. 'b1201', 2, home[1] + 14, home[3] + 14, true)
    check("the T2 power generator is queued behind the upgrade", orders(), "Script BuildMobile")
    local first = cdr:GetCommandQueue()[1]
    DeleteCommand(first.ID)
    WaitSeconds(1)
    check("the upgrade deleted: no upgrade order is left", (orders():find("Script")) and true or false, false)
    check("... and nothing more is offered", offers(P .. 'b1201'), false)
    check("... the order that can not be done is dropped by itself", waitFor('idle', function() return orders() == "" end, 8), true)
    check("... nothing was built", table.getn(near(P .. 'b1201', home[1] + 14, home[3] + 14, 6)), 0)
    WaitSeconds(0.5)

    -- 4. the queue again; two T2 buildings behind the upgrade, both carried out when it is done
    SelectUnits({ cdr })
    WaitSeconds(0.5)
    E.Click({ type = 'enhancement', id = 'AdvancedEngineering' }, { Shift = true }, { cdr })
    WaitSeconds(1.5)
    place(P .. 'b1201', 2, home[1] + 14, home[3] + 14, true)
    place(P .. 'b3201', 2, home[1] - 14, home[3] + 14, true)
    check("the upgrade and two buildings", orders(), "Script BuildMobile BuildMobile")
    SimCallback({ Func = 'R1Rate', Args = { ids = { id }, rate = 600, ticks = 3000 } })
    check("the upgrade is carried out", waitFor('adv', function() return fitted('Back') == 'AdvancedEngineering' or fitted('LCH') == 'AdvancedEngineering' or fitted('RCH') == 'AdvancedEngineering' end, 90), true)
    note("fitted: " .. tostring((EC.GetEnhancements(id) or {}).Back) .. " " .. tostring((EC.GetEnhancements(id) or {}).LCH))
    check("the T2 power generator was built behind it", waitFor('pgen', function() return near(P .. 'b1201', home[1] + 14, home[3] + 14, 6)[1] ~= nil end, 60), true)
    check("the T2 radar was built behind it", waitFor('radar', function() return near(P .. 'b3201', home[1] - 14, home[3] + 14, 6)[1] ~= nil end, 60), true)
    WaitSeconds(2)
    check("the T2 tab stays on once the upgrade is fitted", offers(P .. 'b1201'), true)
    shot('3-fitted')

    -- 5. the same for the T3 tier
    SelectUnits({ cdr })
    WaitSeconds(0.5)
    E.Click({ type = 'enhancement', id = 'T3Engineering' }, { Shift = true }, { cdr })
    WaitSeconds(1.5)
    check("a T3 power generator is offered with T3Engineering queued", offers(P .. 'b1301'), true)
    place(P .. 'b1301', 3, home[1] + 30, home[3] + 14, true)
    SimCallback({ Func = 'R1Rate', Args = { ids = { id }, rate = 600, ticks = 3000 } })
    check("the T3 upgrade is carried out", waitFor('t3', function()
        local e = EC.GetEnhancements(id) or {}
        return e.Back == 'T3Engineering' or e.LCH == 'T3Engineering' or e.RCH == 'T3Engineering'
    end, 120), true)
    check("the T3 power generator was built behind it", waitFor('t3pgen', function() return near(P .. 'b1301', home[1] + 30, home[3] + 14, 8)[1] ~= nil end, 90), true)
    shot('4-t3')

    -- 6. a factory: a T1 land factory with its upgrade in its orders is offered the T2 units, which wait behind it
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = P .. 'b0101', x = home[1] - 40, z = home[3] - 30, count = 1 } })
    WaitSeconds(2)
    local fac = near(P .. 'b0101', home[1] - 40, home[3] - 30, 8)[1]
    check("a T1 land factory", fac ~= nil, true)
    if fac then
        SelectUnits({ fac })
        WaitSeconds(1.5)
        check("a T1 factory: a T2 tank is not offered", offers(P .. 'l0202', { fac }), false)
        shot('5-factory-before')
        check("the panel has the T2 factory's upgrade button", click(P .. 'b0201', 1, false), true)
        WaitSeconds(1.5)
        check("the factory's queue: the upgrade", (facQueue(fac):gsub("%d+:", "")), P .. 'b0201x1')
        check("the T2 tank is offered while it upgrades", offers(P .. 'l0202', { fac }), true)
        check("... a T3 tank is not", offers(P .. 'l0303', { fac }), false)
        shot('6-factory-queued')
        check("the panel has the T2 tank's button", click(P .. 'l0202', 2, false), true)
        click(P .. 'l0202', 2, false)
        WaitSeconds(1)
        note("factory queue: " .. facQueue(fac))
        check("the upgrade and two tanks queued", facQueue(fac):gsub("%d+:", ""), P .. 'b0201x1 ' .. P .. 'l0202x1 ' .. P .. 'l0202x1')
        SimCallback({ Func = 'R1Rate', Args = { ids = { fac:GetEntityId() }, rate = 600, ticks = 3000 } })
        check("the factory is a T2 factory", waitFor('hq', function() return near(P .. 'b0201', home[1] - 40, home[3] - 30, 8)[1] ~= nil end, 120), true)
        local hq = near(P .. 'b0201', home[1] - 40, home[3] - 30, 8)[1]
        if hq then SimCallback({ Func = 'R1Rate', Args = { ids = { hq:GetEntityId() }, rate = 600, ticks = 3000 } }) end
        check("... and builds the tanks that were queued behind its upgrade", waitFor('tanks', function()
            return table.getn(near(P .. 'l0202', home[1] - 40, home[3] - 24, 40)) >= 2 end, 120), true)
        shot('7-factory-done')
    end

    -- 6b. an HQ (T2 to T3) and a support factory (T2 to T3, the T3 HQ there) with their upgrade ordered offer the T3 units
    local function spawnAt(bp, dx, dz)
        SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = bp, x = home[1] + dx, z = home[3] + dz, count = 1 } })
        WaitSeconds(2)
        return near(bp, home[1] + dx, home[3] + dz, 6)[1]
    end
    local function clickAny(bp)
        for tab = 1, 3 do if click(bp, tab, false) then return true end end
        return false
    end
    local hq2 = spawnAt(P .. 'b0201', -40, 10)
    local hq3 = spawnAt(P .. 'b0301', -70, 30)
    local air2 = spawnAt(P .. 'b0202', -40, 70)
    local sup2 = spawnAt(P .. 'b0211', -40, 40)   -- the support factories are ours: <faction>0211 (T2 land), <faction>0311 (T3 land)
    check("a T2 HQ, a T3 HQ, a T2 air HQ and a T2 support factory", (hq2 and hq3 and air2 and sup2) and true or false, true)
    for _, case in { { hq2, P .. 'b0301', P .. 'l0303', 'a land HQ' }, { air2, P .. 'b0302', P .. 'a0303', 'an air HQ' },
                     { sup2, P .. 'b0311', P .. 'l0303', 'a support factory' } } do
        local f = case[1]
        if f then
            SelectUnits({ f })
            WaitSeconds(1.5)
            check(case[4] .. ": the T3 unit is not offered before", offers(case[3], { f }), false)
            check(case[4] .. ": the panel has the upgrade button", clickAny(case[2]), true)
            WaitSeconds(1.5)
            note(case[4] .. " queue: " .. facQueue(f))
            check(case[4] .. ": the T3 unit is offered while it upgrades", offers(case[3], { f }), true)
            shot('8-' .. case[2])
        end
    end

    -- 7. a support commander builds the T3 tier from the start: it needs nothing queued (it has no tier enhancement)
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = P .. 'l0301', x = home[1] + 40, z = home[3] - 30, count = 1 } })
    WaitSeconds(2)
    local sacu = near(P .. 'l0301', home[1] + 40, home[3] - 30, 8)[1]
    check("a support commander", sacu ~= nil, true)
    if sacu then
        SelectUnits({ sacu })
        WaitSeconds(1.5)
        check("the support commander is offered the T3 power generator as it is", offers(P .. 'b1301', { sacu }), true)
        check("... and the T3 tab is on", tabOff(3), false)
    end
    SelectUnits(nil)
    LOG("TEST done: " .. failed .. " failed")
end)
