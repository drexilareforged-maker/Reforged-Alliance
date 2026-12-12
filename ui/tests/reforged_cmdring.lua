-- [cmdring] Commander Highlight (ours, 2026-12-11; F-ui-001, built from the clean-room notes
-- only): a gold ring of our own drawing around every commander's strategic icon, own and enemy; support commanders keep
-- the plain icon they share with it (told apart by category in the engine, render/icons.cpp); the Options row
-- reforged_commander_highlight (Off / Icon / Icon and Ground: the engine's ui_CommanderHighlight); Off in a Vanilla game.
-- Run by the test runner (work/tgt/tools/run_test_tgt.ps1 -Callbacks): a game on Seton's Clutch, cheats on, the
-- test callback TestSpawn (tools/reforged_tests.ps1's) in a scratch copy of the fixes; no build has it.
-- The scene: our commander, our four support commanders (one of each faction) and an enemy commander near it, seen
-- from far up. The engine counts the rings it drew in the last frame (moho64ui_DeviceState().world.commanderRings).
-- Game options (the runner's -Options):
--   CRVanilla  'yes': the game is a Vanilla one: no ring, whatever the profile and the row say
--   CREnd      what is left on the screen at the end, for the runner's --screenshot: 'far1' (Icon, far up), 'far0'
--              (Off, far up), 'near2' (Icon and Ground, close up); then the program is closed (ExitApplication)
--   CRShot     with CREnd, a .png path (forward slashes): the window's last frame, the world with it, saved there
--              (moho64ui_CaptureForTests: an ordinary build with a window only; the runner's --screenshot has no world)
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

ForkThread(function()
    WaitSeconds(4)
    local info = SessionGetScenarioInfo and SessionGetScenarioInfo()
    local o = (info and info.Options) or {}
    local vanilla = o.CRVanilla == 'yes'
    local cdr = GetArmyAvatars()[1]
    if not cdr or not moho64ui_DeviceState then
        check("a commander and moho64ui_DeviceState", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    check("the game's mode is the one asked", import('/moho64ui/reforged/mode.lua').Vanilla(), vanilla)
    local function World()
        local s = moho64ui_DeviceState()
        return s and s.world or {}
    end
    local OL = import('/lua/options/optionslogic.lua')
    local function SetRow(v)
        -- as the dialog's OK: the options now, this one changed, SetCurrent (each changed row's `set`, then saved)
        local now = OL.GetCurrent()
        now.reforged_commander_highlight = v
        OL.SetCurrent(now)
    end
    local home = cdr:GetPosition()
    -- our four support commanders in a row east of the commander, an enemy commander west of it
    local sacus = { 'uel0301', 'ual0301', 'url0301', 'xsl0301' }
    for i, bp in sacus do
        SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = bp, x = home[1] + 8 + 5 * i, z = home[3] + 6, count = 1 } })
    end
    SimCallback({ Func = 'TestSpawn', Args = { army = 2, bp = 'url0001', x = home[1] - 14, z = home[3] + 4, count = 1 } })
    WaitSeconds(2)
    SelectUnits(nil)
    local far = 260
    GetCamera('WorldCamera'):SnapTo(home, { 0, 1.5, 0 }, far)
    WaitSeconds(1.5)
    local w = World()
    if vanilla then
        check("Vanilla: the world's Commander Highlight is off", w.commanderHighlight, 0)
        check("Vanilla: no ring drawn", w.commanderRings, 0)
        SetRow(1)
        WaitSeconds(1)
        check("Vanilla: the row turned to Icon keeps it off", World().commanderHighlight, 0)
        check("Vanilla: still no ring", World().commanderRings, 0)
        check("Vanilla: the icons themselves are drawn", (World().iconsDrawn or 0) >= 6, true)
    else
        check("the world's Commander Highlight is Icon at the start", w.commanderHighlight, 1)
        check("the program's look says so too", moho64ui_Looks and moho64ui_Looks().commanderHighlight, 1)
        check("the icons of the six are drawn", (w.iconsDrawn or 0) >= 6, true)
        check("two rings: our commander and the enemy's; none on the four support commanders", w.commanderRings, 2)
        LOG(string.format("TEST note: icons drawn %s, rings %s, icon pixel %s", tostring(w.iconsDrawn), tostring(w.commanderRings), tostring(w.iconPixel)))
        SetRow(0)
        WaitSeconds(1)
        check("Off: the world's Commander Highlight follows the row", World().commanderHighlight, 0)
        check("Off: no ring", World().commanderRings, 0)
        SetRow(2)
        WaitSeconds(1)
        check("Icon and Ground: the world's follows the row", World().commanderHighlight, 2)
        check("Icon and Ground: the two rings far up", World().commanderRings, 2)
        -- the commander selected: its selected icon keeps the ring
        SelectUnits({ cdr })
        WaitSeconds(1)
        check("our commander selected: still two rings", World().commanderRings, 2)
        SelectUnits(nil)
        -- close up the icons give way to the models: no ring on the icons there (the ground's ring is the renderer's)
        GetCamera('WorldCamera'):SnapTo(home, { 0, 1.0, 0 }, 45)
        WaitSeconds(1.5)
        check("close up: no icon ring", World().commanderRings, 0)
        SetRow(1)
        WaitSeconds(0.5)
    end
    local final = o.CREnd
    if final == 'far1' or final == 'far0' or final == 'near2' then
        if not vanilla then SetRow(final == 'far0' and 0 or final == 'near2' and 2 or 1) end
        if final == 'near2' then
            GetCamera('WorldCamera'):SnapTo(home, { 0, 1.0, 0 }, 45)
        else
            GetCamera('WorldCamera'):SnapTo(home, { 0, 1.5, 0 }, far)
        end
        WaitSeconds(2)
        if o.CRShot and moho64ui_CaptureForTests then
            LOG("TEST note: the window's picture asked: " .. tostring(moho64ui_CaptureForTests(o.CRShot)))
            WaitSeconds(1)
        end
        LOG(string.format("TEST note: left on the screen: %s (rings %s)", final, tostring(World().commanderRings)))
    end
    if not vanilla and not final then SetRow(1) end  -- (left as it is for the picture)
    LOG("TEST done: " .. failed .. " failed")
    if final then
        WaitSeconds(0.5)
        ExitApplication()
    end
end)
