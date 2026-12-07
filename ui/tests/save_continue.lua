-- [supcom-fork] Saved games, the replay route (SupCom 64 step 3, 2026-11-29): two runs, one after the other, with the
-- same preferences file (tools/save_test.ps1 runs them and compares their fingerprints).
--   SAVE_PHASE = 'play' (with --session <a game with one human army>): in the game the commander is told to walk at
--     tick 60 (selected, a right click beside it, as net_game_host.lua does), the game is saved at tick 150 through
--     InternalSaveGame (as the save dialog calls it), and plays on to tick 300.
--   SAVE_PHASE = 'load' (the front end): LoadSavedGame continues that save; in the game it catches up (the note on the
--     screen, moho64ui_SavedGameCatchingUp), then plays on to tick 300.
--   SAVE_PHASE = 'ingame' (with --session again): a new game, and at its tick 50 LoadSavedGame from the game's own
--     state, as the game's menu's Load Game does: the host leaves it and continues the save (the run's second game,
--     its fingerprints <prefix>.2.fp), which catches up and plays on to tick 300.
-- The runs' fingerprints (--replay-out) must be equal at every beat both ran: the save's orders replayed, and the
-- game after the save point the same as the first run's.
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
local function WaitFor(cond, seconds)
    local deadline = moho64ui_WallSeconds() + seconds
    while not cond() and moho64ui_WallSeconds() < deadline do WaitFrames(1) end
    return cond()
end
local PHASE = rawget(_G, 'SAVE_PHASE')
local NAME = 'continue-test'
ForkThread(function()  -- (a hang ends the run after four minutes of the PC's clock)
    local stop = moho64ui_WallSeconds() + 240
    while moho64ui_WallSeconds() < stop do WaitFrames(1) end
    LOG("TEST FAIL the run took over four minutes")
    LOG("TEST done: hung")
    ExitApplication()
end)
local function SavePath()
    local profile = import("/lua/user/prefs.lua").GetCurrentProfile().Name
    return GetSpecialFilePath(profile, NAME, 'SaveGame')
end

local inGame = GetArmiesTable and GetArmiesTable()
if not inGame then
    if PHASE == 'load' then
        ForkThread(function()
            WaitFrames(5)
            local file = SavePath()
            LOG("TEST note: the save: " .. tostring(file))
            local worked, code, detail = LoadSavedGame(file)
            check("LoadSavedGame continues our save", worked, true)
            if not worked then
                LOG("TEST note: " .. tostring(code) .. ": " .. tostring(detail))
                LOG("TEST done: " .. failed .. " failed")
                ExitApplication()
            end
        end)
    end
    return
end

ForkThread(function()
    if PHASE == 'ingame' and not moho64ui_SavedGameCatchingUp() and GameTick() < 100 then
        -- (the run's first game: the save is loaded from its menu's way; the second game, the save, comes below)
        check("a game to leave comes", WaitFor(function() return GameTick() >= 50 end, 120), true)
        local worked, code, detail = LoadSavedGame(SavePath())
        check("LoadSavedGame from a game's state", worked, true)
        if not worked then
            LOG("TEST note: " .. tostring(code) .. ": " .. tostring(detail))
            LOG("TEST done: " .. failed .. " failed")
            ExitApplication()
        end
        LOG("TEST note: the game at tick " .. GameTick() .. " is left for the save")
        return
    end
    -- ([supcom-fork] 2026-11-29: a game the player watches, no army of his: -Session a spectating game's table. He has
    -- no commander to walk; his save is continued with him watching on.)
    local watching = true
    for _, army in GetArmiesTable().armiesTable do
        if army.human then watching = false end
    end
    if watching then
        LOG("TEST note: the player watches this game")
        check("a live game, not a replay", SessionIsReplay(), false)
        if PHASE == 'play' then
            check("tick 150 comes", WaitFor(function() return GameTick() >= 150 end, 120), true)
            local saved, why = nil, nil
            InternalSaveGame(SavePath(), NAME, function(worked, errmsg) saved, why = worked, errmsg end)
            check("the save works", WaitFor(function() return saved ~= nil end, 10) and saved, true)
            if why then LOG("TEST note: the save says: " .. tostring(why)) end
            LOG("TEST note: saved at tick " .. GameTick())
        else
            check("it catches up past the save point", WaitFor(function() return not moho64ui_SavedGameCatchingUp() end, 120), true)
            LOG("TEST note: caught up at tick " .. GameTick())
            check("caught up at the save point or after it", GameTick() >= 150, true)
        end
        check("the player watches: an observer", IsObserver(), true)
        check("tick 300 comes", WaitFor(function() return GameTick() >= 300 end, 120), true)
        LOG("TEST note: ends at tick " .. GameTick())
        LOG("TEST done: " .. failed .. " failed")
        ExitApplication()
        return
    end
    if PHASE == 'play' then
        check("not a replay", SessionIsReplay(), false)
        -- (after its warp-in, as net_game_host.lua waits: an order before it is not carried out)
        check("the commander comes", WaitFor(function() return GameTick() >= 60 end, 120), true)
        local view = import("/lua/ui/game/worldview.lua").viewLeft
        local cdr = GetArmyAvatars()[1]
        local c = cdr:GetPosition()
        local cam = GetCamera("WorldCamera")
        local s = cam:SaveSettings()
        s.Focus = c
        s.Zoom = 120
        cam:RestoreSettings(s)
        WaitSeconds(1)
        SelectUnits({cdr})
        local at = view:Project({c[1] - 25, c[2], c[3] + 20})
        moho64ui_MouseMove(at.x, at.y)
        WaitFrames(2)
        moho64ui_MouseButton("Right", true, at.x, at.y)
        moho64ui_MouseButton("Right", false, at.x, at.y)
        LOG("TEST note: the commander is told to walk at tick " .. GameTick())
        check("tick 150 comes", WaitFor(function() return GameTick() >= 150 end, 120), true)
        local saved, why = nil, nil
        InternalSaveGame(SavePath(), NAME, function(worked, errmsg) saved, why = worked, errmsg end)
        check("the save works", WaitFor(function() return saved ~= nil end, 10) and saved, true)
        if why then LOG("TEST note: the save says: " .. tostring(why)) end
        LOG("TEST note: saved at tick " .. GameTick())
        local p = cdr:GetPosition()
        check("the commander walked before the save", math.abs(p[1] - c[1]) + math.abs(p[3] - c[3]) > 8, true)
        LOG(string.format("TEST note: the commander at the save: %.3f %.3f", p[1], p[3]))
    else
        check("a live game, not a replay", SessionIsReplay(), false)
        local seen = WaitFor(function() return moho64ui_SavedGameCatchingUp() or GameTick() >= 100 end, 30)
        LOG("TEST note: at the first look the game is at tick " .. GameTick() .. ", catching up: " .. tostring(moho64ui_SavedGameCatchingUp()))
        check("it catches up past the save point", WaitFor(function() return not moho64ui_SavedGameCatchingUp() end, 120), true)
        LOG("TEST note: caught up at tick " .. GameTick())
        check("caught up at the save point or after it", GameTick() >= 150, true)
        local cdr = GetArmyAvatars()[1]
        check("the player has a commander", cdr ~= nil, true)
    end
    check("tick 300 comes", WaitFor(function() return GameTick() >= 300 end, 120), true)
    LOG("TEST note: ends at tick " .. GameTick())
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
