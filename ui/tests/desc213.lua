-- (TODO 213) the unit panel's ability list: over the commander, over a unit without abilities (a scout plane, a tank), over the commander again
ForkThread(function()
    local TAG213 = 'after'
    local failed = 0
    local function check(what, got, want) if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end end
    WaitSeconds(3)
    SimCallback({ Func = "Desc213", Args = {} }) WaitSeconds(3)
    local V, view = import('/lua/ui/game/unitview.lua'), import('/lua/ui/game/worldview.lua').viewLeft
    LOG("TEST note: panel format " .. tostring(import('/lua/user/prefs.lua').GetOption('uvd_format')))
    local empty = {}
    for id, bp in __blueprints do if type(bp) == 'table' and bp.Display and type(bp.Display.Abilities) == 'table' and table.getn(bp.Display.Abilities) == 0 and type(id) == 'string' then table.insert(empty, id) end end
    table.sort(empty) LOG("TEST note: units with an empty list: " .. table.getn(empty) .. " " .. string.sub(table.concat(empty, ' '), 1, 260))
    check("units with an empty list", table.getn(empty), 0)
    UISelectionByCategory("ALLUNITS", false, false, false, false) WaitSeconds(0.5)
    local at = {}
    for _, u in GetSelectedUnits() or {} do at[u:GetBlueprint().BlueprintId] = u end
    SelectUnits(nil) WaitSeconds(0.5)
    local function Hover(what, n)
        local u = at[n]
        if not u then check(what .. ": the unit is there", nil, n) return end
        local w = u:GetPosition()
        GetCamera('WorldCamera'):SnapTo(w, { 3.1415927, 1.2, 0 }, 60) WaitSeconds(1)
        w = u:GetPosition() local p = view:Project({ w[1], w[2] + 0.3, w[3] })
        moho64ui_MouseMove(view.Left() + p.x - 30, view.Top() + p.y - 30) WaitSeconds(0.2)
        moho64ui_MouseMove(view.Left() + p.x, view.Top() + p.y) WaitSeconds(1.5)
        local i, c = V.GetRolloverInfo() or {}, V.controls
        local ok, h = pcall(function() return c.abilities.Height() end)
        local ok2, w = pcall(function() return c.abilities.Width() end)
        local a = i.blueprintId and __blueprints[i.blueprintId].Display.Abilities
        local lines = a and table.getn(a) or 0
        LOG(string.format("TEST info %s: %s, lines %d, list hidden %s, height %s, width %s", what, tostring(i.blueprintId), lines, tostring(c.abilities:IsHidden()), tostring(h), tostring(w)))
        check(what .. ": the mouse is on it", i.blueprintId, n)
        check(what .. ": the list shows only when there are lines", not c.abilities:IsHidden(), lines > 0)
        if lines > 0 then check(what .. ": its height fits its lines", ok and h > 10 * lines and h < 22 * lines, true) end
        moho64ui_CaptureForTests("D:/sc64-build/round105/out/" .. TAG213 .. "-" .. what .. ".bmp") WaitSeconds(0.5)
    end
    Hover('commander', 'uel0001') Hover('scout', 'uel0101') Hover('tank', 'uel0201') Hover('scout plane', 'uea0101') Hover('commander again', 'uel0001')
    LOG("TEST done: " .. failed .. " failed")
end)
