-- (r110-profile, 2026-12-30) The line a finished campaign mission writes for the boards by time (ui/data/reforged/campaign_result.lua). TEST ONLY.
-- The same file serves the front end (starts the mission as the briefing's Launch button does) and the game:
--   moho64ui --stage frontend --lua ui/tests/campaign_result.lua --game-lua ui/tests/campaign_result.lua ... -- /crop X1CA_002 /crhow win|lose
--            [/crmode vanilla] [/crdiff 1|2|3] [/crat tick] [/crsave tick] [/crcheats 1] [/crload 1, with --load <save>]
-- with ui/tests/campaign_result_sim.lua joined to the fixes' SimCallbacks.lua: the mission's own PlayerWin / PlayerLose is called, so its end
-- comes the way it does for a player (EndOperation, Sync.OperationComplete, OnSync, OperationVictory).
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function Arg(name, default)
    local a = GetCommandLineArg and GetCommandLineArg(name, 1)
    return type(a) == 'table' and a[1] or default
end
local opKey, how, mode = Arg('/crop', 'X1CA_002'), Arg('/crhow', 'win'), Arg('/crmode', 'reforged')
local difficulty, at, saveAt = tonumber(Arg('/crdiff', '2')), tonumber(Arg('/crat', '300')), tonumber(Arg('/crsave', '0'))
local cheats = Arg('/crcheats', '0') == '1'

if not rawget(_G, "SessionIsActive") or not SessionIsActive() then
    if Arg('/crload', '0') == '1' then return end  -- (the program's own --load continues a saved mission: nothing to start here)
    if cheats then SetPreference('debug.enable_debug_facilities', true) end
    local scenario = import("/lua/ui/maputil.lua").LoadScenario("/maps/" .. opKey .. "/" .. opKey .. "_scenario.lua")
    local info = import("/lua/singleplayerlaunch.lua").SetupCampaignSession(scenario, difficulty, 1, {opKey = opKey, campaignID = 'uef', difficulty = difficulty}, false)
    if mode == 'vanilla' then info.scenarioInfo.Options.ReforgedMode = 'vanilla' end
    local ok, err = pcall(LaunchSinglePlayerSession, info)
    if not ok then LOG("TEST note: " .. tostring(err)) end
    return
end

local lines = {}
local LogBefore = LOG
LOG = function(a, b, c, d)
    if type(a) == 'string' and string.find(a, 'Reforged campaign result:', 1, true) then table.insert(lines, a) end
    return LogBefore(a, b, c, d)
end
local ended = false
local manager = import('/lua/ui/campaign/campaignmanager.lua')
local VictoryBefore = manager.OperationVictory
manager.OperationVictory = function(t, skip)
    if not skip then ended = math.floor(GetGameTimeSeconds()) end
    return VictoryBefore(t, skip)
end
local saved = moho64ui_SavedGameInfo and moho64ui_SavedGameInfo() or nil

ForkThread(function()
    while saved and moho64ui_SavedGameCatchingUp() do WaitSeconds(0.1) end
    if not saved and not SessionIsReplay() then SimCallback({Func = 'CampResultEnd', Args = {how = 'guard'}}) end
    if saveAt > 0 and not saved then
        while GameTick() < saveAt do WaitSeconds(0.1) end
        import("/lua/ui/game/gamemain.lua").SC64CutsceneBusy = function() return false end
        local done, why = nil, nil
        for i = 1, 120 do
            local path = GetSpecialFilePath(import('/lua/user/prefs.lua').GetCurrentProfile().Name, 'campresult', 'SaveGame')
            done = nil
            InternalSaveGame(path, 'campresult', function(w, e) done = w why = e end)
            if done then LOG("CRSAVE " .. GameTick() .. " " .. path) break end
            WaitSeconds(1)
        end
        check("the save is written (" .. tostring(why) .. ")", done, true)
    end
    while GameTick() < at do WaitSeconds(0.1) end
    if not SessionIsReplay() then SimCallback({Func = 'CampResultEnd', Args = {how = how}}) end
    local waited = 0
    while not ended and waited < 240 do WaitSeconds(1) waited = waited + 1 end
    check("the mission's end reached the interface", ended ~= false, true)
    WaitSeconds(1)
    check("lines written", table.getn(lines), mode == 'vanilla' and 0 or 1)
    if lines[1] then
        local got = {}
        for k, v in string.gfind(lines[1], '(%w+)=([%w_]+)') do got[k] = v end
        check("mission", got.mission, opKey)
        check("difficulty", got.difficulty, tostring(difficulty))
        check("seconds are the game's", math.abs((tonumber(got.seconds) or -9) - (ended or 0)) <= 1, true)
        check("won", got.won, how == 'win' and '1' or '0')
        check("main objectives", got.primary, how == 'win' and '1' or '0')
        check("loaded", got.loaded, saved and '1' or '0')
        check("cheats", got.cheats, cheats and '1' or '0')
        check("mods", got.mods, '0')
        check("one player", got.players, '1')
        check("a replay", got.replay, SessionIsReplay() and '1' or '0')
    end
    LOG("TEST done: " .. failed .. " failed")
end)
