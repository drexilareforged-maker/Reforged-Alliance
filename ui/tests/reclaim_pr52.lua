-- PR-52 (reclaim2): the reclaim mode through a chain of clicks (hand jitter, double clicks, a target gone between clicks). Own generators piled up, another engineer among them.
-- With Shift held the mode must stay after every click; without Shift it ends after the first order, and the next
-- click is a plain selection (never an assist). Run as a game test with CheatsEnabled and the test callback TestSpawn (tools/reforged_tests.ps1 -Callbacks), --frames 12000.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local commandmode = import("/lua/ui/game/commandmode.lua")
local issued = {}
local onIssued = commandmode.OnCommandIssued
commandmode.OnCommandIssued = function(command)
    table.insert(issued, tostring(command.CommandType) .. (command.Clear and "!" or "+"))
    return onIssued(command)
end
local function mode()
    local m = commandmode.GetCommandMode()
    if m and m[1] then return m[1] .. ":" .. tostring(m[2] and m[2].name or "") end
    return "none"
end
local function queue(u)
    local t = {}
    for _, c in (u and u:GetCommandQueue() or {}) do table.insert(t, c.type) end
    return table.concat(t, " ")
end
local function made(bp, category)
    UISelectionByCategory(category, false, false, false, false)
    local found = {}
    for _, u in GetSelectedUnits() or {} do
        if u:GetBlueprint().BlueprintId == bp then table.insert(found, u) end
    end
    SelectUnits(nil)
    return found
end

