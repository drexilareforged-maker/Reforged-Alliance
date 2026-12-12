-- [ui3] (ours, 2026-12-12; Q3-ui3, F-ui-080) The whole upgrade chain in the build menu (our hook of /lua/ui/game/construction.lua,
-- Reforged games only). Run by work/ui3/checks/run_ui3_test.sh with the sim helper upgrade_chain_sim.lua (Seton's Clutch, three
-- armies, cheats on): beside the player's commander a T1 radar, a T1 radar with the T2 upgrade queued, and a land factory.
-- Checked: the T1 radar's menu lists the T2 and the T3 radar (the game's own list: the T2 only); the one with the T2 queued
-- lists the T3 and not the T2 (the game's own list does so, and the hook keeps it); the factory's menu has no T3 factory; a click on the T3
-- radar queues the T2 then the T3 step; a click on it for the radar with the T2 queued queues the T3 step alone. Vanilla:
-- the menu is the game's, and the click is the game's (not tried).
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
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
    local construction = import('/lua/ui/game/construction.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local unitview = import('/lua/ui/game/unitview.lua')
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    local cdr = GetArmyAvatars()[1]
    if not cdr or not view then
        check("a commander and a world view", false, true)
        done()
        return
    end
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    local home = cdr:GetPosition()
    local army = GetFocusArmy()
    local plain = { home[1] + 14, home[3] }
    local queued = { home[1] + 14, home[3] + 14 }
    local factory = { home[1] + 14, home[3] - 14 }
    SimCallback({ Func = 'UI3Struct', Args = { army = army, bp = 'ueb3101', x = plain[1], z = plain[2] } }, false)
    SimCallback({ Func = 'UI3Struct', Args = { army = army, bp = 'ueb3101', x = queued[1], z = queued[2], upgrade = 'ueb3201' } }, false)
    SimCallback({ Func = 'UI3Struct', Args = { army = army, bp = 'ueb0101', x = factory[1], z = factory[2] } }, false)
    GetCamera('WorldCamera'):SnapTo(home, nil, 70)
    WaitSeconds(4)
    local function Pick(at)
        local pos = { at[1], home[2], at[2] }
        local p = view:Project(pos)
        moho64ui_MouseMove(view.Left() + p.x - 30, view.Top() + p.y - 30)
        WaitSeconds(0.2)
        moho64ui_MouseMove(view.Left() + p.x, view.Top() + p.y)
        WaitSeconds(1.5)
        local info = unitview.GetRolloverInfo()
        local u = info and info.entityId and GetUnitById(info.entityId)
        if u then
            SelectUnits({ u })
            WaitSeconds(1.5)
        end
        return u
    end
    local function Click(id)
        construction.ReforgedLastUpgradeSteps = nil
        construction.OnClickHandler({ Data = { type = 'item', id = id } }, { Left = true })
        WaitSeconds(1.5)
        return construction.ReforgedLastUpgradeSteps
    end
    local function Orders(u)
        local out = {}
        for _, c in u:GetCommandQueue() or {} do table.insert(out, tostring(c.blueprintId)) end
        return table.concat(out, ',')
    end

    -- the radar with nothing queued
    local r1 = Pick(plain)
    check("the plain radar is selected", r1 and r1:GetBlueprint().BlueprintId, 'ueb3101')
    local ids = construction.ReforgedBuildMenuIds()
    check("its menu lists the T2 radar", ids.ueb3201, true)
    check("its menu lists the T3 radar (the game's own list has the T2 only)", ids.ueb3104, not vanilla and true or nil)
    if not vanilla then
        local steps = Click('ueb3104')
        check("a click on the T3 radar takes two steps", steps and table.concat(steps, ','), 'ueb3201,ueb3104')
        LOG("TEST note: the radar's orders after the click: " .. Orders(r1))
        check("the radar has two orders", table.getn(r1:GetCommandQueue() or {}), 2)
        local after = construction.ReforgedBuildMenuIds()
        check("after the click the T2 radar leaves the menu", after.ueb3201, nil)
    end

    -- the radar with the T2 queued
    local r2 = Pick(queued)
    check("the radar with an order is selected", r2 and r2:GetBlueprint().BlueprintId, 'ueb3101')
    LOG("TEST note: its orders: " .. (r2 and Orders(r2) or '-'))
    ids = construction.ReforgedBuildMenuIds()
    check("the T3 radar is listed", ids.ueb3104, true)
    check("the queued T2 radar is not listed", ids.ueb3201, nil)
    if not vanilla then
        local steps = Click('ueb3104')
        check("a click queues the T3 step alone", steps and table.concat(steps, ','), 'ueb3104')
    end

    -- the factory
    local f = Pick(factory)
    check("the factory is selected", f and f:GetBlueprint().BlueprintId, 'ueb0101')
    ids = construction.ReforgedBuildMenuIds()
    check("the factory's menu has no T3 factory", ids.ueb0301, nil)
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
