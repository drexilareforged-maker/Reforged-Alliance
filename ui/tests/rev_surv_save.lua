-- (review) saves in the middle of a surprise, plays on, loads the save from the game, plays on to the same tick
ForkThread(function()
    local o = SessionGetScenarioInfo().Options
    local T, E = tonumber(o.RevSave), tonumber(o.RevEnd)
    local file = GetSpecialFilePath(import("/lua/user/prefs.lua").GetCurrentProfile().Name, 'revsurv', 'SaveGame')
    local stop = moho64ui_WallSeconds() + 420
    local function Till(f) while not f() and moho64ui_WallSeconds() < stop do WaitFrames(1) end return f() end
    local second = moho64ui_SavedGameCatchingUp() or GameTick() > 60
    LOG('TEST note: game ' .. (second and 'TWO (catching up)' or 'one') .. ' at tick ' .. GameTick())
    if not second then
        WaitSeconds(2)
        ConExecute('WLD_GameSpeed 10')
        SimCallback({ Func = 'RevSurv', Args = {} })
        Till(function() return GameTick() >= T end)
        local saved, why
        InternalSaveGame(file, 'revsurv', function(ok, w) saved, why = ok, w end)
        Till(function() return saved ~= nil end)
        LOG('TEST note: saved ' .. tostring(saved) .. ' ' .. tostring(why) .. ' at tick ' .. GameTick() .. ' ' .. tostring(file))
        Till(function() return GameTick() >= E end)
        LOG('TEST note: game one reached ' .. GameTick())
        local ok, c, d = LoadSavedGame(file)
        LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. 'load: ' .. tostring(c) .. ' ' .. tostring(d))
        if not ok then LOG('TEST done: load failed') end
        return
    end
    Till(function() return not moho64ui_SavedGameCatchingUp() end)
    LOG('TEST note: caught up at tick ' .. GameTick())
    ConExecute('WLD_GameSpeed 10')
    Till(function() return GameTick() >= E end)
    LOG('TEST ' .. (GameTick() >= E and 'ok   ' or 'FAIL ') .. 'game two reached ' .. GameTick())
    WaitSeconds(1)
    LOG('TEST done')
end)
