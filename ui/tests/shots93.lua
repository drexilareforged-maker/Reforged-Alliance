-- (ours, 2026-12-26; TODO 93) pictures of tanks' shots by day, in the Reforged look and in the original look, from a near and
-- a usual playing height: <dir><look>-<height>-<n>.png. SHOTS93_DIR, SHOTS93_LOOKS from the game option Shots93Dir.
ForkThread(function()
    WaitSeconds(4)
    local items = {}
    for _, tab in import('/lua/options/options.lua').options do for _, it in tab.items or {} do if it.key then items[it.key] = it end end end
    local o = SessionGetScenarioInfo().Options or {}
    local dir = "D:/sc64-build/round97/shots93/" .. (o.Shots93Dir or "old") .. "/"
    local got, before = nil, _G.OnSync
    _G.OnSync = function() if Sync.Shots93 then got = Sync.Shots93 end return before() end
    SimCallback({ Func = 'Shots93', Args = { a = GetFocusArmy(), b = 3, dx = 12, dz = 12, target = 'ueb5101',
        kinds = { 'url0107', 'ual0201', 'uel0201', 'xsl0201' } } }, false)
    while not got do WaitSeconds(0.1) end
    WaitSeconds(3)
    for _, look in { 'remastered', 'original' } do
        items.remaster_look.set('remaster_look', look, false)
        for i, at in got do
            for _, z in { 26, 60 } do
                GetCamera('WorldCamera'):SnapTo(at, { 3.1415927, 1.1, 0 }, z) WaitSeconds(0.9)
                for n = 1, 6 do moho64ui_CaptureForTests(dir .. look .. '-' .. i .. '-' .. z .. '-' .. n .. '.png') WaitSeconds(0.23) end
            end
        end
    end
    LOG('TEST done') ExitApplication()
end)
