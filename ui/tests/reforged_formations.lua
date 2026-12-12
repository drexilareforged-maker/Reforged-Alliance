-- Reforged formations (task Q3-sim area "Formations", 2026-12-11; F-sim-120 to F-sim-128): the slots the attack layout,
-- the second layout and the guard layout give, asked of /lua/formations.lua in the sim for units made for the test,
-- and one formation move in the game. In a Vanilla game the game's own layouts. Run as tools/reforged_tests.ps1's
-- game (cheats on, the test callbacks TestSpawn) with builder cmd's own test callbacks TestFormationSlots and
-- TestFormMove (work/cmd/tools/test_callbacks_cmd.lua, run_test_cmd.ps1 -MoreCallbacks), once as it is and once with
-- ReforgedMode = 'vanilla'. Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
-- Distances are in world units: a slot times (L + 2), L the engine's largest footprint of the units asked about.
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function Dist(dx, dy) return math.sqrt(dx * dx + dy * dy) end
local function near(a, b, tol) return a and b and math.abs(a - b) <= (tol or 0.05) end
local function r2(v) return v and (math.floor(v * 100 + 0.5) / 100) or v end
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

ForkThread(function()
    WaitSeconds(5)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local captured = {}
    local onSync = OnSync
    OnSync = function()
        if Sync and Sync.ReforgedTestSlots then
            for k, v in Sync.ReforgedTestSlots do captured[k] = v end
        end
        return onSync()
    end
    local cdr = GetArmyAvatars()[1]
    if not cdr then
        check("a commander", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local home = cdr:GetPosition()
    -- n units of a kind in rows of 10, 3 apart, from home + (dx, dz)
    local function spawn(bp, n, dx, dz)
        local before = idSet(ours('ALLUNITS'))
        local made = 0
        while made < n do
            local k = math.min(10, n - made)
            SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = bp, x = home[1] + dx, z = home[3] + dz + 3 * (made / 10), count = k } })
            made = made + k
        end
        WaitSeconds(1.5)
        local out = {}
        for _, u in ours('ALLUNITS') do
            if not before[u:GetEntityId()] and u:GetBlueprint().BlueprintId == bp then table.insert(out, u) end
        end
        return out
    end
    local function join(...)
        local out = {}
        for i = 1, arg.n do
            for _, u in arg[i] do table.insert(out, u) end
        end
        return out
    end
    local asked = 0
    -- the slots of a layout for those units, in world units: { L, fp, list = { { x, y, delay, rotate, accepts } } }
    local function slotsOf(units, layout)
        asked = asked + 1
        local tag = 't' .. asked
        local ids = {}
        for _, u in units do table.insert(ids, u:GetEntityId()) end
        SimCallback({ Func = 'TestFormationSlots', Args = { ids = ids, layout = layout, tag = tag } })
        local waited = 0
        while not captured[tag] and waited < 5 do
            WaitSeconds(0.1)
            waited = waited + 0.1
        end
        local r = captured[tag]
        if not r then
            check(layout .. " answered", false, true)
            return { list = {}, L = 1, fp = {} }
        end
        if not r.ok then check(layout .. " ran", r.err, nil) end
        local unit = r.L + 2
        local list = {}
        for _, s in r.slots or {} do
            local acc = {}
            for _, id in s.accepts or {} do acc[id] = true end
            table.insert(list, { x = s.x * unit, y = s.y * unit, delay = s.delay, rotate = s.rotate, accepts = acc, n = table.getn(s.accepts or {}) })
        end
        local fps = {}
        for id, f in r.fp or {} do table.insert(fps, id .. ' ' .. f) end
        table.sort(fps)
        LOG("TEST note: " .. layout .. " of " .. table.getn(units) .. " units: " .. table.getn(list) .. " slots, L " .. r.L .. ", footprints " .. table.concat(fps, ', '))
        return { list = list, L = r.L }
    end
    local function only(s, id) return s.accepts[id] and s.n == 1 end
    local function where(list)
        local t = {}
        for _, s in list do table.insert(t, '(' .. tostring(r2(s.x)) .. ',' .. tostring(r2(s.y)) .. ')') end
        return table.concat(t, ' ')
    end
    local function rows(list)
        local ys, at = {}, {}
        for _, s in list do
            local y = r2(s.y)
            if not at[y] then
                at[y] = {}
                table.insert(ys, y)
            end
            table.insert(at[y], s)
        end
        table.sort(ys, function(a, b) return a > b end)
        local out = {}
        for _, y in ys do
            table.sort(at[y], function(a, b) return a.x < b.x end)
            table.insert(out, at[y])
        end
        return out
    end
    local function xs(row)
        local t = {}
        for _, s in row or {} do table.insert(t, tostring(r2(s.x))) end
        return table.concat(t, ' ')
    end

    -- units for the layouts (far enough apart not to block each other)
    local tanks = spawn('uel0201', 30, 20, -30)
    check("30 tanks made", table.getn(tanks), 30)
    local fatboy = spawn('uel0401', 1, -30, -30)
    check("a Fatboy made", table.getn(fatboy), 1)
    local shields = spawn('uel0307', 4, 20, 10)
    check("4 mobile shields made", table.getn(shields), 4)
    local arty = spawn('uel0304', 4, 20, 16)
    check("4 tech 3 mobile artillery made", table.getn(arty), 4)
    local engineer = spawn('uel0105', 1, 20, 22)
    local fighters = spawn('uea0102', 25, -30, 10)
    check("25 fighters made", table.getn(fighters), 25)
    local bombers = spawn('uea0304', 6, -30, 30)
    check("6 strategic bombers made", table.getn(bombers), 6)
    local first = function(list, k)
        local t = {}
        for i = 1, k do table.insert(t, list[i]) end
        return t
    end

    if vanilla then
        -- the game's own layouts: no shield places in the guard rings, the last short row not centred
        local g = slotsOf(join(first(tanks, 12), shields), 'GuardFormation')
        local open = 0
        for _, s in g.list do
            if s.accepts['uel0201'] and s.accepts['uel0307'] then open = open + 1 end
        end
        check("Vanilla: every guard place takes tanks and shields alike", open, table.getn(g.list))
        local a = slotsOf(first(tanks, 11), 'AttackFormation')
        local back = rows(a.list)[2]
        local sum = 0
        for _, s in back or {} do sum = sum + s.x end
        LOG("TEST note: Vanilla 11 tanks, second row at x " .. xs(back))
        check("Vanilla: 11 tanks, the game's own second row is off centre", math.abs(sum) > 0.1, true)
    else
        -- F-sim-122: one unit at the origin
        local one = slotsOf(first(tanks, 1), 'AttackFormation')
        local s1 = one.list[1]
        check("one tank: one slot", table.getn(one.list), 1)
        check("one tank: at the origin", s1 and near(s1.x, 0) and near(s1.y, 0), true)
        check("one tank: the slot takes the tank alone", s1 and only(s1, 'uel0201'), true)
        check("one tank: start delay 0, turning on", s1 and (s1.delay .. ' ' .. tostring(s1.rotate)), '0 true')

        -- F-sim-122 test: 11 tanks, 8 in front, 3 centred behind at -1, 0, +1 cells (3 world units a cell)
        local a = slotsOf(first(tanks, 11), 'AttackFormation')
        local r = rows(a.list)
        check("11 tanks: two rows", table.getn(r), 2)
        check("11 tanks: front row x", xs(r[1]), '-10.5 -7.5 -4.5 -1.5 1.5 4.5 7.5 10.5')
        check("11 tanks: second row x", xs(r[2]), '-3 0 3')
        check("11 tanks: second row 3 behind", r[2] and r[2][1] and near(r[2][1].y, -3), true)
        check("11 tanks: second row start delay 1", r[2] and r[2][1] and r[2][1].delay, 1)

        -- F-sim-123 test: 30 units, attack 10 wide in 3 rows, second layout 6 wide in 5 rows
        local a30 = slotsOf(tanks, 'AttackFormation')
        local r30 = rows(a30.list)
        check("30 tanks, attack: 3 rows", table.getn(r30), 3)
        check("30 tanks, attack: 10 wide", r30[1] and table.getn(r30[1]), 10)
        local g30 = slotsOf(tanks, 'GrowthFormation')
        local q30 = rows(g30.list)
        check("30 tanks, second layout: 5 rows", table.getn(q30), 5)
        check("30 tanks, second layout: 6 wide", q30[1] and table.getn(q30[1]), 6)

        -- F-sim-120 test: 20 tanks and a Fatboy: the tanks 3 apart, the Fatboy in a place of its own
        local big = slotsOf(join(first(tanks, 20), fatboy), 'AttackFormation')
        local small, fb = {}, {}
        for _, s in big.list do
            if only(s, 'uel0201') then table.insert(small, s) elseif only(s, 'uel0401') then table.insert(fb, s) end
        end
        check("tanks and a Fatboy: 20 places for tanks alone", table.getn(small), 20)
        check("tanks and a Fatboy: 1 place for the Fatboy alone", table.getn(fb), 1)
        local nearest, apart = 1000, 1000
        for i, s in small do
            for j, t in small do
                if i ~= j then nearest = math.min(nearest, Dist(s.x - t.x, s.y - t.y)) end
            end
            if fb[1] then apart = math.min(apart, Dist(s.x - fb[1].x, s.y - fb[1].y)) end
        end
        check("tanks and a Fatboy: the tanks 3 apart", r2(nearest), 3)
        LOG("TEST note: the Fatboy at " .. where(fb) .. ", the nearest tank " .. r2(apart) .. " from it")
        check("tanks and a Fatboy: no tank within 6 of the Fatboy", apart >= 6, true)

        -- F-sim-121 test: 8 tanks, 4 tech 3 artillery, 2 shields and an engineer
        local mix = slotsOf(join(first(tanks, 8), arty, first(shields, 2), engineer), 'AttackFormation')
        local rm = rows(mix.list)
        local function rowOf(id)
            for i, row in rm do
                for _, s in row do
                    if s.accepts[id] then return i end
                end
            end
        end
        check("mixed: the tanks in the front row", r2(rm[1] and table.getn(rm[1])), 8)
        local tankFront = true
        for _, s in rm[1] or {} do tankFront = tankFront and only(s, 'uel0201') end
        check("mixed: the front row takes tanks alone", tankFront, true)
        check("mixed: the shields in the second row", rowOf('uel0307'), 2)
        check("mixed: the artillery in the second row (8-wide block, 2 rows)", rowOf('uel0304'), 2)
        LOG("TEST note: mixed rows: " .. xs(rm[1]) .. " / " .. xs(rm[2]) .. " / " .. xs(rm[3]))

        -- F-sim-125 test: 25 fighters (grid 4): a chevron in front, a row of 3 arcing forward, the last centred
        local f25 = slotsOf(fighters, 'AttackFormation')
        local L = f25.list
        local H = math.sqrt(3) / 2
        check("25 fighters: 25 slots", table.getn(L), 25)
        check("25 fighters: the tip at the origin", L[1] and near(L[1].x, 0) and near(L[1].y, 0), true)
        check("25 fighters: the first chevron's second place", L[2] and near(L[2].x, -2) and near(L[2].y, -4 * H), true)
        check("25 fighters: the first chevron's last place", L[5] and near(L[5].x, 4) and near(L[5].y, -8 * H), true)
        check("25 fighters: row 2's centre chevron", L[6] and near(L[6].x, 0) and near(L[6].y, -8 * H), true)
        check("25 fighters: row 2's right chevron, forward", L[11] and near(L[11].x, 10) and near(L[11].y, -4 * H), true)
        check("25 fighters: row 2's left chevron, forward", L[16] and near(L[16].x, -10) and near(L[16].y, -4 * H), true)
        check("25 fighters: the last chevron centred", L[21] and near(L[21].x, 0) and near(L[21].y, -16 * H), true)
        check("25 fighters: the slots take fighters", L[1] and only(L[1], 'uea0102'), true)
        local f4 = slotsOf(first(fighters, 4), 'AttackFormation')
        LOG("TEST note: 4 fighters at " .. where(f4.list))
        check("4 fighters: two pairs, no tip", f4.list[1] and near(f4.list[1].x, -2) and near(f4.list[1].y, -4 * H)
            and f4.list[4] and near(f4.list[4].x, 4), true)

        -- F-sim-126 and F-sim-128: 6 strategic bombers (footprint 4, grid 6); the second layout spaces them 1.2 x
        local b6 = slotsOf(bombers, 'GrowthFormation')
        local B = b6.list
        LOG("TEST note: 6 bombers, second layout, at " .. where(B))
        check("6 bombers, second layout: 6 slots", table.getn(B), 6)
        check("6 bombers, second layout: a leader at the origin", B[1] and near(B[1].x, 0) and near(B[1].y, 0), true)
        check("6 bombers, second layout: the centre file", B[2] and near(B[2].x, 0) and near(B[2].y, -2 * H * 7.2), true)
        check("6 bombers, second layout: the file 2.5 cells right", B[3] and near(B[3].x, 18) and near(B[3].y, -H * 7.2), true)
        check("6 bombers, second layout: the last in the centre", B[6] and near(B[6].x, 0) and near(B[6].y, -6 * H * 7.2), true)
        local b6a = slotsOf(bombers, 'AttackFormation')
        check("6 bombers, attack: a chevron 6 a cell", b6a.list[2] and near(b6a.list[2].x, -3) and near(b6a.list[2].y, -6 * H), true)

        -- F-sim-127 test: 12 tanks and 4 shields guard: 12 at 6 with a shield every third place, 4 more at 9
        local g = slotsOf(join(first(tanks, 12), shields), 'GuardFormation')
        local G = g.list
        check("guard: 16 places", table.getn(G), 16)
        local ring1, ring2, shieldAt = 0, 0, {}
        for i, s in G do
            local d = math.sqrt(s.x * s.x + s.y * s.y)
            if near(d, 6) then ring1 = ring1 + 1 elseif near(d, 9) then ring2 = ring2 + 1 end
            if only(s, 'uel0307') then table.insert(shieldAt, tostring(i)) end
        end
        check("guard: 12 at 6", ring1, 12)
        check("guard: 4 at 9", ring2, 4)
        check("guard: the shield places", table.concat(shieldAt, ' '), '3 6 9 12')
        check("guard: the other places refuse shields", G[1] and G[1].accepts['uel0201'] and not G[1].accepts['uel0307'], true)
        check("guard: place 12 straight behind", G[12] and near(G[12].x, 0) and near(G[12].y, -6), true)
        check("guard: turning off", G[1] and G[1].rotate, false)
        local g1 = slotsOf(first(tanks, 1), 'GuardFormation')
        check("guard, one tank: straight behind at 6", g1.list[1] and near(g1.list[1].x, 0) and near(g1.list[1].y, -6), true)
    end

    -- a formation move: 20 tanks and a Fatboy; the tanks end 3 apart in Reforged, spread by the Fatboy in Vanilla
    local mover = join(first(tanks, 20), fatboy)
    local ids = {}
    for _, u in mover do table.insert(ids, u:GetEntityId()) end
    local tx, tz = home[1] + 10, home[3] - 60
    local function centre()
        local x, z = 0, 0
        for i = 1, 20 do
            local p = tanks[i]:GetPosition()
            x, z = x + p[1] / 20, z + p[3] / 20
        end
        return x, z
    end
    local x0, z0 = centre()
    SimCallback({ Func = 'TestFormMove', Args = { ids = ids, x = tx, z = tz, layout = 'AttackFormation' } })
    local waited = 0
    while waited < 120 do
        WaitSeconds(5)
        waited = waited + 5
        local cx, cz = centre()
        if waited >= 30 and Dist(cx - tx, cz - tz) < 8 then break end
    end
    WaitSeconds(10)
    local x1, z1 = centre()
    local fp = fatboy[1] and fatboy[1]:GetPosition()
    LOG("TEST note: the tanks' centre went from " .. r2(Dist(x0 - tx, z0 - tz)) .. " to " .. r2(Dist(x1 - tx, z1 - tz)) ..
        " from the goal in " .. waited .. " s; the Fatboy " .. (fp and r2(Dist(fp[1] - tx, fp[3] - tz)) or '?') .. " from it")
    check("the formation move took the tanks to the goal (centre within 15)", Dist(x1 - tx, z1 - tz) < 15, true)
    local d = {}
    for i = 1, 20 do
        local p = tanks[i]:GetPosition()
        local best = 1000
        for j = 1, 20 do
            if j ~= i then
                local q = tanks[j]:GetPosition()
                best = math.min(best, Dist(p[1] - q[1], p[3] - q[3]))
            end
        end
        table.insert(d, best)
    end
    table.sort(d)
    local median = (d[10] + d[11]) / 2
    local minX, maxX, minZ, maxZ = 1e9, -1e9, 1e9, -1e9
    for i = 1, 20 do
        local p = tanks[i]:GetPosition()
        minX, maxX = math.min(minX, p[1]), math.max(maxX, p[1])
        minZ, maxZ = math.min(minZ, p[3]), math.max(maxZ, p[3])
    end
    local wide = math.max(maxX - minX, maxZ - minZ)
    LOG("TEST note: after the formation move, the tanks' nearest neighbours: median " .. r2(median) .. ", from " .. r2(d[1]) ..
        " to " .. r2(d[20]) .. "; the tanks stand " .. r2(maxX - minX) .. " by " .. r2(maxZ - minZ))
    -- (the slots: 12 tanks a row, 3 apart, so 33 wide. The game's own layout spreads them 8 apart by the Fatboy's
    --  footprint (the engine's formation log, MOHO64_DEBUG_FORM: offsets in steps of 8), but its units do not reach
    --  those places within the wait: Vanilla's end positions are only noted.)
    if not vanilla then
        check("Reforged move: the tanks 3 apart, 12 a row (25 to 40 wide)", wide >= 25 and wide <= 40, true)
    end
    LOG("TEST done: " .. failed .. " failed")
end)
