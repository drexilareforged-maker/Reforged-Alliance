-- [selection] A Vanilla game's mouse selection, before and after the B5 patch (2026-12-11): the same clicks as
-- select_cases.lua on the same units, each click's result logged ("TEST click <what>: <entity id or none>"), so the runs
-- of the build before (rel57) and after can be compared line by line. In a Vanilla game the patch is to change nothing:
-- ui_ClickSlipPixels 0 (the original's box alone; absent in the build before), ui_SelectTolerance 10, and the Options'
-- Selection Threshold rows (/moho64ui/reforged/selectthreshold.lua; absent before) taking no effect.
-- Run with work/bugs2/run_test.ps1 -Window -Callbacks -Options ReforgedMode=vanilla (the player against the original's
-- easy AI on Seton's Clutch). The last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function idOf(u) return u and u:GetBlueprint().BlueprintId or 'none' end
local function selection()
    local sel = GetSelectedUnits() or {}
    if table.getn(sel) == 0 then return 'none' end
    if table.getn(sel) == 1 then return sel[1]:GetEntityId() end
    local ids = {}
    for _, u in sel do table.insert(ids, idOf(u)) end
    table.sort(ids)
    return table.concat(ids, ' ')
end
local function spawn(bp, x, z, count, dx, dz)
    SimCallback({ Func = 'TestSpawn', Args = { bp = bp, army = 1, x = x, z = z, count = count or 1, dx = dx or 0, dz = dz or 0 } }, false)
end
local function own(category)
    UISelectionByCategory(category, false, false, false, false)
    local list = GetSelectedUnits() or {}
    SelectUnits(nil)
    return list
end
-- the engine's console values now (moho64ui_ConsoleNames: the palette's list); nil when the build has no such name
local function conVar(name)
    for _, v in moho64ui_ConsoleNames and moho64ui_ConsoleNames() or {} do
        if string.lower(v.name) == string.lower(name) then return v.value end
    end
    return nil
end
local function settings(label)
    local tol, slip = conVar('ui_SelectTolerance'), conVar('ui_ClickSlipPixels')
    LOG(string.format("TEST note: %s: ui_SelectTolerance %s, ui_ClickSlipPixels %s", label, tostring(tol), tostring(slip)))
    check(label .. ": the select tolerance is the engine's 10", tol, 10)
    check(label .. ": no click slip (0, or no such setting in the build before)", slip == nil or slip == 0, true)
end

ForkThread(function()
    WaitSeconds(6)
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cam = GetCamera('WorldCamera')
    local cdr = GetArmyAvatars() and GetArmyAvatars()[1]
    if not cdr or not view then
        check("a commander and a world view", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    check("the game is a Vanilla one", vanilla, true)
    settings('at the start')

    -- the Selection Threshold rows (the build after only): set as the Options screen sets them; nothing changes
    local ok, st = pcall(import, '/moho64ui/reforged/selectthreshold.lua')
    if ok and st and st.Apply then
        LOG("TEST note: the build has the Selection Threshold rows")
        st.Apply('reforged_select_threshold', 30)
        st.Apply('reforged_select_threshold_reclaim', 40)
        st.Apply('reforged_select_threshold_replay', 80)
        WaitSeconds(0.2)
        settings('the three rows set to 30, 40 and 80')
        local CM = import('/lua/ui/game/commandmode.lua')
        CM.StartCommandMode('order', { name = 'RULEUCC_Reclaim' })
        WaitSeconds(0.2)
        settings('the reclaim order chosen')
        CM.EndCommandMode(true)
        WaitSeconds(0.2)
        settings('the order ended')
    else
        LOG("TEST note: the build has no Selection Threshold rows (the build before)")
    end

    -- the units: as select_cases.lua
    local home = cdr:GetPosition()
    local ax, az = home[1] - 30, home[3] + 30
    local kinds = {
        { 'uel0101', 'a scout' }, { 'uel0201', 'a tank' }, { 'uel0303', 'a siege bot' }, { 'uel0105', 'an engineer' },
    }
    for i, k in kinds do spawn(k[1], ax + (i - 1) * 8, az) end
    spawn('uel0401', ax + 44, az)                   -- an experimental
    spawn('uea0102', ax + 8, az + 10)               -- an aircraft
    spawn('ueb4202', ax, az + 26)                   -- a shield generator, two tanks under its bubble
    spawn('uel0201', ax + 6, az + 22, 2, 0, 8)
    spawn('ueb5101', ax + 20, az + 22, 6, 0, 1)     -- a wall, a tank beside it
    spawn('uel0201', ax + 23, az + 25)
    spawn('ueb0101', ax + 40, az + 26)              -- a land factory
    WaitSeconds(4)
    local cases = {}
    for _, u in own('MOBILE') do
        if idOf(u) ~= 'uel0001' then table.insert(cases, u) end
    end
    local factory = own('FACTORY LAND STRUCTURE')[1]
    if factory then table.insert(cases, factory) end
    table.sort(cases, function(a, b) return tonumber(a:GetEntityId()) < tonumber(b:GetEntityId()) end)
    check("the cases are made", table.getn(cases) >= 9, true)
    LOG("TEST note: " .. table.getn(cases) .. " cases")

    local function press(x, y, x2, y2)
        moho64ui_MouseMove(x, y)
        WaitSeconds(0.05)
        moho64ui_MouseButton('Left', true, x, y)
        if x2 then
            moho64ui_MouseMove((x + x2) / 2, (y + y2) / 2)
            WaitSeconds(0.03)
            moho64ui_MouseMove(x2, y2)
        else
            x2, y2 = x, y
        end
        WaitSeconds(0.03)
        moho64ui_MouseButton('Left', false, x2, y2)
        WaitSeconds(0.15)
    end
    local function screenOf(at)
        local s = view:Project(at)
        return view.Left() + s.x, view.Top() + s.y
    end
    local function onScreen(x, y)
        return x > view.Left() + 4 and x < view.Right() - 4 and y > view.Top() + 4 and y < view.Bottom() - 4
    end
    local function underView(c)
        while c do
            if c == view then return true end
            c = c.GetParent and c:GetParent() or nil
        end
        return false
    end
    -- each case's place, middle and near its top; every click's result logged; returns misses, tries
    local function clicks(label, zoom, slip, dx)
        cam:SnapTo({ ax + 20, home[2], az + 12 }, nil, zoom)
        WaitSeconds(1.0)
        local misses, tries = 0, 0
        for _, u in cases do
            local p = u:GetPosition()
            local h = u:GetBlueprint().SizeY or 1
            local parts = { { 'place', p }, { 'middle', { p[1], p[2] + h * 0.5, p[3] } }, { 'top', { p[1], p[2] + h * 0.85, p[3] } } }
            for _, part in parts do
                local x, y = screenOf(part[2])
                x = x + (dx or 0)
                local over = onScreen(x, y) and moho64ui_ControlAt(x, y)
                if onScreen(x, y) and (not over or underView(over)) then
                    SelectUnits(nil)
                    WaitSeconds(0.05)
                    if slip then press(x, y, x + slip, y + slip * 0.5) else press(x, y) end
                    tries = tries + 1
                    local got = selection()
                    if got ~= u:GetEntityId() then misses = misses + 1 end
                    LOG(string.format("TEST click %s: %s %s %s at %.0f,%.0f: %s", label, idOf(u), u:GetEntityId(), part[1], x, y, got))
                end
            end
        end
        LOG(string.format("TEST note: %s: %d misses in %d clicks", label, misses, tries))
        return misses, tries
    end
    for _, zoom in { 70, 140 } do
        local m, t = clicks('a plain click, camera ' .. zoom, zoom)
        check("a plain click hits at camera height " .. zoom .. " (" .. t .. " clicks)", m, 0)
    end
    local m, t = clicks('a 6 pixel slip, camera 70', 70, 6)
    LOG(string.format("TEST note: a 6 pixel slip misses %d of %d (the original's box alone)", m, t))
    clicks('a click 18 pixels right of each, camera 70', 70, nil, 18)
    -- a box over the first group (scout, tank, siege bot, engineer)
    cam:SnapTo({ ax + 12, home[2], az }, nil, 70)
    WaitSeconds(1.0)
    local x0, y0 = screenOf({ ax - 6, home[2], az - 6 })
    local x1, y1 = screenOf({ ax + 30, home[2], az + 6 })
    SelectUnits(nil)
    press(math.min(x0, x1), math.min(y0, y1), math.max(x0, x1), math.max(y0, y1))
    local got = selection()
    LOG("TEST click a box over the first group: " .. got)
    check("a box over a scout, a tank, a siege bot and an engineer", got, 'uel0101 uel0201 uel0303')
    -- small boxes over bare ground and beside a unit: 13 x 11 pixels
    for _, at in { { ax - 14, az - 14, 'bare ground' }, { ax + 8 + 1.2, az + 1.2, 'beside the tank' } } do
        SelectUnits(nil)
        local bx, by = screenOf({ at[1], home[2], at[2] })
        press(bx, by, bx + 13, by + 11)
        LOG("TEST click a 13 x 11 pixel box over " .. at[3] .. ": " .. selection())
    end
    settings('at the end')
    LOG("TEST done: " .. failed .. " failed")
end)
