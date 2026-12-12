-- [ui3] (ours, 2026-12-12; Q3-ui3, F-ui-066 the experimental icon) The idle factory button when only an experimental factory
-- unit is idle (our hook of /lua/ui/game/avatars.lua, Reforged games only). The engine's idle list holds structures only, so
-- the test hands the button's own functions a list made of a UEF Fatboy and checks what the button does with it: its picture
-- is the Fatboy's own file, it counts the unit, and the list a left click goes through stays empty; with a land factory in
-- the list the button shows the factory's picture and the Fatboy is only counted. Run with -Window, three armies, cheats on,
-- the TestSpawn callback (-Callbacks). Vanilla: no unit picture is chosen.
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

ForkThread(function()
    WaitSeconds(6)
    local avatars = import('/lua/ui/game/avatars.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local unitview = import('/lua/ui/game/unitview.lua')
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0401', x = home[1] + 14, z = home[3] + 14, count = 1 } })
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'ueb0101', x = home[1] + 14, z = home[3] - 14, count = 1 } })
    GetCamera('WorldCamera'):SnapTo(home, nil, 70)
    WaitSeconds(5)
    local function Pick(at)
        local p = view:Project({ at[1], home[2], at[2] })
        moho64ui_MouseMove(view.Left() + p.x - 30, view.Top() + p.y - 30)
        WaitSeconds(0.2)
        moho64ui_MouseMove(view.Left() + p.x, view.Top() + p.y)
        WaitSeconds(1.5)
        local info = unitview.GetRolloverInfo()
        return info and info.entityId and GetUnitById(info.entityId)
    end
    local fat = Pick({ home[1] + 14, home[3] + 14 })
    local fac = Pick({ home[1] + 14, home[3] - 14 })
    check("the Fatboy is found", fat and fat:GetBlueprint().BlueprintId, 'uel0401')
    check("the land factory is found", fac and fac:GetBlueprint().BlueprintId, 'ueb0101')
    if not fat or not fac then
        LOG("TEST done: " .. failed .. " failed")
        ExitApplication()
        return
    end

    local bg = avatars.CreateIdleTab({ fat }, 'factory', function() return nil end)
    bg.Left:Set(100) bg.Top:Set(300)
    bg:Update({ fat })
    if vanilla then
        check("Vanilla: no experimental picture is chosen", bg.ReforgedExperimentalId, nil)
    else
        check("the button names the Fatboy for its picture", bg.ReforgedExperimentalId, 'uel0401')
        check("the picture file is the generic one or the unit's own", avatars.ReforgedExperimentalIcon(fat) ~= nil, true)
        check("the number counts the Fatboy", bg.count:GetText(), '1')
        check("a left click has nothing to go through", table.getn(bg.units), 0)
        bg:Update({ fat, fac })
        check("with a factory idle the Fatboy gives no picture", bg.ReforgedExperimentalId, nil)
        check("the number counts both", bg.count:GetText(), '2')
        check("the left click's list is the factory alone", table.getn(bg.units), 1)
        -- the file name
        LOG("TEST note: the Fatboy's picture " .. tostring(avatars.ReforgedExperimentalIcon(fat)))
    end
    bg:Destroy()
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
