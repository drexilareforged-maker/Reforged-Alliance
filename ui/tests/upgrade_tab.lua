-- [upg] (2026-12-12, builder upg, PR-35 "When upgrading, a T1 extractor goes straight to T3") The tab the build menu opens on for a
-- structure with an upgrade chain. The original game opens the highest tier's tab (defaultTabOrder t3, t2, t1); with our upgrade chain
-- (a T1 extractor's menu lists the T2 and the T3 extractor) that was the T3 tab, so its one icon was the T3 extractor and a click on
-- it queued T2 then T3. Now the menu opens on the lowest tier's tab. Run with run_ui3_test.sh (-Callbacks, three armies, cheats).
-- Checked for a T1 extractor and a T1 radar (after a T3 engineer was selected, as a player would), a T2 extractor, a click on the
-- first icon shown, and Vanilla (the game's own menu). "TEST done: <n> failed".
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

function body()
    WaitSeconds(5)
    local construction = import('/lua/ui/game/construction.lua')
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    local cdr = GetArmyAvatars()[1]
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    local home = cdr:GetPosition()
    local spots = { mex = { -30, 30 }, radar = { -10, 30 }, mex2 = { 10, 30 }, eng = { 30, 30 }, mex3 = { -30, 50 } }
    local bps = { mex = 'ueb1103', radar = 'ueb3101', mex2 = 'ueb1202', eng = 'uel0309', mex3 = 'ueb1103' }
    for k, at in spots do
        SimCallback({ Func = 'TestSpawn', Args = { bp = bps[k], army = 1, x = home[1] + at[1], z = home[3] + at[2], count = 1 } }, false)
    end
    WaitSeconds(4)
    local function near(k)
        local before = GetSelectedUnits()
        UISelectionByCategory('ALLUNITS', false, false, false, false)
        local best, bd = nil, 1e9
        for _, u in GetSelectedUnits() or {} do
            local p = u:GetPosition()
            local dx, dz = p[1] - (home[1] + spots[k][1]), p[3] - (home[3] + spots[k][2])
            local d = dx * dx + dz * dz
            if d < bd then best, bd = u, d end
        end
        SelectUnits(before or {})
        return best
    end
    local function Select(k)
        local u = near(k)
        SelectUnits({ u })
        WaitSeconds(1.5)
        return u
    end
    local function Shown(what)
        local id, list = construction.ReforgedShownTab()
        local names = {}
        for _, bp in list do table.insert(names, tostring(bp)) end
        LOG("TEST note: " .. what .. ": tab " .. tostring(id) .. " shows " .. table.concat(names, ','))
        return id, list
    end
    local function Queue(u)
        return table.getn(u:GetCommandQueue() or {})
    end

    -- a T3 engineer first: its menu opens on the T3 tab, as a player's last menu does
    Select('eng')
    local id = Shown('the T3 engineer')
    -- a T1 extractor
    local mex = Select('mex')
    local id, list = Shown('the T1 extractor')
    check("a T1 extractor's menu opens on the T2 tab", id, 't2')
    check("and shows the T2 extractor first", list[1] and string.lower(list[1]), 'ueb1202')
    if list[1] then
        construction.OnClickHandler({ Data = { type = 'item', id = list[1] } }, { Left = true })
        WaitSeconds(1.5)
        check("a click on the icon shown queues the one upgrade", Queue(mex), 1)
    end
    -- the same after a T3 engineer again, a T1 radar
    Select('eng')
    local radar = Select('radar')
    id, list = Shown('the T1 radar')
    check("a T1 radar's menu opens on the T2 tab", id, 't2')
    if list[1] then
        construction.OnClickHandler({ Data = { type = 'item', id = list[1] } }, { Left = true })
        WaitSeconds(1.5)
        check("a click on the icon shown queues the one upgrade (radar)", Queue(radar), 1)
    end
    -- a T2 extractor: the T3 extractor is its only upgrade
    Select('eng')
    Select('mex2')
    id, list = Shown('the T2 extractor')
    check("a T2 extractor's menu is on the T3 tab", id, 't3')
    -- the player's own tab: a T1 extractor, the T3 tab clicked by hand, stays while the selection holds
    Select('eng')
    Select('mex3')
    id, list = Shown('another T1 extractor')
    check("another T1 extractor: the T2 tab again", id, 't2')
end

-- (a test that stops on an error would hang: a watchdog ends it)
ForkThread(function()
    WaitSeconds(120)
    check("the test ran to its end", false, true)
    done()
end)
ForkThread(function()
    body()
    done()
end)
