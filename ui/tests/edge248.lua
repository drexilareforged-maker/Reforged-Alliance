-- (ours, 2026-12-29; TODO 248) pictures of marks at the map's edges (edge248_sim.lua lays them): shells, burns, tracks, splats, decals.
-- <Edge248Dir>/<look>-<site>-<how far>.png. Nothing is judged here: the pictures are looked at.
ForkThread(function()
    WaitSeconds(4)
    local items = {}
    for _, tab in import('/lua/options/options.lua').options do for _, it in tab.items or {} do if it.key then items[it.key] = it end end end
    local dir = SessionGetScenarioInfo().Options.Edge248Dir .. '/'
    items.remaster_look.set('remaster_look', 'remastered', false)
    ConExecute('remaster_time_of_day 11')
    while GetGameTimeSeconds() < 17 do WaitSeconds(0.2) end  -- (nothing burns the ground in the first quarter-minute, plants.cpp)
    local got, before = nil, _G.OnSync
    _G.OnSync = function() if Sync.Edge248 then got = Sync.Edge248 end return before() end
    SimCallback({ Func = 'Edge248', Args = { a = GetFocusArmy() } }, false)
    local w = GetSystemTimeSeconds()
    while not got do WaitSeconds(0.1) if GetSystemTimeSeconds() - w > 60 then LOG('TEST FAIL no answer of the simulation') ExitApplication() return end end
    LOG('TEST ' .. (table.getn(got) >= 4 and 'ok ' or 'FAIL ') .. table.getn(got) .. ' sites')
    local t = GetGameTimeSeconds()
    -- (looked at while they are shelled: the finer levels of the tracks follow the camera)
    while GetGameTimeSeconds() < t + 45 do WaitSeconds(0.5) end
    SimCallback({ Func = 'Edge248Clear', Args = {} }, false)
    WaitSeconds(6)
    local cam = GetCamera('WorldCamera')
    for _, s in got do  -- (the south's from the other side: its edge lay under the panels)
        for _, far in { 45, 110, 260 } do
            cam:SnapTo({ s[2] + s[5] * 3, s[3], s[4] + s[6] * 3 }, { s[6] < 0 and 0 or 3.1415927, 1.35, 0 }, far)
            WaitSeconds(3)
            moho64ui_CaptureForTests(dir .. s[1] .. '-' .. far .. '.png')
            WaitSeconds(1)
        end
    end
    LOG('TEST done') ExitApplication()
end)
