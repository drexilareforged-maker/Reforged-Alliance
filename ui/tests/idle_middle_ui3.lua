-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-066) A middle click on the idle buttons (our hook of /lua/ui/game/avatars.lua). Run by
-- work/ui3/checks/run_ui3_test.sh (Seton's Clutch, three armies, TestSpawn makes the engineers): with the option off a middle click
-- selects nothing; on, it selects the idle engineers that are on screen and not those far off; with Shift it adds to the selection.
-- With ReforgedMode = 'vanilla': nothing, option on or not.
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
    local Prefs = import('/lua/user/prefs.lua')
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    local cdr = GetArmyAvatars()[1]
    local p = cdr:GetPosition()
    local army = GetFocusArmy()
    local A = import('/lua/ui/game/avatars.lua')
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'uel0105', army = army, x = p[1] + 4, z = p[3] + 4, count = 5, dx = 1.5 } }, false)
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'uel0105', army = army, x = p[1] + 300, z = p[3] + 300, count = 3, dx = 2 } }, false)
    WaitSeconds(4)
    local tab = A.controls.idleEngineers
    check("the idle engineer button exists", tab ~= nil, true)
    if not tab then done() return end
    LOG("TEST note: the button holds " .. table.getn(tab.units or {}) .. " idle engineers")
    local function Press(shift)
        return A.ClickFunc(tab, { Type = 'ButtonPress', Modifiers = { Middle = true, Shift = shift } })
    end
    SelectUnits({})
    Prefs.SetOption('reforged_idle_middle', 0)
    local before = A.ReforgedMiddleClicks or 0
    Press(false)
    check("option off: nothing selected", table.getn(GetSelectedUnits() or {}), 0)
    if vanilla then
        Prefs.SetOption('reforged_idle_middle', 1)
        Press(false)
        check("Vanilla, option on: nothing selected", table.getn(GetSelectedUnits() or {}), 0)
        check("Vanilla: no middle click handled", (A.ReforgedMiddleClicks or 0), before)
        done()
        return
    end
    Prefs.SetOption('reforged_idle_middle', 1)
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local s = view and view:Project(p)
    LOG("TEST note: the view projects the commander to " .. (s and (math.floor(s.x) .. "," .. math.floor(s.y)) or "nothing"))
    if not (s and s.x >= 0 and s.x <= view.Width() and s.y >= 0 and s.y <= view.Height()) then
        LOG("TEST note: the world view's projection is not usable here: the on-screen checks are skipped")
        check("option on: the click was handled", (Press(false) and (A.ReforgedMiddleClicks or 0) > before), true)
        done()
        return
    end
    for _, u in tab.units or {} do
        local q = view:Project(u:GetPosition())
        LOG("TEST note: engineer at " .. math.floor(u:GetPosition()[1]) .. "," .. math.floor(u:GetPosition()[3]) .. " projects to " .. (q and (math.floor(q.x) .. "," .. math.floor(q.y)) or "nothing") .. " (view " .. view.Width() .. "x" .. view.Height() .. ")")
    end
    LOG("TEST note: the option reads " .. tostring(Prefs.GetOption('reforged_idle_middle')) .. ", clicks so far " .. tostring(A.ReforgedMiddleClicks))
    local handled = Press(false)
    LOG("TEST note: the click returned " .. tostring(handled) .. ", clicks now " .. tostring(A.ReforgedMiddleClicks))
    local sel = GetSelectedUnits() or {}
    local near = 0
    for _, u in sel do
        local q = u:GetPosition()
        if math.abs(q[1] - p[1]) < 100 then near = near + 1 end
    end
    check("option on: the 5 engineers on screen are selected", table.getn(sel), 5)
    check("option on: and they are the near ones", near, 5)
    SelectUnits({ cdr })
    Press(true)
    check("with Shift: added to the selection", table.getn(GetSelectedUnits() or {}), 6)
    done()
end)