ForkThread(function()
    WaitSeconds(16)
    local view = import("/lua/ui/game/worldview.lua").viewLeft
    local acu = GetArmyAvatars()[1]
    local p = acu:GetPosition()
    local army = GetFocusArmy()
    local function spawn(bp, dx, dz)
        SimCallback({ Func = "TestSpawn", Args = { bp = bp, army = army, x = p[1] + dx, z = p[3] + dz, count = 1 } }, false)
    end
    for i = 0, 5 do spawn("ueb1101", 8 + 3 * math.mod(i, 3), 8 + 3 * math.floor(i / 3)) end
    spawn("uel0105", 9.5, 10)
    spawn("uel0105", 12, 14)
    WaitSeconds(3)
    local gens = made("ueb1101", "STRUCTURE")
    local engs = made("uel0105", "ENGINEER")
    check("six generators and two engineers made", table.getn(gens) .. " " .. table.getn(engs), "6 2")
    local anchor = { p[1] + 12, p[2], p[3] + 11 }
    GetCamera("WorldCamera"):SnapTo(anchor, nil, 45)
    WaitSeconds(1)

    local function click(u, shiftDown)
        local at = u:GetPosition()
        local s = view:Project(at)
        moho64ui_MouseMove(s.x, s.y)
        WaitSeconds(0.2)
        local mods = shiftDown and "Shift" or ""
        moho64ui_MouseButton("Left", true, s.x, s.y, mods)
        moho64ui_MouseButton("Left", false, s.x, s.y, mods)
        WaitSeconds(0.5)
    end

    local function note(s) LOG("TEST note: " .. s .. " | mode " .. mode() .. " | issued " .. table.concat(issued, " ")) end
    local function fresh(shift)
        issued = {}
        IssueCommand("Stop")
        SelectUnits({ acu, engs[1], engs[2] })
        WaitSeconds(0.5)
        if shift then moho64ui_Key(306, "Shift", "down") WaitSeconds(0.2) end
        commandmode.StartCommandMode("order", { name = "RULEUCC_Reclaim" })
        WaitSeconds(0.3)
    end
    local function clickd(u, mods)
        local s = view:Project(u:GetPosition())
        moho64ui_MouseMove(s.x, s.y)
        WaitSeconds(0.1)
        moho64ui_MouseButton("Left", true, s.x, s.y, mods)
        moho64ui_MouseButton("Left", false, s.x, s.y, mods)
        WaitSeconds(0.3)
    end
    local function note(s) LOG("TEST note: " .. s .. " | mode " .. mode() .. " | issued " .. table.concat(issued, " ")) end
    local RM = "order:RULEUCC_Reclaim"
    local function setup(shift)
        issued = {}
        commandmode.EndCommandMode(true)
        IssueCommand("Stop")
        SelectUnits({ acu, engs[1], engs[2] })
        WaitSeconds(0.5)
        if shift then moho64ui_Key(306, "Shift", "down") WaitSeconds(0.2) end
        commandmode.StartCommandMode("order", { name = "RULEUCC_Reclaim" })
        WaitSeconds(0.3)
    end
    local function release()
        moho64ui_Key(306, "", "up") WaitSeconds(0.3)
    end
    local function click(u, mods, jit, dbl)
        local s = view:Project(u:GetPosition())
        moho64ui_MouseMove(s.x, s.y)
        WaitSeconds(0.1)
        local m = (mods or "") .. (dbl and " Double" or "")
        moho64ui_MouseButton("Left", true, s.x, s.y, m)
        if jit and jit > 0 then
            moho64ui_MouseMove(s.x + jit, s.y + jit)
            WaitSeconds(0.05)
        end
        moho64ui_MouseButton("Left", false, s.x + (jit or 0), s.y + (jit or 0), m)
        WaitSeconds(0.4)
    end
    local function targets(u)
        local t = {}
        for _, c in (u and u:GetCommandQueue() or {}) do
            if c.type == "Reclaim" and c.position then table.insert(t, string.format("%.0f,%.0f", c.position[1], c.position[3])) end
        end
        return t
    end
    -- 1. Shift held: five clicks, the mode stays, five reclaim orders on five different generators
    setup(true)
    for i = 1, 5 do click(gens[i], "Shift") end
    check("Shift: the mode stays through five clicks", mode(), RM)
    check("Shift: five reclaim orders", table.concat(issued, " "), "Reclaim+ Reclaim+ Reclaim+ Reclaim+ Reclaim+")
    release()
    check("Shift let go: the mode ends", mode(), "none")
    WaitSeconds(12)
    -- 2. hand jitter between press and release (before: 6 pixels and more made a box, no order, the mode gone)
    for _, jit in { 2, 5, 7, 10 } do
        setup(true)
        local g
        for i = 1, 6 do if not gens[i]:IsDead() and not g then g = gens[i] end end
        click(g, "Shift", jit)
        check("Shift click with " .. jit .. " px of hand jitter keeps the mode", mode(), RM)
        check("...and gives its reclaim order", issued[table.getn(issued)], "Reclaim+")
        release()
    end
    -- a real box still ends the mode, as the user asked (90 px: a small one with Shift is a slip of the hand, TODO 239)
    setup(true)
    do
        local s = view:Project(gens[6]:GetPosition())
        moho64ui_MouseMove(s.x, s.y) WaitSeconds(0.1)
        moho64ui_MouseButton("Left", true, s.x, s.y, "Shift")
        moho64ui_MouseMove(s.x + 90, s.y + 90) WaitSeconds(0.1)
        moho64ui_MouseButton("Left", false, s.x + 90, s.y + 90, "Shift")
        WaitSeconds(0.5)
    end
    check("a real box ends the mode (with Shift too)", mode(), "none")
    release()
    -- 3. a double click's second press on another generator is its own order, not the first target again
    IssueCommand("Stop") WaitSeconds(1)
    setup(true)
    local live = {}
    for i = 1, 6 do if not gens[i]:IsDead() then table.insert(live, gens[i]) end end
    click(live[1], "Shift")
    click(live[2], "Shift", 0, true)
    local tg = targets(acu)
    LOG("TEST note: queue targets " .. table.concat(tg, " | "))
    check("a double click: two orders on two generators", table.getn(tg) >= 2 and tg[1] ~= tg[2], true)
    check("a double click keeps the mode", mode(), RM)
    release()
    -- 4. no Shift: the order ends the mode, and the next click gives no assist
    setup(false)
    click(live[3], "")
    check("no Shift: the click gives a reclaim", issued[table.getn(issued)], "Reclaim!")
    check("no Shift: the mode ends", mode(), "none")
    click(live[4], "")
    local bad = false
    for _, c in issued do if string.find(c, "Guard") then bad = true end end
    check("the next click gives no assist", bad, false)
    LOG("TEST done: " .. failed .. " failed")
    WaitSeconds(1)
    ExitApplication()
end)