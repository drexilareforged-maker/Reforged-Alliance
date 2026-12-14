-- (TEST ONLY, builder notify2, PR-47) Our other windows built the same way as the Notify window (a background bitmap and
-- its controls as siblings under one group): is each button the control under the cursor (moho64ui_ControlAt), as a
-- real click finds it? Logs "TEST ok"/"TEST FAIL" per button; the windows are taken down by script afterwards.
local failed = 0
local function Center(c) return (c.Left() + c.Right()) / 2, (c.Top() + c.Bottom()) / 2 end
local function Hit(what, c)
    if not c then
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": no such control")
        return
    end
    local x, y = Center(c)
    local at = moho64ui_ControlAt(x, y)
    local p = at
    while p do
        if p == c then LOG("TEST ok   " .. what .. ": under the cursor") return end
        p = p:GetParent()
    end
    failed = failed + 1
    LOG("TEST FAIL " .. what .. ": another control under the cursor (depth " .. tostring(at and at.Depth()) .. ", the button's " .. tostring(c.Depth()) .. ")")
end
local function Esc(what, closed)
    if closed then LOG("TEST ok   " .. what .. ": Escape closes the window")
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": Escape left the window open") end
end
local function Try(name, f)
    local ok, why = pcall(f)
    if not ok then LOG("TEST note: " .. name .. ": " .. tostring(why)) end
end
ForkThread(function()
    WaitSeconds(4)
    Try("scenario", function()
        local m = import('/moho64ui/reforged/scenario.lua')
        m.Open()
        Hit("Scenario: Close", m.dialog and m.dialog.close)
        Hit("Scenario: Next", m.dialog and m.dialog.next)
        moho64ui_Key(27)
        Esc("Scenario", not m.IsOpen())
        if m.IsOpen() then m.Open() end
    end)
    Try("network statistics", function()
        local m = import('/moho64ui/reforged/netstats.lua')
        m.Open('reforged_network_stats')
        Hit("Network statistics: X", m.Panel() and m.Panel().closeButton)
        local x, y = Center(m.Panel().closeButton)
        x, y = x - 100, y + 30   -- a click in the window gives it the keyboard
        moho64ui_MouseMove(x, y); moho64ui_MouseButton('Left', true, x, y); moho64ui_MouseButton('Left', false, x, y)
        moho64ui_Key(27)
        Esc("Network statistics", not m.IsOpen())
        m.Close()
    end)
    Try("team kill", function()
        local m = import('/moho64ui/reforged/teamkill.lua')
        m.Open({ time = 10, killer = 2, victim = 1 })
        Hit("Team kill: Forgive", m.dialog and m.dialog.forgive)
        moho64ui_Key(27)
        Esc("Team kill", not m.IsOpen())
        m.Close()
    end)
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
