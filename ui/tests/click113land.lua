-- (ours, 2026-12-26; TODO 113) (land control) real clicks on things on dry land with an engineer selected: a right click on a wreck, the reclaim order's
-- left click on units and wrecks, at three zooms
ForkThread(function()
    WaitSeconds(4)
    local got, before = nil, _G.OnSync
    _G.OnSync = function() if Sync.Click113 then got = Sync.Click113 end return before() end
    SimCallback({ Func = 'Click113', Args = { a = GetFocusArmy(), b = 3, land = true } }, false)
    for k = 1, 60 do if got then break end WaitSeconds(0.25) end
    if not got then LOG("TEST FAIL no scene") ExitApplication() return end
    LOG("TEST note: water " .. string.format("%.1f", got.depth) .. " deep")
    local view = import("/lua/ui/game/worldview.lua").viewLeft
    local cm = import('/lua/ui/game/commandmode.lua')
    UISelectionByCategory('ENGINEER * TECH3', false, false, false, false)
    local e = (GetSelectedUnits() or {})[1]
    local function reclaims() local n = 0 for _, c in e:GetCommandQueue() or {} do if c.type == 'Reclaim' then n = n + 1 end end return n end
    local good, all = 0, 0
    for _, zoom in { 40, 90, 200 } do
        GetCamera("WorldCamera"):SnapTo(got.site, nil, zoom)
        WaitSeconds(1.5)
        for _, way in { 'right', 'order' } do for _, t in ipairs(got) do
            SelectUnits({ e }) IssueCommand("Stop") WaitSeconds(0.4)
            local p = view:Project({ t.x, t.y, t.z })
            moho64ui_MouseMove(p.x - 5, p.y) WaitSeconds(0.1) moho64ui_MouseMove(p.x, p.y)
            if way == 'order' then cm.StartCommandMode('order', { name = 'RULEUCC_Reclaim' }) end
            WaitSeconds(0.4)
            local b = way == 'order' and "Left" or "Right"
            moho64ui_MouseButton(b, true, p.x, p.y) moho64ui_MouseButton(b, false, p.x, p.y)
            WaitSeconds(0.3)
            local q = (e:GetCommandQueue() or {})[1]
            LOG("TEST click " .. zoom .. ' ' .. way .. ' ' .. t.name .. ': ' .. (reclaims() > 0 and 'Reclaim' or 'no reclaim, ' .. tostring(q and q.type)))
            if way == 'order' then cm.EndCommandMode(true) end
        end end
    end
    LOG("TEST done") ExitApplication()
end)
