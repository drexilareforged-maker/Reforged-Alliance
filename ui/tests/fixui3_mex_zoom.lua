-- (TEST ONLY, fix-ui3, TODO 29: "extractor icons are tiny fully zoomed out and far too large zoomed in")
-- Pictures of a group of mass points (4 nearest to the commander, no building) at six camera heights, with the Mass Marker Look original (0) and clear (1).
-- Also logs the mass icon's size at each zoom as the program reports it (moho64ui_Looks().depositMarks only; sizes are judged from the pictures).
local pictures = (GetCommandLineArg("/u6_pictures", 1) or {})[1]
local function shot(name)
    if pictures and moho64ui_CaptureForTests then WaitSeconds(0.7) moho64ui_CaptureForTests(pictures .. "_" .. name .. ".png") WaitSeconds(0.7) end
end
local function Masses()
    local info = SessionGetScenarioInfo() or {}
    local data = {}
    doscript('/lua/dataInit.lua', data)
    doscript(info.save, data)
    local chain = data.Scenario and data.Scenario.MasterChain and data.Scenario.MasterChain['_MASTERCHAIN_']
    local out = {}
    for name, m in (chain and chain.Markers or {}) do
        if m.type == 'Mass' and m.position then table.insert(out, { name = name, x = m.position[1], y = m.position[2], z = m.position[3] }) end
    end
    return out
end
ForkThread(function()
    WaitSeconds(6)
    local cdr = GetArmyAvatars()[1]
    local c = cdr:GetPosition()
    local all = Masses()
    table.sort(all, function(a, b) return (a.x - c[1]) ^ 2 + (a.z - c[3]) ^ 2 < (b.x - c[1]) ^ 2 + (b.z - c[3]) ^ 2 end)
    local best, bestn = all[1], -1
    for i = 1, table.getn(all) do
        local k = 0
        for j = 1, table.getn(all) do
            if (all[i].x - all[j].x) ^ 2 + (all[i].z - all[j].z) ^ 2 < 2500 then k = k + 1 end
        end
        if k > bestn then best, bestn = all[i], k end
    end
    local mx, my, mz = best.x, best.y, best.z
    LOG(string.format("TEST note: %d mass markers; centre %.1f, %.1f with %d within 50 units", table.getn(all), mx, mz, bestn))
    local cam = GetCamera('WorldCamera')
    local LO = import('/moho64ui/reforged/lookopts.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local scales = (GetCommandLineArg("/u6_scale", 1) or {})[1]
    if scales then Prefs.SetOption('reforged_deposit_scale', tonumber(scales)) end
    local zooms = { 30, 60, 120, 250, 500, 1000 }
    local only = (GetCommandLineArg("/u6_looks", 1) or {})[1]
    for _, st in { 0, 1 } do
        if not only or tonumber(only) == st then
            Prefs.SetOption('reforged_deposit_marks', st)
            pcall(LO.Apply)
            WaitSeconds(0.5)
            LOG("TEST note: looks.depositMarks = " .. tostring(moho64ui_Looks().depositMarks))
            for _, zoom in zooms do
                cam:SnapTo({ mx, my, mz }, { 0, 1.0, 0 }, zoom)
                moho64ui_MouseMove(20, 20)
                WaitSeconds(0.9)
                LOG(string.format("TEST note: look %d zoom %d camera zoom now %.1f", st, zoom, cam:GetZoom()))
                shot(string.format('s%d_z%d', st, zoom))
            end
        end
    end
    LOG("TEST done: 0 failed")
end)
