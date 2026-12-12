-- The economy panel's extractor upgrade buttons (a player's report on ui-56, 2026-12-11: one click upgraded every idle
-- extractor of the tier and stalled the economy). Now a click upgrades ONE, Shift and a click FIVE, in a fixed order
-- (lowest tier, then nearest the commander, then the lowest entity id), and only while the economy can carry each one
-- (ui/data/reforged/hud.lua UpgradeExtractors). Clicked with the mouse on the panel's own buttons. The economy is the
-- game's own where it says so; elsewhere GetEconomyTotals is stood in for, so the counts do not hang on the moment.
-- Run with work/bugs2/run_test.ps1 -Callbacks -Fp (the player against the original's easy AI on Seton's Clutch; cheats
-- on; the test callback TestSpawn; with -ThreeArmies too). Every check logs "TEST ok ..." or "TEST FAIL ..."; the last
-- line is "TEST done: <n> failed".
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
    local before = GetSelectedUnits()
    UISelectionByCategory(category, false, false, false, false)
    local list = GetSelectedUnits() or {}
    SelectUnits(before)
    return list
end
local function ids(list)
    local out = {}
    for i, u in list do out[i] = u:GetEntityId() end
    return table.concat(out, ',')
end
local function spawn(bp, x, z)
    SimCallback({ Func = 'TestSpawn', Args = { bp = bp, army = 1, x = x, z = z, count = 1 } }, false)
end
-- a stand-in for the economy: per tick, as the game's own (income, asked for, stored)
local function economy(massIncome, energyIncome, massStored, energyStored)
    return function()
        return {
            income = { MASS = massIncome / 10, ENERGY = energyIncome / 10 },
            lastUseRequested = { MASS = 0, ENERGY = 0 }, lastUseActual = { MASS = 0, ENERGY = 0 },
            stored = { MASS = massStored or 0, ENERGY = energyStored or 0 },
            maxStorage = { MASS = 1000, ENERGY = 5000 },
        }
    end
end

