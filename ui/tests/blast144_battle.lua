-- (ours, 2026-12-27; TODO 144) a battle of 2 x 160 land units with much artillery: frames a second over 25 s, and some pictures
ForkThread(function()
    WaitSeconds(4)
    local items = {}
    for _, tab in import('/lua/options/options.lua').options do for _, it in tab.items or {} do if it.key then items[it.key] = it end end end
    items.remaster_look.set('remaster_look', 'remastered', false)
    local o = SessionGetScenarioInfo().Options or {}
    local got, before = nil, _G.OnSync
    _G.OnSync = function() if Sync.Blast144b then got = Sync.Blast144b end return before() end
    SimCallback({ Func = 'Blast144b', Args = { a = GetFocusArmy(), b = 3 } }, false)
    while not got do WaitSeconds(0.05) end
    GetCamera('WorldCamera'):SnapTo(got, { 3.1415927, 1.05, 0 }, 130)
    WaitSeconds(6)
    local t0, n, last, slow, times = GetSystemTimeSeconds(), 0, GetSystemTimeSeconds(), 0, {}
    while GetSystemTimeSeconds() - t0 < 25 do
        WaitFrames(1) n = n + 1
        local t = GetSystemTimeSeconds() table.insert(times, t - last) last = t
    end
    table.sort(times)
    local pick = function(p) return times[math.max(1, math.floor(table.getn(times) * p))] * 1000 end
    LOG(string.format('TEST note battle frames %d in 25 s, middle %.2f ms, 95 of 100 under %.2f ms, 99 under %.2f ms', n, pick(0.5), pick(0.95), pick(0.99)))
    if o.Blast144Dir then
        for i = 1, 40 do moho64ui_CaptureForTests(string.format('D:/sc64-build/round99/blast/%s/battle-%03d.png', o.Blast144Dir, i)) WaitSeconds(0.1) end
    end
    LOG('TEST done') ExitApplication()
end)
