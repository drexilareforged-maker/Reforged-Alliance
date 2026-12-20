-- [rules1] (2026-12-19; players' report 15.12 no. 25) The Dive button, the dive keys and "dive all" with a submarine on the move.
-- Reforged: a click without Shift turns the submarine over at once and its Move goes on; a second click turns it back; with
-- Shift the order is the game's own, queued behind the Move; the key (ToggleDiveOrder) and the dive-all key action do as the
-- click does. Vanilla: the click gives the queued order as ever (the layer changes only when the Move is over).
-- Run as the game with ui/tests/rules1_divenow_cb.lua as the sim test file (it holds the callback R1Move).
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local function note(what) LOG("TEST note: " .. what) end

ForkThread(function()
    WaitSeconds(5)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    note("a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local O = import('/lua/ui/game/orders.lua')
    local pics = false
    pcall(function() pics = SessionGetScenarioInfo().Options.R1Pics == 'yes' end)
    local function shot(name)
        if not pics or not moho64ui_CaptureForTests then return end
        WaitSeconds(0.8)
        pcall(function() moho64ui_CaptureForTests('D:/sc64-build/rules1/orders/pics/dive-' .. (vanilla and 'V' or 'R') .. '-' .. name .. '.png') end)
        WaitSeconds(0.3)
    end
    local function ours(category)
        UISelectionByCategory(category, false, false, false, false)
        local list = GetSelectedUnits() or {}
        SelectUnits(nil)
        return list
    end
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'ues0203', x = 16, z = 16, count = 1 } })
    WaitSeconds(3)
    local sub = ours('SUBMERSIBLE')[1]
    check("a submarine", sub ~= nil, true)
    if not sub then LOG("TEST done: " .. failed .. " failed") return end
    local p = sub:GetPosition()
    GetCamera("WorldCamera"):SnapTo({ p[1] + 40, p[2], p[3] }, nil, 80)
    local function submerged() return GetIsSubmerged({ sub }) == -1 end   -- (-1: all under; a submarine is made under)
    local function orders()
        local out = {}
        for _, c in sub:GetCommandQueue() or {} do table.insert(out, tostring(c.type)) end
        return table.concat(out, " ")
    end
    local function waitFor(fn, seconds)
        for i = 1, seconds * 5 do
            if fn() then return true end
            WaitSeconds(0.2)
        end
        return fn() and true or false
    end
    local away = true   -- (a Move to the place the submarine is at ends at once: the goals alternate)
    local function move()
        SimCallback({ Func = 'R1Move', Args = { id = sub:GetEntityId(), x = away and 106 or 16, z = 16 } })
        away = not away
        WaitSeconds(2)
    end
    local function button()
        return O.ReforgedOrderButton and O.ReforgedOrderButton('RULEUCC_Dive')
    end
    SelectUnits({ sub })
    WaitSeconds(1)
    local b = button()
    check("the orders panel has the Dive button", b ~= nil, true)
    if not b then LOG("TEST done: " .. failed .. " failed") return end
    local function clickDive(mods) b._data.behavior(b, mods) WaitSeconds(0.3) end

    -- (a submarine is made under water: every step turns it over from the state it is in)
    local function turned(was, seconds) return waitFor(function() return submerged() ~= was end, seconds or 20) end
    move()
    local x1 = sub:GetPosition()[1]
    local s0 = submerged()
    check("a submarine on the move", orders(), "Move")
    shot('1-moving')
    clickDive({ Left = true })
    if vanilla then
        check("Vanilla: the click queues the order (Move, Dive)", orders(), "Move Dive")
        WaitSeconds(3)
        check("Vanilla: the layer is not changed while the Move goes on", submerged(), s0)
        IssueUnitCommand({ sub }, "UNITCOMMAND_Stop")
        WaitSeconds(0.5)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    check("the click: the submarine turns over", turned(s0), true)
    check("... its orders are the Move alone", orders(), "Move")
    WaitSeconds(1)
    check("... and it keeps moving", sub:GetPosition()[1] > x1 + 3, true)
    shot('2-turned')
    local s1 = submerged()
    clickDive({ Left = true })
    check("a second click: it turns back", turned(s1), true)
    check("... its orders are still the Move alone", orders(), "Move")
    local s2 = submerged()
    O.ToggleDiveOrder()
    WaitSeconds(0.3)
    check("the dive key: it turns over again", turned(s2), true)
    check("... the Move goes on", orders(), "Move")
    -- a mixed selection (the commander on the land with the submarine): the submarine turns over, the commander is left alone
    local cdr = GetArmyAvatars()[1]
    move()
    SelectUnits({ sub, cdr })
    WaitSeconds(1)
    b = button()
    check("a mixed selection: the orders panel has the Dive button", b ~= nil, true)
    if b then
        local s3 = submerged()
        clickDive({ Left = true })
        check("... the click turns the submarine over", turned(s3), true)
        check("... its orders are the Move alone", orders(), "Move")
        check("... the commander has no order", table.getn(cdr:GetCommandQueue() or {}), 0)
    end
    move()
    SelectUnits({ sub })
    WaitSeconds(1)
    b = button()
    local s4 = submerged()
    clickDive({ Left = true })
    check("alone again: the click turns it over", turned(s4), true)
    move()
    local s5 = submerged()
    clickDive({ Left = true, Shift = true })
    check("Shift-click: the order is queued behind the Move (the game's own)", orders(), "Move Dive")
    WaitSeconds(2)
    check("... and the layer is not changed", submerged(), s5)
    IssueUnitCommand({ sub }, "UNITCOMMAND_Stop")
    WaitSeconds(1)
    check("stopped: no orders", orders(), "")
    -- dive all / surface all (the key actions of /moho64ui/reforged/unitkeys.lua)
    local K = import('/moho64ui/reforged/unitkeys.lua')
    move()
    local down = not submerged()   -- the key that turns it over from where it is
    local moved = K.DiveAll(down)
    check("dive all / surface all: the submarine is the one given the order", moved, 1)
    check("... the Move is its only order", orders(), "Move")
    check("... it turns over while the Move goes on", turned(not down), true)
    move()
    down = not submerged()
    moved = K.DiveAll(down)
    check("the other key: the submarine is given the order", moved, 1)
    check("... the Move goes on", orders(), "Move")
    check("... it turns over", turned(not down), true)
    SelectUnits(nil)
    LOG("TEST done: " .. failed .. " failed")
end)