ForkThread(function()
    WaitSeconds(5)
    local hud = import('/moho64ui/reforged/hud.lua')
    local cdr = GetArmyAvatars() and GetArmyAvatars()[1]
    local up1, up2 = hud.EconomyButtons()
    check("the panel's two buttons are made", up1 ~= nil and up2 ~= nil, true)
    if not cdr or not up1 then
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    check("the buttons have their tooltips", up1.oldHandleEvent ~= nil and up2.oldHandleEvent ~= nil, true)
    local home = cdr:GetPosition()
    local hx, hz = home[1], home[3]
    -- eight tech 1 extractors at known distances from the commander, made in a shuffled order so that their entity ids
    -- do not follow the distance (two at the same distance: the lower id first, here the one at -16), and two tech 2
    local t1At = { { 50, 10 }, { -16, 0 }, { 0, -44 }, { 16, 0 }, { -36, 0 }, { 0, 24 }, { -20, 30 }, { 30, 6 } }
    for _, d in t1At do spawn('ueb1103', hx + d[1], hz + d[2]) end
    spawn('ueb1202', hx - 60, hz)
    spawn('ueb1202', hx + 12, hz + 20)
    WaitSeconds(4)
    local t1 = ours('MASSEXTRACTION STRUCTURE TECH1')
    local t2 = ours('MASSEXTRACTION STRUCTURE TECH2')
    check("eight tech 1 extractors", table.getn(t1), 8)
    check("two tech 2 extractors", table.getn(t2), 2)
    -- the order the buttons must take them in, worked out here on its own
    local function sorted(list)
        local rows = {}
        for _, u in list do
            local p = u:GetPosition()
            local c = cdr:GetPosition()
            table.insert(rows, { u = u, d = (p[1] - c[1]) * (p[1] - c[1]) + (p[3] - c[3]) * (p[3] - c[3]), id = tonumber(u:GetEntityId()) })
        end
        table.sort(rows, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.id < b.id end)
        local out = {}
        for i, r in rows do out[i] = r.u end
        return out
    end
    local want1 = sorted(t1)
    local want2 = sorted(t2)
    LOG("TEST note: tech 1 in the expected order: " .. ids(want1) .. "; tech 2: " .. ids(want2))
    local byId = {}
    for i, u in t1 do byId[i] = u end
    table.sort(byId, function(a, b) return tonumber(a:GetEntityId()) < tonumber(b:GetEntityId()) end)
    check("the order is not the entity ids' order", ids(want1) ~= ids(byId), true)
    local function part(list, a, b)
        local out = {}
        for i = a, b do table.insert(out, list[i]) end
        return out
    end

    -- what each press told, as the buttons call it
    local told = {}
    local Before = hud.UpgradeExtractors
    hud.UpgradeExtractors = function(tier, count)
        local n, list = Before(tier, count)
        table.insert(told, { tier = tier, count = count, n = n, list = list or {} })
        return n, list
    end
    local function press(b, modifiers)
        local x, y = (b.Left() + b.Right()) / 2, (b.Top() + b.Bottom()) / 2
        moho64ui_MouseMove(x, y)
        WaitSeconds(0.1)
        moho64ui_MouseButton('Left', true, x, y, modifiers)
        WaitSeconds(0.05)
        moho64ui_MouseButton('Left', false, x, y, modifiers)
        WaitSeconds(0.1)
        return told[table.getn(told)]
    end
    SelectUnits({ cdr })
    local selectedBefore = ids(GetSelectedUnits() or {})

    -- 1. a click: one, the nearest
    local RealEconomy = _G.GetEconomyTotals
    _G.GetEconomyTotals = economy(1000, 10000)
    local r = press(up1)
    check("a click asks for one", r and r.count, 1)
    check("a click upgrades one", r and r.n, 1)
    check("it is the nearest tech 1 extractor", r and ids(r.list), ids(part(want1, 1, 1)))
    check("the selection is put back", ids(GetSelectedUnits() or {}), selectedBefore)
    WaitSeconds(2)
    check("that extractor is upgrading", want1[1]:IsIdle(), false)
    check("the next one is still idle", want1[2]:IsIdle(), true)

    -- 2. Shift and a click: five, the next five in the order (the two at one distance by entity id)
    r = press(up1, 'Shift')
    check("Shift and a click asks for five", r and r.count, 5)
    check("Shift and a click upgrades five", r and r.n, 5)
    check("they are the next five in the fixed order", r and ids(r.list), ids(part(want1, 2, 6)))
    WaitSeconds(2)
    local busy = 0
    for i = 1, 6 do if not want1[i]:IsIdle() then busy = busy + 1 end end
    check("six tech 1 extractors upgrading", busy, 6)
    check("the seventh still idle", want1[7]:IsIdle(), true)

    -- 3. the economy: room for one upgrade (15 mass a second; one takes 10): two quick presses (in one frame, before the
    -- simulation can show the first under way) start one only; the second weighs the first as already taken
    _G.GetEconomyTotals = economy(15, 1000)
    local na = hud.UpgradeExtractors(1, 1)
    local nb = hud.UpgradeExtractors(1, 1)
    check("with room for one, the first press upgrades it", na, 1)
    check("the second press at once starts none", nb, 0)
    local last = hud.State.notices[table.getn(hud.State.notices)] or ''
    check("the player is told why", string.find(last, 'Not enough to spare', 1, true) ~= nil, true)
    LOG("TEST note: " .. last)
    WaitSeconds(2)
    check("the seventh tech 1 extractor is upgrading", want1[7]:IsIdle(), false)
    check("the eighth still idle", want1[8]:IsIdle(), true)

    -- 4. the tech 2 button: its own tier, nearest first
    _G.GetEconomyTotals = economy(1000, 10000)
    r = press(up2, 'Shift')
    check("Upgrade T2 with Shift upgrades the two tech 2 extractors", r and r.n, 2)
    check("nearest first", r and ids(r.list), ids(want2))
    -- the order across tiers: the lowest tier first, whatever the distance
    check("the lowest tier goes first", ids(hud.ExtractorOrder({ want2[1], want1[7] })), ids({ want1[7], want2[1] }))

    -- 5. no room at all: the eighth extractor, and an economy with nothing to spare
    _G.GetEconomyTotals = economy(5, 1000)
    r = press(up1)
    check("with nothing to spare, a click starts none", r and r.n, 0)
    check("the eighth still idle after it", want1[8]:IsIdle(), true)
    _G.GetEconomyTotals = economy(1000, 10)
    r = press(up1)
    check("short of energy, a click starts none", r and r.n, 0)
    last = hud.State.notices[table.getn(hud.State.notices)] or ''
    check("the note names the energy", string.find(last, 'energy', 1, true) ~= nil, true)

    -- 6. the game's own economy: never more than one for a click
    _G.GetEconomyTotals = RealEconomy
    local m, e = hud.Spare(90)
    LOG(string.format("TEST note: the game's own economy: %.1f mass and %.1f energy a second to spare over 90 s", m, e))
    r = press(up1)
    check("on the game's own economy a click starts at most one", r and r.n <= 1, true)
    check("and only when it carries it", r and (r.n == 1) == (m >= 10 and e >= 60), true)
    hud.UpgradeExtractors = Before
    LOG("TEST done: " .. failed .. " failed")
end)
