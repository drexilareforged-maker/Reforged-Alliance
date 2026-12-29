-- (ours, 2026-12-29; TODO 256 b, 257, 258) pictures: the projectiles' marks from far out, the stealth veil by whose field it is,
-- commanders' shadows. The part by the game option Marks258 (shadow, veil, shots), the pictures' folder and first word by Marks258Pic.
ForkThread(function()
    local o = SessionGetScenarioInfo().Options
    local what, pic = o.Marks258 or 'shadow', o.Marks258Pic or 'D:/sc64-build/r107/h/out/marks-pics/x'
    local n = 0
    local function shoot(name) moho64ui_CaptureForTests(pic .. '-' .. name .. '.png') n = n + 1 LOG('TEST picture ' .. name .. string.format(' at %.1f', GetGameTimeSeconds())) WaitSeconds(0.5) end
    local start = GetSystemTimeSeconds()
    ForkThread(function() while GetSystemTimeSeconds() - start < 420 do WaitSeconds(1) end LOG('TEST FAIL too long') LOG('TEST done') ExitApplication() end)
    local got, before = {}, _G.OnSync
    _G.OnSync = function() if Sync.Marks258 then for k, v in Sync.Marks258 do got[k] = v end end return before() end
    local function ask(part, args)
        args.part, args.a = part, 1
        got[part] = nil
        SimCallback({ Func = 'Marks258', Args = args }, false)
        while not got[part] do WaitSeconds(0.1) end
        return got[part]
    end
    local cam = GetCamera('WorldCamera')
    local function look(at, far, pitch) cam:SnapTo({ at[1], at[2], at[3] }, { 3.1415927, pitch or 1.0, 0 }, far) end
    ConExecute('remaster_time_of_day ' .. (o.Marks258Hour or '9'))
    if what == 'shadow' then
        local at = ask('home', {})
        for _, t in { 2, 6, 9, 12, 16 } do
            while GetGameTimeSeconds() < t do look(at, 14) WaitSeconds(0.1) end
            look(at, 14) WaitSeconds(0.3)
            shoot('start-' .. t)
        end
        ask('walk', {}) WaitSeconds(3)
        look(ask('home', {}), 14) WaitSeconds(0.5) shoot('walked')
        local row = ask('row', {})
        look(row, 30) WaitSeconds(0.4) shoot('row-new')
        WaitSeconds(4) shoot('row-later')
        for i, p in ask('each', {}) do look(p, 11) WaitSeconds(0.6) shoot('each-' .. i) end
    elseif what == 'veil' then
        local at = ask('veil', {})
        WaitSeconds(4)
        local function views(word, focus)
            for _, f in focus do  -- (0: an observer's view, no focus army)
                ConExecute('SetFocusArmy ' .. (f - 1)) WaitSeconds(2)
                for i, p in at do look({ p[1], p[2], p[3] - 1 }, 13, 0.8) WaitSeconds(0.6) shoot(word .. f .. '-field' .. i) end
            end
        end
        views('focus', { 1, 2, 0 })
        ask('ally', {}) WaitSeconds(1)
        views('ally', { 1, 0 })  -- (allies: the field covers both)
    else
        local at = ask('shots', {})
        WaitSeconds(6)
        for _, far in { 130, 260, 600 } do
            look(at, far, 1.5) WaitSeconds(1.5)
            for k = 1, 2 do shoot('far' .. far .. '-' .. k) WaitSeconds(0.7) end
        end
    end
    LOG('TEST ok ' .. n .. ' pictures')
    LOG('TEST done') ExitApplication()
end)
