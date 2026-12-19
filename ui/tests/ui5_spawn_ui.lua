-- ui5 (2026-12-19, PR-143) the Debug Spawn window's "Place by click" box (stock hook createunit.lua, /moho64ui/reforged/spawnclick.lua).
-- Run as the game of tools/reforged_tests.ps1 (cheats on). Reforged: the box is there and on; Create (and a click on a unit's line first)
-- closes the window, puts the game in the build mode with nothing selected, and a click on the map makes the unit there; with the box
-- off the units are made at once, as in the original. Vanilla: no box, the original's way (made at once).
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
ForkThread(function()
    WaitSeconds(5)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local M = import('/lua/ui/dialogs/createunit.lua')
    local S = import('/moho64ui/reforged/spawnclick.lua')
    local CM = import('/lua/ui/game/commandmode.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    local cam = GetCamera('WorldCamera')
    cam:SnapTo({ home[1] + 20, home[2], home[3] + 10 }, { 0, 0.9, 0 }, 80)
    WaitSeconds(1.5)
    local function count(id)
        UISelectionByCategory('ALLUNITS', false, false, false, false)
        local n = 0
        for _, u in GetSelectedUnits() or {} do if u:GetBlueprint().BlueprintId == id then n = n + 1 end end
        SelectUnits(nil)
        return n
    end
    local function click(x, y)
        moho64ui_MouseMove(x, y)
        WaitSeconds(0.2)
        moho64ui_MouseButton('Left', true, x, y)
        WaitSeconds(0.1)
        moho64ui_MouseButton('Left', false, x, y)
        WaitSeconds(0.3)
    end
    local function openDialog()
        M.CreateDialog(300, 80)
        WaitSeconds(0.5)
        return M.ReforgedDialogForTests()
    end
    local function pickFirstUnit(d)
        local line = d.unitEntries[1]
        local id = line.unitID
        click(line.Left() + 30, line.Top() + 5)
        return id
    end
    local function pressCreate(d)
        click(d.Left() + d.Width() / 2, d.Bottom() - 8)
    end

    local d = openDialog()
    check('the window opens', d ~= false and d ~= nil, true)
    if vanilla then
        check('Vanilla: no box', M.ReforgedPlaceBox, false)
    else
        check('Reforged: the box is there', M.ReforgedPlaceBox ~= false, true)
        check('Reforged: it is on at first', M.ReforgedPlaceBox and M.ReforgedPlaceBox:IsChecked(), true)
    end
    local id = pickFirstUnit(d)
    LOG('TEST note: the first unit of the list is ' .. tostring(id))
    local before = count(id)
    pressCreate(d)
    WaitSeconds(0.8)
    check('Create closes the window', M.ReforgedDialogForTests() == false, true)
    local mode = CM.GetCommandMode()
    if vanilla then
        check('Vanilla: no placing mode', mode[1], false)
        WaitSeconds(2)
        check('Vanilla: the unit is made at once', count(id), before + 1)
    else
        check('Reforged: the build mode with the unit', tostring(mode[1]) .. ' ' .. tostring(mode[2] and mode[2].name), 'build ' .. tostring(id))
        check('Reforged: nothing made yet', count(id), before)
        check('Reforged: nothing selected', table.getn(GetSelectedUnits() or {}), 0)
        local spot = { home[1] + 30, home[2], home[3] + 12 }
        local sc = view:Project(spot)
        click(sc.x, sc.y)
        WaitSeconds(2.5)
        check('Reforged: a click on the map makes the unit', count(id), before + 1)
        check('Reforged: the mode ends after the click', CM.GetCommandMode()[1], false)
        check('Reforged: the list is forgotten', S.Pending, false)
        -- the box off: made at once
        d = openDialog()
        M.ReforgedPlaceBox:SetCheck(false)
        WaitSeconds(0.2)
        check('the choice is kept in the profile', import('/lua/user/prefs.lua').GetFromCurrentProfile('reforged_spawn_by_click'), 0)
        local id2 = pickFirstUnit(d)
        before = count(id2)
        pressCreate(d)
        WaitSeconds(2.5)
        check('box off: no placing mode', CM.GetCommandMode()[1], false)
        check('box off: made at once', count(id2), before + 1)
        S.SetByClick(true)
        -- Esc (the mode cancelled) forgets the list
        d = openDialog()
        pickFirstUnit(d)
        pressCreate(d)
        WaitSeconds(0.8)
        check('again: the mode is on', CM.GetCommandMode()[1], 'build')
        CM.EndCommandMode(true)
        WaitSeconds(0.3)
        check('cancelled: the list is forgotten and no unit comes', S.Pending == false and not S.Mode, true)
    end
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
