-- (TEST ONLY, fix-ui2, Discord 14.12 / PR-80: "a planned building is hard to see when no builder is selected; without Shift nothing shows")
-- Queues three generators with the commander and three with an engineer (Shift), then looks at what the world view hands the picture
-- and takes a picture in each case: builder selected / nothing selected, Shift held / not, close / far camera.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local pictures = (GetCommandLineArg("/u6_pictures", 1) or {})[1]
local function shot(name)
    if pictures and moho64ui_CaptureForTests then WaitSeconds(0.6) moho64ui_CaptureForTests(pictures .. "_" .. name .. ".png") WaitSeconds(0.6) end
end
ForkThread(function()
    WaitSeconds(6)
    local view = import("/lua/ui/game/worldview.lua").viewLeft
    local CM = import("/lua/ui/game/commandmode.lua")
    local cdr = GetArmyAvatars()[1]
    local c = cdr:GetPosition()
    local army = GetFocusArmy()
    SimCallback({ Func = 'TestSpawn', Args = { army = army, bp = 'uel0105', x = c[1] + 6, z = c[3] - 6, count = 1 } })
    WaitSeconds(3)
    UISelectionByCategory('ENGINEER', false, false, false, false)
    local eng
    for _, u in GetSelectedUnits() or {} do if u:GetBlueprint().BlueprintId == 'uel0105' then eng = u end end
    check("an engineer", eng ~= nil, true)
    local function onScreen(at)
        local p = {at[1], at[2], at[3]}
        for i = 1, 4 do
            local g = UnProject(view, view:Project(p))
            if g and g[2] then p[2] = g[2] end
        end
        return view:Project(p)
    end
    local cam = GetCamera('WorldCamera')
    cam:SnapTo({ c[1], c[2], c[3] }, { 0, 1.0, 0 }, 60)
    WaitSeconds(1)
    local function place(unit, bp, x, z)
        SelectUnits({ unit })
        WaitSeconds(0.3)
        local s = onScreen({ x, c[2], z })
        moho64ui_MouseMove(s.x, s.y)
        WaitFrames(2)
        CM.StartCommandMode("build", { name = bp })
        WaitFrames(2)
        moho64ui_MouseButton("Left", true, s.x, s.y, "Shift")
        moho64ui_MouseButton("Left", false, s.x, s.y, "Shift")
        WaitFrames(3)
    end
    moho64ui_Key(306, "Shift", "down")
    WaitSeconds(0.3)
    -- the commander's: a row of generators to the west; the engineer's: a row of mass storages to the east
    for i = 1, 3 do place(cdr, 'ueb1101', math.floor(c[1] - 8 - 4 * i) + 0.5, math.floor(c[3] + 6) + 0.5) end
    for i = 1, 3 do place(eng, 'ueb1106', math.floor(c[1] + 10 + 3 * i) + 0.5, math.floor(c[3] - 6) + 0.5) end
    moho64ui_Key(306, "", "up")
    WaitSeconds(1)
    local function handed(tag)
        local n, placing = 0, 0
        local hg = moho64ui_HandedGhosts()
        for _, g in hg do n = n + 1 if g.placing then placing = placing + 1 end end
        LOG(string.format("TEST note: %s: %d building ghosts handed to the picture (%d under the cursor)", tag, n, placing))
        return n
    end
    local function look(tag, zoom)
        cam:SnapTo({ c[1], c[2], c[3] }, { 0, 1.0, 0 }, zoom)
        moho64ui_MouseMove(40, 40)
        WaitSeconds(0.8)
        local n = handed(tag)
        shot(tag)
        return n
    end
    for _, zoom in { 60, 200 } do
        SelectUnits({ cdr, eng })
        WaitSeconds(0.3)
        local a = look('z' .. zoom .. '_sel_noshift', zoom)
        SelectUnits({})
        WaitSeconds(0.3)
        local b = look('z' .. zoom .. '_none_noshift', zoom)
        moho64ui_Key(306, "Shift", "down")
        WaitSeconds(0.4)
        local d = look('z' .. zoom .. '_none_shift', zoom)
        SelectUnits({ cdr, eng })
        WaitSeconds(0.3)
        local e = look('z' .. zoom .. '_sel_shift', zoom)
        moho64ui_Key(306, "", "up")
        WaitSeconds(0.3)
        check("zoom " .. zoom .. ": the planned buildings are handed over with the builders selected, no Shift", a >= 3, true)
        check("zoom " .. zoom .. ": the same with nothing selected, no Shift", b >= 3, true)
        check("zoom " .. zoom .. ": the same with nothing selected, Shift held", d >= 3, true)
    end
    LOG("TEST done: " .. failed .. " failed")
end)
