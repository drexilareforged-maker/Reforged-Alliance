-- (ours, 2026-12-30) Reforged Survival, wave table 2: a game saved in the middle of a wave (S110Save, a tick), played on to S110End, then loaded from the
-- save and played to the same tick: the lines "Reforged Survival: round ..." after the save must be the same in both. TEST ONLY.
ForkThread(function()
    local o = SessionGetScenarioInfo().Options
    local T, E = tonumber(o.S110Save), tonumber(o.S110End)
    local file = GetSpecialFilePath(import('/lua/user/prefs.lua').GetCurrentProfile().Name, 'surv110', 'SaveGame')
    local stop = moho64ui_WallSeconds() + 500
    local function Till(f) while not f() and moho64ui_WallSeconds() < stop do WaitFrames(1) end return f() end
    if not (moho64ui_SavedGameCatchingUp() or GameTick() > 60) then
        WaitSeconds(2)
        SimCallback({ Func = 'TestSurv110Save', Args = {} }, true)
        ConExecute('WLD_GameSpeed 10')
        Till(function() return GameTick() >= T end)
        local saved, why
        InternalSaveGame(file, 'surv110', function(ok, w) saved, why = ok, w end)
        Till(function() return saved ~= nil end)
        LOG('TEST game one saved: ' .. tostring(saved) .. ' ' .. tostring(why) .. ' at tick ' .. GameTick())
        Till(function() return GameTick() >= E end)
        LOG('TEST game one is through')
        local ok, c, d = LoadSavedGame(file)
        LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. 'load: ' .. tostring(c) .. ' ' .. tostring(d))
        if not ok then LOG('TEST done: load failed') end
        return
    end
    Till(function() return not moho64ui_SavedGameCatchingUp() end)
    LOG('TEST game two begins at tick ' .. GameTick())
    ConExecute('WLD_GameSpeed 10')
    Till(function() return GameTick() >= E end)
    LOG('TEST ' .. (GameTick() >= E and 'ok   ' or 'FAIL ') .. 'game two reached ' .. GameTick() .. ', the panel: ' .. table.concat(import('/moho64ui/reforged/rsurv.lua').State.panel, ' | '))
    LOG('TEST done')
end)
