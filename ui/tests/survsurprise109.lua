-- (ours, 2026-12-30) Survival on a chosen map, the surprises, the enemy news and the late pressure: the interface's side. survsurprise109_sim.lua does
-- the work and writes the "TEST done" line; this side speeds the game up, starts it and, with the option S109News, checks what the interface says.
ForkThread(function()
    WaitSeconds(2)
    ConExecute('WLD_GameSpeed 10')
    SimCallback({ Func = 'Surv109', Args = {} })
    local opts = SessionGetScenarioInfo().Options
    if not opts.S109News then return end
    local U = import('/moho64ui/reforged/survival.lua')
    local fails = 0
    local function Check(what, got, want)
        if got ~= want then fails = fails + 1 end
        LOG('TEST ' .. (got == want and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(got))
    end
    -- what each choice says of the same news
    local news = { s = 'run', w = 12, n = 20, t = 30, next = 13, alive = 77, cap = 500, nests = 2, nestsTotal = 2, a = 0, pa = 1, pn = 1, pd = 0, nk = 45, e = {
        { k = 'wave', w = 12, units = 77, boss = false, dirs = { 'n' } },
        { k = 'pocket', type = 'nuke', dir = 'ne', dist = 412, w = 12, x = 1, z = 1 },
        { k = 'nukeWarn', t = 30, type = 'nuke' }, { k = 'nukeFire', type = 'nuke', dir = 'n' }, { k = 'pocketDown', type = 'nuke' } } }
    for _, lang in { 'en', 'ru' } do
        for _, mode in { 'full', 'short', 'none' } do
            U.Config.language, U.Config.news = lang, mode
            local before = table.getn(U.State.lines)
            U.OnSync(news)
            local said = {}
            for i = before + 1, table.getn(U.State.lines) do table.insert(said, U.State.lines[i]) end
            local all = table.concat(said, ' / ')
            LOG('TEST note: ' .. lang .. ' ' .. mode .. ': ' .. all)
            LOG('TEST note: ' .. lang .. ' ' .. mode .. ' panel: ' .. table.concat(U.State.panel, ' | '))
            Check(lang .. ' ' .. mode .. ' notices', table.getn(said), ({ full = 5, short = 4, none = 1 })[mode])
            Check(lang .. ' ' .. mode .. ' tells the distance', string.find(all, '412', 1, true) ~= nil, mode == 'full')
            Check(lang .. ' ' .. mode .. ' tells the wave size', string.find(all, '77', 1, true) ~= nil, mode == 'full')
            Check(lang .. ' ' .. mode .. ' tells the kind', string.find(all .. table.concat(U.State.panel, ' '), U.Say('kindNuke'), 1, true) ~= nil, mode == 'full')
            U.OnSync({ s = 'end', e = { { k = 'end', win = false, survived = 11, n = 20, killed = 5, nestsDestroyed = 0, nestsTotal = 2, seconds = 900, pockets = 3, pocketsCleared = 1 } } })
            LOG('TEST note: ' .. lang .. ' ' .. mode .. ' end: ' .. table.concat(U.State.endLines, ' | '))
            Check(lang .. ' ' .. mode .. ' end screen lines', table.getn(U.State.endLines), mode == 'none' and 2 or 3)
            U.OnSync(news)
            Check(lang .. ' ' .. mode .. ' counts down the launch', U.State.panel[6] ~= '', mode == 'full')
        end
    end
    LOG('TEST done: ' .. fails .. ' failed')
end)
