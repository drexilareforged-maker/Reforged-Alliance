-- (builder notify2, PR-47; run by work/notify2/tools/run_set.sh) The Notify Management window driven as a player drives it: opened from every place
-- that opens it (the game menu's row, clicked with the mouse; the key action; the chat's /notify screen, typed), then
-- every kind of control pressed with the mouse through the program's own input path (moho64ui_MouseMove/MouseButton:
-- the control under the cursor, input capture, depths, as a real click), Escape pressed, and pictures taken.
-- Session options: N2Out (pictures folder), N2Tag (picture name prefix).
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; "TEST note ..." says what was found; the last line "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function note(s) LOG("TEST note: " .. s) end
local o = ((SessionGetScenarioInfo() or {}).Options) or {}
local out = o.N2Out or 'D:/sc64-build/notify2/scratch'
local tag = o.N2Tag or 'x'
local function Picture(name)
    if moho64ui_CaptureForTests then
        moho64ui_CaptureForTests(out .. '/' .. tag .. '-' .. name .. '.png')
        WaitSeconds(0.4)
    end
end

local function Center(c)
    return (c.Left() + c.Right()) / 2, (c.Top() + c.Bottom()) / 2
end
-- what the program finds under a point: the control itself, one inside the window, or something else
local function Describe(c, d)
    if not c then return 'nothing' end
    local depth = 0
    local p = c
    while p do
        if d and p == d.group then return (depth == 0 and 'the window group' or ('in the window, ' .. depth .. ' below')) end
        p = p:GetParent()
        depth = depth + 1
        if depth > 40 then break end
    end
    return 'outside the window (depth ' .. tostring(c.Depth and c.Depth()) .. ')'
end
local function Click(c, button)
    local x, y = Center(c)
    moho64ui_MouseMove(x, y)
    moho64ui_MouseButton(button or 'Left', true, x, y)
    moho64ui_MouseButton(button or 'Left', false, x, y)
    WaitSeconds(0.2)
end
local function Hit(what, c, d)
    local x, y = Center(c)
    local at = moho64ui_ControlAt(x, y)
    if at == c then
        LOG("TEST ok   under the cursor at " .. what .. ": the control itself")
        return true
    end
    -- a label inside the control (hit test off) does not count; a child of it would be fine too
    local p = at
    while p do
        if p == c then
            LOG("TEST ok   under the cursor at " .. what .. ": a part of it")
            return true
        end
        p = p:GetParent()
    end
    failed = failed + 1
    LOG("TEST FAIL under the cursor at " .. what .. ": " .. Describe(at, d) .. " at " .. math.floor(x) .. "," .. math.floor(y))
    return false
end

local screen = import('/moho64ui/reforged/notifyscreen.lua')

