-- [312] (2026-12-31, a player's wish) The Dive button and the dive key with a MIXED group of submarines. Reforged: with some on
-- the surface and some below, the first click takes the upper ones below and leaves the others there; the next click brings
-- all of them up. A ship in the selection counts for nothing. Four submarines and a destroyer in the water at SCMP_009's
-- corner. (Vanilla: the button's code is the game's own; rules1_divenow_ui.lua looks at it.) Run as the other fix tests;
-- needs cheats (TestSpawn). The last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end

ForkThread(function()
    WaitSeconds(5)
    local O = import('/lua/ui/game/orders.lua')
    local function ours(category)
        UISelectionByCategory(category, false, false, false, false)
        local list = GetSelectedUnits() or {}
        SelectUnits(nil)
        return list
    end
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'ues0203', x = 16, z = 16, count = 4 } })
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'ues0201', x = 24, z = 40, count = 1 } })
    WaitSeconds(4)
    local subs, ships = ours('SUBMERSIBLE'), ours('DESTROYER')
    check("four submarines", table.getn(subs), 4)
    check("a destroyer", table.getn(ships), 1)
    if table.getn(subs) ~= 4 or not ships[1] then LOG("TEST done: " .. (failed + 1) .. " failed") return end
    local everybody = { subs[1], subs[2], subs[3], subs[4], ships[1] }
    -- which are below: "1101" = the third is up
    local function state()
        local s = ''
        for _, u in subs do s = s .. (GetIsSubmerged({ u }) == -1 and '1' or '0') end
        return s
    end
    local function waitFor(want, seconds)
        for i = 1, seconds * 5 do
            if state() == want then return want end
            WaitSeconds(0.2)
        end
        return state()
    end
    -- the states seen while waiting: a boat that was below must never come up meanwhile
    local function watch(want, seconds, keep)
        local rose = false
        for i = 1, seconds * 5 do
            for k = 1, 4 do
                if string.sub(keep, k, k) == '1' and string.sub(state(), k, k) == '0' then rose = true end
            end
            WaitSeconds(0.2)
        end
        return state(), rose
    end
    local function click(units)
        SelectUnits(units)
        WaitSeconds(1)
        local b = O.ReforgedOrderButton('RULEUCC_Dive')
        if not b then return false end
        b._data.behavior(b, { Left = true })
        return true
    end
    local all, none = '1111', '0000'
    -- from whatever state they are made in: all below
    if state() ~= all then import('/moho64ui/reforged/unitkeys.lua') SelectUnits(subs) WaitSeconds(0.5) import('/moho64ui/reforged/unitkeys.lua').DiveAll(true) end
    check("all below at the start", waitFor(all, 30), all)

    check("two of them chosen: the button is there", click({ subs[1], subs[3] }), true)
    check("... both come up, the others stay below", waitFor('0101', 30), '0101')

    check("all four and the ship: the button is there", click(everybody), true)
    local now, rose = watch(all, 15, '0101')
    check("the first click: all four are below", now, all)
    check("... and none that was below came up on the way", rose, false)
    check("... the ship has no order", table.getn(ships[1]:GetCommandQueue() or {}), 0)

    click(everybody)
    check("the next click: all four come up", waitFor(none, 30), none)
    WaitSeconds(3)
    check("... and stay up", state(), none)

    -- a click while they are on the way below changes nothing
    click({ subs[2] })
    check("one goes below", waitFor('0100', 30), '0100')
    click(everybody)
    O.ReforgedDiveBehavior(O.ReforgedOrderButton('RULEUCC_Dive'), { Left = true })
    now, rose = watch(all, 15, '0100')
    check("two clicks at once: all four are below", now, all)
    check("... and the one below stayed", rose, false)

    -- the key does as the button
    click({ subs[4] })
    check("one comes up", waitFor('1110', 30), '1110')
    SelectUnits(everybody)
    WaitSeconds(1)
    O.ToggleDiveOrder()
    now, rose = watch(all, 15, '1110')
    check("the dive key: all four are below", now, all)
    check("... and none came up on the way", rose, false)
    O.ToggleDiveOrder()
    check("the key again: all four come up", waitFor(none, 30), none)
    SelectUnits(nil)
    LOG("TEST done: " .. failed .. " failed")
end)
