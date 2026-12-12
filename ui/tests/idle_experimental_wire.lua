-- [wireup] (ours, 2026-12-12; F-ui-066, the experimental idle icon switched on by GetIdleFactories(true)) Run by
-- work/wireup/tools/wire_ui.sh (three armies, cheats on, hidden window, the TestSpawn callback): a Fatboy of the player's
-- (its factory module is attached to it in a Reforged game) is the only idle factory unit: the idle factory button shows the
-- Fatboy's own picture and counts it; a land factory beside it takes the picture and the Fatboy is only counted. Vanilla: the
-- engine's plain list is what the button gets (the Fatboy is not on it), so no experimental picture.
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
local function has(list, bp)
    for _, u in list or {} do
        if u:GetBlueprint().BlueprintId == bp then return true end
    end
    return false
end

ForkThread(function()
    WaitSeconds(6)
    local avatars = import('/lua/ui/game/avatars.lua')
    local home = GetArmyAvatars()[1]:GetPosition()
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0401', x = home[1] + 14, z = home[3] + 14, count = 1 } })
    WaitSeconds(6)
    local list = avatars.GetIdleFactories() or {}
    LOG("TEST note: the button's list has " .. table.getn(list) .. " unit(s); the engine's plain list has " ..
        table.getn(getfenv(0).GetIdleFactories() or {}))
    check("the engine's plain list leaves the Fatboy out", has(getfenv(0).GetIdleFactories(), 'uel0401'), false)
    local tab = avatars.controls.idleFactories
    if vanilla then
        check("Vanilla: the Fatboy is not on the button's list", has(list, 'uel0401'), false)
        check("Vanilla: no experimental picture", tab and tab.ReforgedExperimentalId or nil, nil)
    else
        check("the Fatboy itself is on the button's list", has(list, 'uel0401'), true)
        check("the idle factory button is up", tab ~= nil, true)
        if tab then
            check("it names the Fatboy for its picture", tab.ReforgedExperimentalId, 'uel0401')
            check("it counts the Fatboy", tab.count:GetText(), '1')
            check("a left click has nothing to go through", table.getn(tab.units), 0)
        end
        SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'ueb0101', x = home[1] + 14, z = home[3] - 14, count = 1 } })
        WaitSeconds(5)
        tab = avatars.controls.idleFactories
        check("a land factory is idle too: the button still stands", tab ~= nil, true)
        if tab then
            check("the Fatboy gives no picture then", tab.ReforgedExperimentalId, nil)
            check("it counts both", tab.count:GetText(), '2')
            check("a left click goes through the factory", table.getn(tab.units), 1)
        end
    end
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
