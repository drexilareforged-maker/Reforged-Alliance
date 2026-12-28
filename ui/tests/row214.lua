-- (TODO 214) a dragged row at sea: torpedo launchers, a sea experimental, a sonar, a naval factory
ForkThread(function()
    local failed = 0
    local function check(what, ok, more) if ok then LOG("TEST ok   " .. what .. ": " .. more) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": " .. more) end end
    local G, sea = getfenv(0), nil
    local before = G.OnSync
    G.OnSync = function() before() if Sync.NavySea then sea = Sync.NavySea end end
    WaitSeconds(3)
    SimCallback({ Func = "NavyRow", Args = {} }) WaitSeconds(3)
    if not sea then LOG("TEST FAIL no sea") LOG("TEST done: 1 failed") return end
    LOG("TEST note: sea at " .. sea[1] .. " " .. sea[3])
    local CM, view = import('/lua/ui/game/commandmode.lua'), import('/lua/ui/game/worldview.lua').viewLeft
    GetCamera('WorldCamera'):SnapTo(sea, { 3.1415927, 1.5, 0 }, 300) WaitSeconds(2)
    local function Row(bp, eng, len)
        UISelectionByCategory(eng, false, false, false, false) WaitSeconds(0.4)
        local b = (GetSelectedUnits() or {})[1]
        if not b then return -1, 0 end
        IssueCommand("UNITCOMMAND_Stop") WaitSeconds(0.5)
        CM.StartCommandMode('build', { name = bp }) WaitSeconds(0.4)
        local a, z = view:Project({ sea[1] - len / 2, sea[2], sea[3] }), view:Project({ sea[1] + len / 2, sea[2], sea[3] })
        local L, T = view.Left(), view.Top()
        moho64ui_MouseMove(L + a.x, T + a.y) WaitSeconds(0.3)
        moho64ui_MouseButton("Left", true, L + a.x, T + a.y) WaitSeconds(0.2)
        moho64ui_MouseMove(L + z.x, T + z.y) WaitSeconds(0.4)
        moho64ui_MouseButton("Left", false, L + z.x, T + z.y) WaitSeconds(0.8)
        local n, last, gap = 0, nil, 0
        for _, c in b:GetCommandQueue() or {} do
            if c.type == "BuildMobile" and c.position then n = n + 1 if last then gap = math.abs(c.position[1] - last) end last = c.position[1] end
        end
        CM.EndCommandMode(true) IssueCommand("UNITCOMMAND_Stop") WaitSeconds(0.4)
        return n, gap
    end
    for _, r in { { 'ueb0103', 'UEF ENGINEER TECH3', 60, 3, 9 }, { 'ueb2109', 'UEF ENGINEER TECH3', 40, 8, 99 }, { 'ueb2205', 'UEF ENGINEER TECH3', 40, 6, 99 },
        { 'xrb2308', 'CYBRAN ENGINEER TECH3', 40, 6, 99 }, { 'ues0401', 'UEF ENGINEER TECH3', 100, 3, 99 }, { 'ueb3102', 'UEF ENGINEER TECH3', 60, 1, 1 }, { 'xsb3202', 'SERAPHIM ENGINEER TECH3', 60, 1, 1 }, { 'xsb2109', 'SERAPHIM ENGINEER TECH3', 40, 6, 99 } } do
        local n, gap = Row(r[1], r[2], r[3])
        check(r[1] .. " over " .. r[3], n >= r[4] and n <= r[5], n .. " ordered, gap " .. gap)
    end
    do
        local R, spread, beside = import('/moho64ui/reforged/placerings.lua'), {}, {}
        for id, bp in __blueprints do
            if type(id) == 'string' and string.len(id) == 7 and bp.Intel and bp.Categories then
                local i, build = bp.Intel, false
                for _, c in bp.Categories do if string.find(c, 'BUILTBY') then build = true end end
                if build and ((i.RadarRadius or 0) > 0 or (i.SonarRadius or 0) > 0 or (i.OmniRadius or 0) > 0) then table.insert(R.Spreads(bp) and spread or beside, id) end
            end
        end
        table.sort(spread) table.sort(beside)
        LOG("TEST note: spread " .. table.concat(spread, ' ')) LOG("TEST note: side by side " .. table.concat(beside, ' '))
    end
    LOG("TEST done: " .. failed .. " failed")
end)
