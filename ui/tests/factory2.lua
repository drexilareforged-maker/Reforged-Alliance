-- The interface's side of the factory2 checks (PR-53 factories assisting factories, PR-62 drones coming back; builder
-- factory2, 2026-12-14). TEST ONLY. As ui/tests/reforged_q3.lua: it sends TestQ3 (reforged_q3_kit_sim.lua and the
-- area files appended to the scratch SimCallbacks.lua) and waits for the sim's 'done' phase. Besides, it gives the
-- orders the sim's checks ask for (Sync.F2Ui = { { op, unit id, other id }, ... }) the way a player does:
--   'assist': unit selected, the camera on the other, a right click on it (the hovered unit's default order: Guard);
--   'stop':   unit selected, the Stop order (IssueCommand('Stop'), the Stop button's);
--   'repeat': the factory's repeat switch (unit:ProcessInfo('SetRepeatQueue', 'true'), the queue panel's).
-- Run: work/fact/tools/fact_tests.ps1 -Test factory2.lua -SimTest reforged_q3_kit_sim.lua,factory2_sim.lua
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end

local todo = {}
local function Do(row)
    local op, u, o = row[1], GetUnitById(row[2]), row[3] and GetUnitById(row[3])
    if not u then LOG('TEST note interface: no unit ' .. tostring(row[2])) return end
    if op == 'repeat' then
        u:ProcessInfo('SetRepeatQueue', 'true')
    elseif op == 'stop' then
        SelectUnits({ u })
        WaitSeconds(0.2)
        IssueCommand('Stop')
        WaitSeconds(0.2)
        SelectUnits(nil)
    elseif op == 'rally' and row[4] then
        local view = import("/lua/ui/game/worldview.lua").viewLeft
        SelectUnits({ u })
        GetCamera("WorldCamera"):SnapTo(row[4], nil, 60)
        WaitSeconds(0.5)
        local s = view:Project(row[4])
        moho64ui_MouseMove(s.x, s.y)
        WaitSeconds(0.3)
        moho64ui_MouseButton("Right", true, s.x, s.y, "")
        moho64ui_MouseButton("Right", false, s.x, s.y, "")
        WaitSeconds(0.3)
        SelectUnits(nil)
    elseif op == 'assist' and o then
        local view = import("/lua/ui/game/worldview.lua").viewLeft
        SelectUnits({ u })
        GetCamera("WorldCamera"):SnapTo(o:GetPosition(), nil, 60)
        WaitSeconds(0.5)
        local s = view:Project(o:GetPosition())
        moho64ui_MouseMove(s.x, s.y)
        WaitSeconds(0.3)
        moho64ui_MouseButton("Right", true, s.x, s.y, "")
        moho64ui_MouseButton("Right", false, s.x, s.y, "")
        WaitSeconds(0.3)
        SelectUnits(nil)
    end
    LOG('TEST note interface: ' .. op .. ' ' .. tostring(row[2]) .. ' ' .. tostring(row[3]))
end

ForkThread(function()
    WaitSeconds(5)
    local phase = nil
    local onSync = OnSync
    OnSync = function()
        onSync()
        if Sync.TestQ3 then phase = Sync.TestQ3 end
        for _, row in Sync.F2Ui or {} do table.insert(todo, row) end
    end
    ForkThread(function()
        while true do
            local row = table.remove(todo, 1)
            if row then Do(row) else WaitSeconds(0.1) end
        end
    end)
    SimCallback({ Func = 'TestQ3', Args = {} })
    local waited = 0
    while phase ~= 'done' and waited < 1500 do
        WaitSeconds(0.5)
        waited = waited + 0.5
    end
    check("the sim's checks reach the end", phase, 'done')
    LOG("TEST done: " .. failed .. " failed")
end)
