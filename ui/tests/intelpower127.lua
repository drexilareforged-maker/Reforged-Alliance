-- (ours, 2026-12-29; TODO 127's rest) a radar, an omni and a mobile stealth field that are dark for want of energy say so in the unit panel, and no more once they
-- work again; not when the player switched them off. In a Vanilla game nothing is said. intelpower127_sim.lua holds the energy.
ForkThread(function()
    WaitSeconds(4)
    local failed, ids, before = 0, nil, _G.OnSync
    local van = import('/moho64ui/reforged/mode.lua').Vanilla()
    local function check(what, ok, got) if not ok then failed = failed + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(got)) end
    _G.OnSync = function() if Sync.Intel127 then ids = Sync.Intel127 end return before() end
    local a = GetFocusArmy()
    local function Sim(op) SimCallback({ Func = 'Intel127', Args = { a = a, op = op } }, false) end
    import('/lua/user/prefs.lua').SetOption('reforged_single_unit_info', 1)
    Sim('rich') Sim('make')
    while not ids do WaitSeconds(0.1) end
    local view = import('/lua/ui/game/unitview.lua')
    local n = table.getn(ids)
    local function said(want)
        local c, all = 0, ''
        for _, id in ids do
            SelectUnits({ GetUnitById(id) }) WaitSeconds(0.4)
            local t = not view.controls.actionText:IsHidden() and view.controls.actionText:GetText() or ''
            if string.find(t, want or 'Low power', 1, true) then c = c + 1 end
            all = all .. '"' .. t .. '" '
        end
        return c, c .. ' of ' .. n .. ' ' .. all
    end
    local function judge(what, want, text) local c, all = said(text) check(what, c == (van and 0 or want), all) end
    WaitSeconds(8) judge('with energy nothing is said', 0)
    Sim('poor') WaitSeconds(2) judge('without energy all say so', n)
    moho64ui_CaptureForTests('D:/sc64-build/r106/scr2/power127.png') WaitSeconds(0.3)
    local L = import('/moho64ui/reforged/locru.lua')
    if not van then L.Config.language = 'ru' L.Install() WaitSeconds(0.3) judge('in Russian', n, L.Text('Low power'))
        local fab = import('/moho64ui/reforged/fabpanel.lua').Text({}) check('the fabricator panel in Russian', not string.find(fab, 'Fabricators', 1, true), fab) L.Uninstall() L.Config.language = nil end
    Sim('off') WaitSeconds(1) judge('switched off by the player: not said', 0)
    Sim('on') WaitSeconds(1) judge('switched on again in the shortage: said', n)
    Sim('short') WaitSeconds(12) ids, n = { ids[2] }, 1  -- (the omni: its recharge is 6 s, the others' shorter)
    for i = 1, 6 do judge('the omni in a short shortage every 5 seconds: said all the time', 1) WaitSeconds(0.7) end
    Sim('rich') WaitSeconds(12) judge('with energy again nothing is said', 0)
    Sim('off') WaitSeconds(1) Sim('on') WaitSeconds(0.5) judge('the recharge after the player\'s own switch: not said', 0)
    LOG('TEST done: ' .. failed .. ' failed') ExitApplication()
end)
