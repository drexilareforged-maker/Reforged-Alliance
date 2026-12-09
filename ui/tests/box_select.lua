-- The selection box (render/world.cpp World::UnitsIn, [boxsel]; a player's report of 2026-12-08: "in this position
-- the commander won't get selected - you have to expand the box even further, and this applies to any unit"). With
-- the camera low and close on the player's commander, a box over his lower part only (his feet, his icon and his
-- bar; not the middle of his model) selects him; so does a box over his middle only (as before); a box beside him
-- selects nothing. Run by tools/reforged_tests.ps1 -Test box_select.lua with a window (the camera moves only in
-- one): -More '--window,--size,1600x900'.
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function selected()
    local sel = GetSelectedUnits() or {}
    if table.getn(sel) == 0 then return "none" end
    if table.getn(sel) > 1 then return table.getn(sel) .. " units" end
    return sel[1]:GetBlueprint().BlueprintId
end
-- a box dragged by the mouse from (x0, y0) to (x1, y1), as a player drags it
local function drag(x0, y0, x1, y1)
    SelectUnits(nil)
    WaitSeconds(0.2)
    moho64ui_MouseMove(x0, y0)
    WaitSeconds(0.1)
    moho64ui_MouseButton("Left", true, x0, y0)
    for k = 1, 6 do
        moho64ui_MouseMove(x0 + (x1 - x0) * k / 6, y0 + (y1 - y0) * k / 6)
        WaitSeconds(0.05)
    end
    moho64ui_MouseButton("Left", false, x1, y1)
    WaitSeconds(0.4)
    return selected()
end

ForkThread(function()
    WaitSeconds(4)
    UISelectionByCategory("COMMAND", false, false, false, false)
    local cdr = (GetSelectedUnits() or {})[1]
    SelectUnits(nil)
    check("the player's commander is there", cdr ~= nil, true)
    if not cdr then
        LOG("TEST done: " .. failed .. " failed")
        return ExitApplication()
    end
    local id = cdr:GetBlueprint().BlueprintId
    local view = import("/lua/ui/game/worldview.lua").viewLeft
    local p = cdr:GetPosition()
    -- low and close: the commander stands tall on the screen
    GetCamera('WorldCamera'):SnapTo(p, { 0, 0.55, 0 }, 28)
    WaitSeconds(1.5)
    local height = cdr:GetBlueprint().SizeY or 3
    local base = view:Project(p)
    local head = view:Project({ p[1], p[2] + height, p[3] })
    local tall = base.y - head.y
    LOG(string.format("TEST note: the commander's feet at %.0f, %.0f on the screen, %.0f pixels tall", base.x, base.y, tall))
    check("the commander shows tall enough to box a part of him (over 60 pixels)", tall > 60, true)
    -- his lower part: from below his feet up to a fifth of his height (his middle stays out)
    check("a box over his lower part only selects him",
        drag(base.x - 40, base.y + 25, base.x + 40, base.y - tall * 0.2), id)
    -- his middle only (his feet stay out): as before
    check("a box over his middle only selects him",
        drag(base.x - 40, base.y - tall * 0.35, base.x + 40, base.y - tall * 0.65), id)
    -- beside him, as tall as he is
    check("a box beside him selects nothing",
        drag(base.x + tall * 1.5, base.y + 25, base.x + tall * 2.5, head.y), "none")
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
