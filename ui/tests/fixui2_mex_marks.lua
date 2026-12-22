-- (TEST ONLY, fix-ui2, sheet No. 112 / PR-40, Discord 12.12 and 21.12: "the mex icons are very hard to see; they blend into the ground, worse with a wreck on top")
-- Pictures of three mass points (bare, a wreck of an extractor on it, an extractor on it) at three camera heights, with the Options' Mass Marker Look
-- original (0) and clear (1). The program of a build without the option runs it too (the console variable is then unknown: the first set of pictures only).
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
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
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    local cdr = GetArmyAvatars()[1]
    local c = cdr:GetPosition()
    local army = GetFocusArmy()
    local all = Masses()
    LOG("TEST note: " .. table.getn(all) .. " mass markers in the map")
    table.sort(all, function(a, b) return (a.x - c[1]) ^ 2 + (a.z - c[3]) ^ 2 < (b.x - c[1]) ^ 2 + (b.z - c[3]) ^ 2 end)
    -- three that stand well apart: the nearest ones to the commander
    local bare, wreck, built = all[1], all[2], all[3]
    for _, m in { bare, wreck, built } do LOG(string.format("TEST note: mass point %s at %.1f, %.1f", m.name, m.x, m.z)) end
    SimCallback({ Func = 'TestSpawn', Args = { army = army, bp = 'ueb1103', x = wreck.x, z = wreck.z, count = 1, kill = true } })
    SimCallback({ Func = 'TestSpawn', Args = { army = army, bp = 'ueb1103', x = built.x, z = built.z, count = 1 } })
    WaitSeconds(6)
    local cam = GetCamera('WorldCamera')
    local LO = import('/moho64ui/reforged/lookopts.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local function style(n)
        Prefs.SetOption('reforged_deposit_marks', n)
        pcall(LO.Apply)
        WaitSeconds(0.5)
    end
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    local l = moho64ui_Looks()
    LOG("TEST note: looks.depositMarks = " .. tostring(l.depositMarks))
    for _, st in { 0, 1 } do
        if st == 1 and l.depositMarks == nil then break end
        style(st)
        if l.depositMarks ~= nil then check("the look is " .. st .. (vanilla and " (a Vanilla game keeps the original: 0)" or ""), moho64ui_Looks().depositMarks, vanilla and 0 or st) end
        for _, zoom in { 40, 120, 300 } do
            for _, case in { { 'bare', bare }, { 'wreck', wreck }, { 'built', built } } do
                local m = case[2]
                cam:SnapTo({ m.x, m.y, m.z }, { 0, 1.0, 0 }, zoom)
                moho64ui_MouseMove(20, 20)
                WaitSeconds(0.9)
                shot(string.format('s%d_z%d_%s', st, zoom, case[1]))
            end
        end
    end
    LOG("TEST done: " .. failed .. " failed")
end)
