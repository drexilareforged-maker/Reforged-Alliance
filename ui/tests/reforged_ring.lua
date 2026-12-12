-- Reforged's ring-building (task AQ item 4, 2026-12-11): the assist rules (ring.lua's Rule, on stand-in units), an
-- assist (a real right click) on a tech 2 extractor that brings four storages (and whether the engineers' assist order
-- on an idle structure ends at once, so the ring that follows it is built: sim-p1.md's open F-sim-026), a second
-- assist that only finishes the ring, power round a radar and tech 2 artillery, tech 3 power led by a tech 3 engineer
-- with the others assisting it, the cap key and its double press (storages, then all eight fabricators) and its queued
-- twin, and in a Vanilla game none of it. Run as tools/reforged_tests.ps1's game (three armies, cheats on, TestSpawn),
-- headless (the clicks and the mouse need no picture), once as it is and once with ReforgedMode = 'vanilla'. Every
-- check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function ours(category)
    UISelectionByCategory(category, false, false, false, false)
    local list = GetSelectedUnits() or {}
    SelectUnits(nil)
    return list
end
local function idSet(list)
    local s = {}
    for _, u in list do s[u:GetEntityId()] = true end
    return s
end
local function ofKind(bp)
    local found = {}
    for _, u in ours('ALLUNITS') do
        if u:GetBlueprint().BlueprintId == bp then table.insert(found, u) end
    end
    return found
end
-- the units of a kind within r of a place
local function near(bp, at, r)
    local found = {}
    for _, u in ofKind(bp) do
        local p = u:GetPosition()
        if math.abs(p[1] - at[1]) <= r and math.abs(p[3] - at[3]) <= r then table.insert(found, u) end
    end
    return found
end
-- a unit's queue as "Guard BuildMobile BuildMobile ..." and the count of one type in it
local function queue(u)
    local out = {}
    for _, c in u:GetCommandQueue() or {} do table.insert(out, tostring(c.type)) end
    return table.concat(out, " ")
end
local function countIn(u, kind)
    local n = 0
    for _, c in u:GetCommandQueue() or {} do if c.type == kind then n = n + 1 end end
    return n
end

-- stand-in units for the rules: categories, a focus (upgrading) and an id
local function Fake(id, cats, upgrading)
    local set = {}
    for _, c in cats do set[c] = true end
    return {
        IsInCategory = function(self, c) return set[c] == true end,
        GetFocus = function(self) if upgrading then return {} end return nil end,
        GetUnitId = function(self) return id end,
    }
end

ForkThread(function()
    WaitSeconds(5)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local R = import('/moho64ui/reforged/ring.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local cdr = GetArmyAvatars()[1]
    if not cdr then
        check("a commander", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local home = cdr:GetPosition()
    local function at(dx, dz) return { home[1] + dx, home[2], home[3] + dz } end
    local function spawn(bp, n, dx, dz, step)
        local before = idSet(ours('ALLUNITS'))
        SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = bp, x = home[1] + dx, z = home[3] + dz, count = n, dx = step or 3 } })
        WaitSeconds(1.5)
        local out = {}
        for _, u in ofKind(bp) do
            if not before[u:GetEntityId()] then table.insert(out, u) end
        end
        return out
    end

    -- the key actions, their descriptions, the Options rows
    local actions = import('/lua/keymap/keymapper.lua').GetKeyActions()
    local descriptions = import('/lua/keymap/keydescriptions.lua').keyDescriptions
    check("the cap key's action is listed", actions['reforged_cap'] ~= nil, true)
    check("and its queued twin", actions['reforged_cap_queued'] ~= nil, true)
    check("both with descriptions", descriptions['reforged_cap'] ~= nil and descriptions['reforged_cap_queued'] ~= nil, true)
    local rows = 0
    for _, item in import('/lua/options/options.lua').options.gameplay.items do
        if type(item.key) == 'string' and string.find(item.key, '^reforged_cap_') then rows = rows + 1 end
    end
    check("the Options rows (Gameplay)", rows, vanilla and 0 or 5)
    if not vanilla then
        local HK = import('/moho64ui/reforged/hotkeys.lua')
        local bound = nil
        for _, preset in { 'alt', 'single', 'hotbuild' } do
            for k, v in HK.DefaultOrders(preset) or {} do
                if v == 'reforged_cap' or v == 'reforged_cap_queued' then bound = preset .. " " .. k end
            end
        end
        check("the cap keys are unbound in every preset", bound, nil)
    end

    -- 1. the assist rules on stand-ins (Reforged only: Vanilla never asks them)
    if not vanilla then
        local function rule(u, n, shift)
            local kind, keep = R.Rule(u, n, shift)
            return tostring(kind) .. " " .. tostring(keep)
        end
        local mex1 = Fake('ueb1103', { 'MASSEXTRACTION', 'STRUCTURE', 'TECH1' }, false)
        local mex1up = Fake('ueb1103', { 'MASSEXTRACTION', 'STRUCTURE', 'TECH1' }, true)
        local mex2 = Fake('ueb1202', { 'MASSEXTRACTION', 'STRUCTURE', 'TECH2' }, false)
        local mex2up = Fake('ueb1202', { 'MASSEXTRACTION', 'STRUCTURE', 'TECH2' }, true)
        local mex3 = Fake('ueb1302', { 'MASSEXTRACTION', 'STRUCTURE', 'TECH3' }, false)
        local radar1 = Fake('ueb3101', { 'RADAR', 'STRUCTURE', 'TECH1' }, false)
        local radar1up = Fake('ueb3101', { 'RADAR', 'STRUCTURE', 'TECH1' }, true)
        local radar2 = Fake('ueb3201', { 'RADAR', 'STRUCTURE', 'TECH2' }, false)
        local omni = Fake('ueb3104', { 'OMNI', 'STRUCTURE', 'TECH3' }, false)
        local art2 = Fake('ueb2303', { 'ARTILLERY', 'STRUCTURE', 'TECH2' }, false)
        local art3 = Fake('ueb2302', { 'ARTILLERY', 'STRUCTURE', 'TECH3' }, false)
        local artx = Fake('xab2307', { 'ARTILLERY', 'STRUCTURE', 'EXPERIMENTAL' }, false)
        local factory = Fake('ueb0101', { 'FACTORY', 'STRUCTURE', 'TECH1' }, false)
        check("fabricators off at first", Prefs.GetOption('reforged_cap_fabricators'), 0)
        check("tech 1 extractor, idle: nothing", rule(mex1, 1, false), "nil true")
        check("tech 1 extractor, upgrading, Shift, first: nothing yet", rule(mex1up, 1, true), "nil true")
        check("tech 1 extractor, upgrading, Shift, second: storages, memory cleared", rule(mex1up, 2, true), "storages false")
        check("tech 1 extractor, upgrading, no Shift, second: nothing", rule(mex1up, 2, false), "nil true")
        check("tech 2 extractor, idle: storages, memory cleared", rule(mex2, 1, false), "storages false")
        check("tech 2 extractor, upgrading, Shift, second: storages, memory kept", rule(mex2up, 2, true), "storages true")
        check("tech 2 extractor, upgrading, Shift, third, fabricators off: storages", rule(mex2up, 3, true), "storages true")
        check("tech 3 extractor: storages, memory kept", rule(mex3, 1, false), "storages true")
        check("tech 3 extractor, Shift, second, fabricators off: storages", rule(mex3, 2, true), "storages true")
        check("radar tech 1, idle: nothing", rule(radar1, 1, false), "nil true")
        check("radar tech 1, upgrading, Shift, second: power", rule(radar1up, 2, true), "power1 false")
        check("radar tech 2, idle: power", rule(radar2, 1, false), "power1 false")
        check("omni: power", rule(omni, 1, false), "power1 false")
        check("tech 2 artillery: tech 1 power", rule(art2, 1, false), "power1 false")
        check("tech 3 artillery: tech 3 power", rule(art3, 1, false), "power3 false")
        check("the Aeon rapid-fire artillery: nothing", rule(artx, 1, false), "nil true")
        check("a factory: nothing", rule(factory, 1, false), "nil true")
        Prefs.SetOption('reforged_cap_fabricators', 8)
        check("fabricators up to 8 set", Prefs.GetOption('reforged_cap_fabricators'), 8)
        check("tech 2 extractor, upgrading, Shift, third: fabricators (8)", rule(mex2up, 3, true), "fabricators8 false")
        check("tech 2 extractor, upgrading, no Shift, third: no fabricators", rule(mex2up, 3, false), "nil true")
        check("tech 3 extractor, Shift, second: fabricators (8)", rule(mex3, 2, true), "fabricators8 false")
        check("tech 3 extractor, no Shift, second: storages", rule(mex3, 2, false), "storages true")
        Prefs.SetOption('reforged_cap_fabricators', 4)
        check("tech 3 extractor, Shift, second, up to 4: fabricators (4)", rule(mex3, 2, true), "fabricators4 false")
        Prefs.SetOption('reforged_cap_fabricators', 0)
        Prefs.SetOption('reforged_cap_storages', 0)
        check("storages off: tech 2 extractor, nothing", rule(mex2, 1, false), "nil true")
        Prefs.SetOption('reforged_cap_storages', 1)
        Prefs.SetOption('reforged_cap_radar', 0)
        check("radar off: radar tech 2, nothing", rule(radar2, 1, false), "nil true")
        Prefs.SetOption('reforged_cap_radar', 1)
        Prefs.SetOption('reforged_cap_artillery2', 0)
        check("tech 2 artillery off: nothing", rule(art2, 1, false), "nil true")
        Prefs.SetOption('reforged_cap_artillery2', 1)
    end

    -- the economy for the builds (well away from the rings)
    spawn('ueb1301', 3, -50, -40, 10)
    spawn('ueb1302', 3, -50, -55, 4)

    local view = import("/lua/ui/game/worldview.lua").viewLeft
    local cam = GetCamera("WorldCamera")
    local commandmode = import("/lua/ui/game/commandmode.lua")
    local heard = {}
    local oldIssued = commandmode.OnCommandIssued
    commandmode.OnCommandIssued = function(command)
        table.insert(heard, command)
        return oldIssued(command)
    end
    local function look(u)
        cam:SnapTo(u:GetPosition(), nil, 60)
        WaitSeconds(0.5)
    end
    local function hover(u)
        look(u)
        local s = view:Project(u:GetPosition())
        moho64ui_MouseMove(s.x, s.y)
        WaitSeconds(0.3)
        return s
    end
    local function rightClickOn(u, with)
        local s = hover(u)
        heard = {}
        moho64ui_MouseButton("Right", true, s.x, s.y, with)
        moho64ui_MouseButton("Right", false, s.x, s.y, with)
        WaitSeconds(0.3)
    end

    -- the engineers: four tech 2 and one tech 3
    local engineers = spawn('uel0208', 4, 10, -8)
    local t3 = spawn('uel0309', 1, 10, -14)[1]
    check("four tech 2 engineers and a tech 3 one made", table.getn(engineers) .. " " .. tostring(t3 ~= nil), "4 true")
    if table.getn(engineers) < 4 or not t3 then
        commandmode.OnCommandIssued = oldIssued
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local e1 = engineers[1]

    -- 2. an assist on a tech 2 extractor: four storages (F-sim-022, F-sim-026)
    local mexAt = at(26, 12)
    local mex = spawn('ueb1202', 1, 26, 12)[1]
    check("a tech 2 extractor made", mex ~= nil, true)
    if mex then
        R.Last, R.Sent = nil, 0
        SelectUnits(engineers)
        rightClickOn(mex)
        local guard = nil
        for _, c in heard do if c.CommandType == 'Guard' and c.Target.Type == 'Entity' then guard = c end end
        check("the right click heard as a Guard of the extractor", guard and guard.Target.EntityId, mex:GetEntityId())
        check("a plain right click clears (no Shift)", guard and guard.Clear, true)
        if vanilla then
            check("Vanilla: no ring asked for", R.Sent, 0)
            WaitSeconds(1)
            check("Vanilla: the engineers only guard", queue(e1), "Guard")
            -- the simulation ignores a ring asked for straight
            SimCallback({ Func = 'ReforgedRing', Args = { target = mex:GetEntityId(), kind = 'storages', clear = false } }, true)
            WaitSeconds(1)
            check("Vanilla: a ring asked for straight is ignored", countIn(e1, 'BuildMobile'), 0)
            R.CapKey(false)
            check("Vanilla: the cap key does nothing", R.Sent, 0)
            SelectUnits(nil)
            commandmode.OnCommandIssued = oldIssued
            LOG("TEST done: " .. failed .. " failed")
            return
        end
        check("storages asked for", R.Last and R.Last.kind, 'storages')
        check("behind the assist (not cleared)", R.Last and R.Last.clear, false)
        WaitSeconds(0.5)
        LOG("TEST note: the engineer's queue 0.8 s after the assist: " .. queue(e1))
        check("the engineers hold four storage builds", countIn(e1, 'BuildMobile'), 4)
        -- F-sim-026: does the assist on an idle structure end at once, so the builds behind it start?
        local seen, waited = 0, 0
        while waited < 40 do
            WaitSeconds(1)
            waited = waited + 1
            seen = table.getn(near('ueb1106', mexAt, 3))
            if seen >= 1 and waited >= 2 then break end
        end
        LOG("TEST note: F-sim-026: the first storage seen after " .. waited .. " s; the engineer's queue then: " .. queue(e1))
        check("F-sim-026: the assist on the idle extractor ends and the ring is built", seen >= 1, true)
        waited = 0
        while waited < 60 and table.getn(near('ueb1106', mexAt, 3)) < 4 do
            WaitSeconds(1)
            waited = waited + 1
        end
        local storages = near('ueb1106', mexAt, 3)
        check("four storages round the extractor", table.getn(storages), 4)
        local sides = {}
        for _, s in storages do
            local p = s:GetPosition()
            table.insert(sides, string.format("%d,%d", math.floor(p[1] - mexAt[1] + 0.5), math.floor(p[3] - mexAt[3] + 0.5)))
        end
        table.sort(sides)
        check("on the four sides", table.concat(sides, " "), "-2,0 0,-2 0,2 2,0")

        -- 3. one storage lost, assisted again: only the gap is filled
        local all = 0
        while all < 30 do
            local done = 0
            for _, s in near('ueb1106', mexAt, 3) do if s:GetHealth() >= s:GetMaxHealth() then done = done + 1 end end
            if done >= 4 then break end
            WaitSeconds(1)
            all = all + 1
        end
        local lost = near('ueb1106', mexAt, 3)[1]
        if lost then
            SelectUnits({ lost })
            WaitSeconds(0.2)
            import('/moho64ui/reforged/selfdestruct.lua').Instant()
            WaitSeconds(1.5)
        end
        check("one storage gone", table.getn(near('ueb1106', mexAt, 3)), 3)
        WaitSeconds(0.6)
        SelectUnits(engineers)
        rightClickOn(mex)
        WaitSeconds(0.5)
        check("assisted again: storages asked for", R.Last and R.Last.kind, 'storages')
        check("only the gap ordered", countIn(e1, 'BuildMobile'), 1)
        waited = 0
        while waited < 40 and table.getn(near('ueb1106', mexAt, 3)) < 4 do
            WaitSeconds(1)
            waited = waited + 1
        end
        check("four storages again, none twice", table.getn(near('ueb1106', mexAt, 3)), 4)
    end

    -- 4. power round a tech 2 radar and tech 2 artillery (F-sim-024)
    local radar = spawn('ueb3201', 1, -20, 26)[1]
    if radar then
        SelectUnits(engineers)
        rightClickOn(radar)
        WaitSeconds(0.5)
        check("radar: power asked for", R.Last and R.Last.kind, 'power1')
        check("radar: four power generators ordered", countIn(e1, 'BuildMobile'), 4)
    end
    local art2 = spawn('ueb2303', 1, -34, 26)[1]
    if art2 then
        WaitSeconds(0.6)
        SelectUnits(engineers)
        rightClickOn(art2)
        WaitSeconds(0.5)
        check("tech 2 artillery: power asked for", R.Last and R.Last.kind, 'power1')
        check("tech 2 artillery: four power generators ordered", countIn(e1, 'BuildMobile'), 4)
    end

    -- 5. tech 3 power round tech 3 artillery (F-sim-025): the tech 3 engineer builds, the tech 2 ones assist it
    local art3 = spawn('ueb2302', 1, 40, -40)[1]
    if art3 then
        local team = { engineers[1], engineers[2], engineers[3], engineers[4], t3 }
        SelectUnits(team)
        rightClickOn(art3)
        WaitSeconds(0.5)
        check("tech 3 artillery: tech 3 power asked for", R.Last and R.Last.kind, 'power3')
        LOG("TEST note: tech 3 engineer: " .. queue(t3) .. "; a tech 2 one: " .. queue(e1))
        check("the tech 3 engineer builds the four", countIn(t3, 'BuildMobile'), 4)
        check("a tech 2 one builds none", countIn(e1, 'BuildMobile'), 0)
        local q = e1:GetCommandQueue() or {}
        check("but assists the tech 3 engineer (its last order a Guard)", q[table.getn(q)] and q[table.getn(q)].type, 'Guard')
    end

    -- 6. the cap key over a tech 1 extractor: storages; at once again: all eight fabricators; a third: nothing
    local mex1 = spawn('ueb1103', 1, -12, -30)[1]
    if mex1 then
        SelectUnits(engineers)
        WaitSeconds(0.2)
        hover(mex1)
        R.Last = nil
        R.CapKey(false)
        check("cap key: storages", R.Last and R.Last.kind, 'storages')
        check("cap key: the selection's orders cleared first", R.Last and R.Last.clear, true)
        R.CapKey(false)
        check("pressed again at once: fabricators, all eight", R.Last and R.Last.kind, 'fabricators8')
        check("behind the storages (not clearing them)", R.Last and R.Last.clear, false)
        R.CapKey(false)
        check("a third press: nothing", R.Last, 'pressed again too soon')
        WaitSeconds(0.8)
        LOG("TEST note: after the cap key: " .. queue(e1))
        check("no assist left in the queue", countIn(e1, 'Guard'), 0)
        check("four storages and eight fabricators ordered", countIn(e1, 'BuildMobile'), 12)
        -- the queued twin over the radar: its power behind those
        if radar then
            WaitSeconds(0.6)
            hover(radar)
            R.CapKey(true)
            check("queued cap key over the radar: power", R.Last and R.Last.kind .. " " .. tostring(R.Last.clear), 'power1 false')
            WaitSeconds(0.8)
            check("its four behind the twelve", countIn(e1, 'BuildMobile'), 16)
        end
        -- over open ground: nothing
        local p1 = mex1:GetPosition()
        hover(mex1)
        local s = view:Project({ p1[1] + 9, p1[2], p1[3] + 9 })
        moho64ui_MouseMove(s.x, s.y)
        WaitSeconds(0.3)
        R.CapKey(false)
        check("cap key over open ground: nothing", R.Last, 'no structure of yours under the mouse')
    end

    SelectUnits(nil)
    commandmode.OnCommandIssued = oldIssued
    LOG("TEST done: " .. failed .. " failed")
end)
