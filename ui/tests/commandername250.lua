-- (ours, 2026-12-29; TODO 250) Every commander carries its player's name, for the player, an ally's and an enemy's, under the unit and in
-- the unit panel; a name the player gives wins. Live: run.sh ... commandername250 "ReforgedMode=reforged;FogOfWar=none" -ThreeArmies.
-- The game's own LastGame.SCFAReplay played back with the same file (run.ps1 -Replay): a watcher has no army, and sees the names too,
-- the given one from the moment it was given. PICS below: where the pictures go.
if not rawget(_G, 'SessionIsActive') or not SessionIsActive() then
    local file = (GetCommandLineArg('/replay', 1) or {})[1]
    if file then LaunchReplaySession(file) end
    return
end
ForkThread(function()
    local PICS = 'D:/sc64-build/r107/h/out/name-pics/'
    local failed, replay = 0, SessionIsReplay()
    local function check(what, got, want)
        if got == want then LOG("TEST ok   " .. what .. ": " .. tostring(got))
        else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
    end
    local tag = (replay and 'replay' or 'live') .. (rawget(_G, 'moho64ui_ShowArmyAs') and '-new' or '-old')
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    if vanilla then tag = tag .. '-vanilla' end
    WaitSeconds(6)
    local armies = GetArmiesTable()
    LOG("TEST note: " .. tag .. ", focus army " .. tostring(GetFocusArmy()))
    -- the commanders, by the first entity ids of each army
    local cdrs = {}
    for a, info in armies.armiesTable do
        for k = 0, 5 do
            local u = not info.civilian and GetUnitById((a - 1) * 1048576 + k)
            if u and u:IsInCategory('COMMAND') and not cdrs[a] then cdrs[a] = u end
        end
    end
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local UV = import('/lua/ui/game/unitview.lua')
    local function panel(u)
        SelectUnits(nil)
        GetCamera('WorldCamera'):SnapTo(u:GetPosition(), { 3.1415927, 1.2, 0 }, 40) WaitSeconds(0.8)
        local s = view:Project(u:GetPosition()) moho64ui_MouseMove(s.x, s.y - 8) WaitSeconds(0.5)
        return UV.controls.bg:IsHidden() and 'hidden' or UV.controls.name:GetText()
    end
    local function round(what, want)
        for a = 1, 3 do
            local u = cdrs[a]
            check(what .. ": army " .. a .. "'s commander is called", u and u:GetCustomName(), want[a])
            local text = u and panel(u) or ''
            check(what .. ": army " .. a .. "'s unit panel says so", string.find(text, want[a] .. ': ', 1, true) == 1, true)
            LOG("TEST note: panel '" .. text .. "'")
            moho64ui_CaptureForTests(PICS .. tag .. '-' .. what .. '-' .. a .. '.png') WaitSeconds(0.4)
        end
    end
    local names = {}
    for a, info in armies.armiesTable do names[a] = info.nickname end
    round('start', names)
    if replay then
        while GetGameTimeSeconds() < 60 do WaitSeconds(0.5) end
        check("the given name in the replay", cdrs[1]:GetCustomName(), 'Boss')
    else
        while GetGameTimeSeconds() < 40 do WaitSeconds(0.5) end
        cdrs[1]:SetCustomName('Boss')
        check("a given name is there at once", cdrs[1]:GetCustomName(), 'Boss') WaitSeconds(2)
        ConExecute('ui_ForceLifbarsOnEnemy true')  -- (an enemy's name stands under its life bar: with the bars on)
        round('given', { 'Boss', names[2], names[3] })
        if not vanilla then
            local Prefs = import('/lua/user/prefs.lua')
            Prefs.SetOption('reforged_show_names', 2) WaitSeconds(2.5)
            round('allies-only', { 'Boss', names[2], 'Player 3' })
            Prefs.SetOption('reforged_show_names', 1) WaitSeconds(2.5)
            check("names on again", cdrs[3]:GetCustomName(), names[3])
        end
        -- (as Reset in the rename window gives it)
        cdrs[1]:SetCustomName('') WaitSeconds(1) check("a name taken off", cdrs[1]:GetCustomName(), nil)
        cdrs[1]:SetCustomName('Boss') WaitSeconds(2)
        while GetGameTimeSeconds() < 66 do WaitSeconds(0.5) end
    end
    LOG("TEST done: " .. failed .. " failed")
    WaitSeconds(1)
    ExitApplication()
end)
