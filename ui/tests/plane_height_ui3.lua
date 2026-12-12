-- [ui3] (ours, 2026-12-12; Q3-ui3, F-ui-086) The bomber height under the cursor (/moho64ui/reforged/planeheight.lua and our hook of
-- /lua/ui/controls/worldview.lua). Run by work/ui3/checks/run_ui3_test.sh (Seton's Clutch, three armies, cheats on, the
-- TestSpawn callback): one UEF bomber selected, the Options' Plane Height Indication on, the mouse on the ground: the marks
-- are there (a ring on the ground at the cursor, a sphere at the bomber's flying height above it, spheres between); with
-- the option off, a tank, two bombers or nothing selected, or the camera far away, none. Vanilla: none whatever the option.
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
local function done()
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end

ForkThread(function()
    WaitSeconds(5)
    local Prefs = import('/lua/user/prefs.lua')
    local ph = import('/moho64ui/reforged/planeheight.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    local cdr = GetArmyAvatars()[1]
    if not cdr or not view then
        check("a commander and a world view", false, true)
        done()
        return
    end
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    local home = cdr:GetPosition()
    local army = GetFocusArmy()
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'uea0103', army = army, x = home[1] + 12, z = home[3], count = 2, dx = 4 } }, false)
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'uel0201', army = army, x = home[1] + 12, z = home[3] + 8, count = 1 } }, false)
    GetCamera('WorldCamera'):SnapTo(home, nil, 70)
    WaitSeconds(4)
    local function MouseTo(dx, dz)
        local pos = { home[1] + dx, home[2], home[3] + dz }
        local p = view:Project(pos)
        moho64ui_MouseMove(view.Left() + p.x - 30, view.Top() + p.y - 30)
        WaitSeconds(0.2)
        moho64ui_MouseMove(view.Left() + p.x, view.Top() + p.y)
        view.bMouseIn = true    -- (a hidden window's mouse events leave the view's flag false; the rings' test sets it too)
        WaitSeconds(0.5)
        view:OnUpdateCursor()   -- (the view's own update, which the game runs as the cursor moves)
        WaitSeconds(0.5)
    end
    -- the bombers and the tank, by their place
    local function UnitAt(dx, dz)
        MouseTo(dx, dz)
        local info = import('/lua/ui/game/unitview.lua').GetRolloverInfo()
        return info and info.userUnit
    end
    local bomberA = UnitAt(12, 0)
    local bomberB = UnitAt(16, 0)
    local tank = UnitAt(12, 8)
    check("a bomber is under the mouse", bomberA and bomberA:GetBlueprint().BlueprintId, 'uea0103')
    check("a tank is under the mouse", tank and tank:GetBlueprint().BlueprintId, 'uel0201')
    if vanilla then
        Prefs.SetOption('reforged_plane_height', 1)
        SelectUnits({ bomberA })
        WaitSeconds(0.5)
        MouseTo(30, 30)
        check("Vanilla: no marks", ph.State.active, false)
        done()
        return
    end
    view.bMouseIn = true    -- (a hidden window gets no mouse-enter event; the view's own flag, as the rings' test sets it)
    local height = bomberA:GetBlueprint().Physics.Elevation
    LOG("TEST note: the bomber's flying height " .. tostring(height))
    -- option off (the default)
    SelectUnits({ bomberA })
    WaitSeconds(0.5)
    MouseTo(30, 30)
    check("the option's default is off: no marks", ph.State.active, false)
    Prefs.SetOption('reforged_plane_height', 1)
    MouseTo(32, 30)
    do
        local h, s = ph.Selected()
        LOG("TEST note: enabled " .. tostring(ph.Enabled()) .. " selected " .. tostring(h) .. "," .. tostring(s) .. " mouseIn " .. tostring(view.bMouseIn) .. " zoom " .. tostring(GetCamera('WorldCamera'):GetZoom()) .. " ground " .. tostring(GetMouseWorldPos()[2]) .. " calls " .. tostring(ph.Calls) .. " why " .. tostring(ph.Why))
    end
    check("option on, one bomber selected: the marks are there", ph.State.active, true)
    check("  the sphere is at the bomber's flying height above the ground point", ph.State.top ~= nil and math.abs(ph.State.top - ph.State.ground[2] - height) < 0.01, true)
    check("  spheres between", ph.State.dots >= 1, true)
    if ph.State.ground then LOG("TEST note: ground " .. ph.State.ground[1] .. "," .. ph.State.ground[2] .. "," .. ph.State.ground[3] .. " top " .. ph.State.top .. " dots " .. ph.State.dots .. " size " .. tostring(ph.State.size)) end
    check("  the ground point is under the cursor", ph.State.ground ~= nil and math.abs(ph.State.ground[1] - (home[1] + 32)) < 6 and math.abs(ph.State.ground[3] - (home[3] + 30)) < 6, true)
    -- not one bomber
    SelectUnits({ bomberA, bomberB })
    WaitSeconds(0.5)
    MouseTo(30, 30)
    check("two bombers: no marks", ph.State.active, false)
    SelectUnits({ tank })
    WaitSeconds(0.5)
    MouseTo(32, 30)
    check("a tank: no marks", ph.State.active, false)
    SelectUnits({})
    WaitSeconds(0.5)
    MouseTo(30, 30)
    check("nothing selected: no marks", ph.State.active, false)
    SelectUnits({ bomberA })
    WaitSeconds(0.5)
    MouseTo(32, 30)
    check("one bomber again: marks", ph.State.active, true)
    -- the camera far away
    GetCamera('WorldCamera'):SnapTo(home, nil, 600)
    WaitSeconds(2)
    MouseTo(0, 0)
    check("the camera far away: no marks", ph.State.active, false)
    GetCamera('WorldCamera'):SnapTo(home, nil, 70)
    WaitSeconds(2)
    -- the option off again
    Prefs.SetOption('reforged_plane_height', 0)
    MouseTo(32, 30)
    check("option off: no marks", ph.State.active, false)
    done()
end)