-- every control of the open window: under the cursor, then pressed; closes it at the end with `closeWith`
local function Drive(d, how, closeWith)
    Picture(how .. '-open')
    local g = d.group
    note(how .. ": window " .. math.floor(g.Left()) .. "," .. math.floor(g.Top()) .. " to " .. math.floor(g.Right()) .. "," .. math.floor(g.Bottom())
         .. ", root " .. math.floor(GetFrame(0).Width()) .. "x" .. math.floor(GetFrame(0).Height()))
    -- the layout: no switch overlaps a tab, every tab and switch inside the window
    local overlaps, outside = 0, 0
    local function Inside(c)
        return c.Left() >= g.Left() - 0.5 and c.Right() <= g.Right() + 0.5 and c.Top() >= g.Top() - 0.5 and c.Bottom() <= g.Bottom() + 0.5
    end
    local function Over(a, b)
        return a.Left() < b.Right() and b.Left() < a.Right() and a.Top() < b.Bottom() and b.Top() < a.Bottom()
    end
    for _, s in d.switchBoxes do
        if not Inside(s.box) then outside = outside + 1 end
        for _, t in d.tabBoxes do if Over(s.box, t) then overlaps = overlaps + 1 end end
    end
    for _, t in d.tabBoxes do if not Inside(t) then outside = outside + 1 end end
    for _, r in d.rows do
        if r.label.Right() > r.edit.Left() + 0.5 then overlaps = overlaps + 1 end
    end
    check(how .. ": switches, tabs and row labels overlap nothing", overlaps, 0)
    check(how .. ": every switch and tab inside the window", outside, 0)
    local all = 0
    for _, s in d.switchBoxes do if Hit(how .. " switch " .. s.key, s.box, d) then all = all + 1 end end
    for i, t in d.tabBoxes do if Hit(how .. " tab " .. i, t, d) then all = all + 1 end end
    Hit(how .. " Previous", d.prevb, d)
    Hit(how .. " Next", d.nextb, d)
    Hit(how .. " Default Preset", d.default, d)
    Hit(how .. " Cancel", d.cancel, d)
    Hit(how .. " OK", d.ok, d)
    if d.rows[1] then
        Hit(how .. " the first row's Reset", d.rows[1].reset, d)
        Hit(how .. " the first row's text box", d.rows[1].edit, d)
    end
    -- presses
    local sw = d.switchBoxes[3]
    local before = d.pending.switches[sw.key]
    Click(sw.box)
    check(how .. ": a click turns a switch over", d.pending.switches[sw.key], not before)
    Click(sw.box)
    if d.tabBoxes[5] then
        Click(d.tabBoxes[5])
        check(how .. ": a click on the fifth tab shows its list", d.tab, 5)
        Picture(how .. '-tab5')
        Click(d.tabBoxes[1])
    end
    Click(d.nextb)
    check(how .. ": Next turns the page", d.page, 1)
    Click(d.prevb)
    check(how .. ": Previous turns it back", d.page, 0)
    if closeWith == 'Escape' then
        moho64ui_Key(27)
        WaitSeconds(0.3)
        check(how .. ": Escape closes the window", screen.IsOpen(), false)
    elseif closeWith == 'OK' then
        Click(d.ok)
        check(how .. ": OK closes the window", screen.IsOpen(), false)
    else
        Click(d.cancel)
        check(how .. ": Cancel closes the window", screen.IsOpen(), false)
    end
    Picture(how .. '-closed')
    -- never left open for the next path
    if screen.IsOpen() then
        pcall(function() screen.dialog.group:Destroy() end)
        screen.dialog = false
        note(how .. ": the window was taken down by the test")
    end
end

ForkThread(function()
    WaitSeconds(4)
    if not moho64ui_ControlAt then
        check("the program has moho64ui_ControlAt", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return ExitApplication()
    end
    note("language " .. tostring(__language) .. ", scale " .. tostring(rawget(_G, "GetPixelScaleFactor") and GetPixelScaleFactor()) .. ", root "
         .. math.floor(GetFrame(0).Width()) .. "x" .. math.floor(GetFrame(0).Height()))
    -- 1. the game menu, as a player opens it: the menu tab, then the row
    local tabs = import('/lua/ui/game/tabs.lua')
    local menuTab = tabs.controls and tabs.controls.tabs and tabs.controls.tabs[1]
    check("the game menu's tab is there", menuTab ~= nil, true)
    if menuTab then
        Click(menuTab)
        WaitSeconds(1.0)
        Picture('menu')
        local row
        local cg = tabs.controls.contentGroup
        for _, b in (cg and cg.Buttons or {}) do
            if b.label and b.label:GetText() == 'Notify Management' then row = b end
        end
        check("the menu has the Notify Management row", row ~= nil, true)
        if row then
            Click(row)
            WaitSeconds(1.5)
            check("the menu's row opens the window", screen.IsOpen(), true)
            if screen.IsOpen() then Drive(screen.dialog, 'menu', 'Cancel') end
        end
    end
    -- 2. the key action
    screen.Run('reforged_notify_settings')
    WaitSeconds(0.3)
    check("the key action opens the window", screen.IsOpen(), true)
    if screen.IsOpen() then Drive(screen.dialog, 'key', 'Escape') end
    -- 3. the chat's /notify screen, typed in the chat
    local chat = import('/moho64ui/reforged/chat.lua')
    if chat.Typed then
        local ok, why = pcall(chat.Typed, '/notify screen')
        if not ok then note("chat: " .. tostring(why)) end
    end
    WaitSeconds(0.3)
    check("/notify screen opens the window", screen.IsOpen(), true)
    if screen.IsOpen() then Drive(screen.dialog, 'chat', 'OK') end
    -- 4. after all that, the game's own interface still takes clicks (nothing left over capturing them)
    if menuTab then
        Hit("the game menu's tab after the window", menuTab, nil)
    end
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
