-- (ours, 2026-12-29; TODO 250) The commanders' names after a saved game is loaded, in one run of three games: the player's commander is
-- named, the game saved and loaded (the given name, the ally's and the enemy's are there); then, with -GameArgs /oldsave,<file>, a save of
-- an older program (oldgame250.lua). run.sh ... names_save250 "ReforgedMode=reforged;Victory=sandbox;FogOfWar=none" -ThreeArmies.
ForkThread(function()
    local Prefs = import('/lua/user/prefs.lua')
    local phase = Prefs.GetFromCurrentProfile('test250_phase') or 1
    local failed = Prefs.GetFromCurrentProfile('test250_failed') or 0
    local function check(what, got, want)
        if got == want then LOG("TEST ok   " .. what .. ": " .. tostring(got))
        else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
    end
    local function commander(a)
        for k = 0, 5 do
            local u = GetUnitById((a - 1) * 1048576 + k)
            if u and u:IsInCategory('COMMAND') then return u end
        end
    end
    local function names(what, want)
        for a = 1, 3 do
            local u = commander(a)
            check("game " .. phase .. ", " .. what .. ": army " .. a .. "'s commander", u and u:GetCustomName(), want[a])
        end
    end
    local function load(file)
        Prefs.SetToCurrentProfile('test250_phase', phase + 1)
        Prefs.SetToCurrentProfile('test250_failed', failed)
        local worked, code, detail = LoadSavedGame(file)
        check("LoadSavedGame " .. file, worked, true)
        if not worked then LOG("TEST note: " .. tostring(code) .. " " .. tostring(detail)) LOG("TEST done: " .. failed .. " failed") ExitApplication() end
    end
    local players = {}
    for a, info in GetArmiesTable().armiesTable do players[a] = info.nickname end
    if phase == 1 then
        while GetGameTimeSeconds() < 12 do WaitSeconds(0.2) end
        names('at first', players)
        commander(1):SetCustomName('Boss') WaitSeconds(3)
        local file = GetSpecialFilePath(Prefs.GetCurrentProfile().Name, 'new250', 'SaveGame')
        local saved
        InternalSaveGame(file, 'new250', function(ok, why) saved = ok end) WaitSeconds(3)
        check("saved", saved, true)
        load(file)
        return
    end
    local stop = moho64ui_WallSeconds() + 200
    while (GameTick() < 130 or moho64ui_SavedGameCatchingUp()) and moho64ui_WallSeconds() < stop do WaitFrames(2) end
    LOG("TEST note: game " .. phase .. " goes on at " .. GetGameTimeSeconds() .. " s, replay: " .. tostring(SessionIsReplay()))
    local want = { phase == 2 and 'Boss' or players[1], players[2], players[3] }
    names('loaded', want) WaitSeconds(6) names('6 s later', want)
    local old = (GetCommandLineArg('/oldsave', 1) or {})[1]
    if phase == 2 and old then load(old) return end
    LOG("TEST done: " .. failed .. " failed") WaitSeconds(1) ExitApplication()
end)
