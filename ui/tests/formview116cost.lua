-- (ours, 2026-12-26; TODO 116) what the formation preview costs a frame with 100, 300 and 600 units: button held and not held, in turns
ForkThread(function()
    WaitSeconds(4)
    local got, before = nil, _G.OnSync
    _G.OnSync = function() if Sync.FormView116Cost then got = Sync.FormView116Cost end return before() end
    local kinds = { { 'uel0201', 240 }, { 'uel0103', 120 }, { 'uel0104', 90 }, { 'uel0307', 30 }, { 'uel0303', 120 } }
    SimCallback({ Func = 'FormView116Cost', Args = { a = GetFocusArmy(), kinds = kinds } }, false)
    for k = 1, 80 do if got then break end WaitSeconds(0.25) end
    if not got or got.none then LOG('TEST FAIL no scene') ExitApplication() return end
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local function ghosts() local all = moho64ui_HandedGhosts() local n = 0 for _, g in all do if string.sub(g.blueprint, 3, 3) ~= 'b' then n = n + 1 end end return n end
    UISelectionByCategory('MOBILE', false, false, false, false)
    local units = EntityCategoryFilterOut(categories.COMMAND, GetSelectedUnits() or {})
    LOG('TEST note: made ' .. got.count .. ', selected ' .. table.getn(units))
    GetCamera('WorldCamera'):SnapTo(got.site, nil, 160)
    WaitSeconds(2)
    local p = view:Project({ got.site[1] + 5, got.site[2], got.site[3] + 5 })
    local function frame(seconds)
        local t0, n, worst, last = GetSystemTimeSeconds(), 0, 0, GetSystemTimeSeconds()
        while true do
            WaitFrames(1)
            local t = GetSystemTimeSeconds()
            n = n + 1 worst = math.max(worst, t - last) last = t
            if t - t0 >= seconds then return (t - t0) * 1000 / n, worst * 1000 end
        end
    end
    for _, want in { 100, 300, 600 } do
        local group = {}
        local step = table.getn(units) / want
        for i = 1, want do table.insert(group, units[math.min(table.getn(units), math.floor((i - 1) * step) + 1)]) end
        SelectUnits(group) WaitSeconds(0.5)
        local off, on, worst, shown = 0, 0, 0, 0
        for turn = 1, 4 do
            off = off + frame(1.5)
            moho64ui_MouseMove(p.x, p.y) WaitSeconds(0.1)
            moho64ui_MouseButton('Right', true, p.x, p.y)
            local _, w = frame(1) worst = math.max(worst, w)
            shown = ghosts()
            on = on + frame(1.5)
            -- (let go over the interface's own cancel: the order is taken back, the units stay)
            moho64ui_MouseButton('Right', false, p.x, p.y) WaitSeconds(0.1)
            IssueCommand('Stop') WaitSeconds(0.6)
        end
        LOG(string.format('TEST note: %d selected, %d places shown: frame %.2f ms without, %.2f ms with the preview; longest frame at the start %.1f ms', table.getn(GetSelectedUnits() or {}), shown, off / 4, on / 4, worst))
    end
    LOG('TEST done: 0 failed') ExitApplication()
end)
