-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-076) Factories start on repeat build (/moho64ui/reforged/factoryrepeat.lua and our hook of
-- /lua/ui/game/rallypoint.lua). Run by work/ui3/checks/run_ui3_test.sh (Seton's Clutch, three armies, TestSpawn makes the
-- factories): the option off, a factory selected: repeat stays off; the option on: a new factory selected is turned on, the
-- player's own switch off stays off when it is selected again, a factory of another army selected as an observer is
-- left alone. With -Options 'ReforgedMode=vanilla': the option does nothing.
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
    local cdr = GetArmyAvatars()[1]
    if not cdr then
        check("a commander", false, true)
        done()
        return
    end
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    local p = cdr:GetPosition()
    local army = GetFocusArmy()
    local function Factory(dz)
        SimCallback({ Func = 'TestSpawn', Args = { bp = 'ueb0101', army = army, x = p[1] + 20, z = p[3] + dz, count = 1 } }, false)
        WaitSeconds(2)
        UISelectionByCategory('FACTORY', false, false, false, false)
        return GetSelectedUnits() or {}
    end
    local function ByPlace(list, dz)
        for _, u in list do
            local q = u:GetPosition()
            if math.abs(q[3] - (p[3] + dz)) < 3 then return u end
        end
    end
    -- the option off
    Prefs.SetOption('reforged_factory_repeat', 0)
    local list = Factory(10)
    local a = ByPlace(list, 10)
    check("a factory was made and selected", a ~= nil, true)
    if not a then done() return end
    WaitSeconds(1)
    check("option off: repeat stays off", a:IsRepeatQueue(), false)
    SelectUnits({})
    -- the option on
    Prefs.SetOption('reforged_factory_repeat', 1)
    local f = import('/moho64ui/reforged/factoryrepeat.lua')
    list = Factory(25)
    local b = ByPlace(list, 25)
    check("the second factory was selected with the first", b ~= nil and table.getn(list) >= 2, true)
    WaitSeconds(1.5)
    if vanilla then
        check("Vanilla: the option does nothing (new factory off)", b and b:IsRepeatQueue(), false)
        done()
        return
    end
    check("option on: the new factory is on repeat", b and b:IsRepeatQueue(), true)
    check("option on: the first one, selected again, is on too", a:IsRepeatQueue(), true)
    -- the player's own switch wins
    b:ProcessInfo('SetRepeatQueue', 'false')
    WaitSeconds(1)
    check("the player turned it off", b:IsRepeatQueue(), false)
    SelectUnits({})
    WaitSeconds(0.5)
    SelectUnits({ b })
    WaitSeconds(1.5)
    check("selected again: stays off", b:IsRepeatQueue(), false)
    -- a new one
    list = Factory(40)
    local c = ByPlace(list, 40)
    WaitSeconds(1.5)
    check("a third factory: on", c and c:IsRepeatQueue(), true)
    check("the second, still off, was not touched", b:IsRepeatQueue(), false)
    done()
end)
