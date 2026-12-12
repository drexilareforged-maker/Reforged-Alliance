-- [wireup] (ours, 2026-12-12; F-ui-085 water depth under the cursor) Run by work/wireup/tools/wire_ui.sh (three armies, cheats on,
-- hidden window): the marks of /moho64ui/reforged/waterdepth.lua. The mouse is put over a spot of the map found to be
-- deep water, shallow water and land; the module's own State tells what it drew. Vanilla: the option is not offered and
-- nothing is drawn.
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'

ForkThread(function()
    WaitSeconds(6)
    local depth = import('/moho64ui/reforged/waterdepth.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local size = SessionGetScenarioInfo().size or { 512, 512 }
    -- the map is scanned on a grid for the deepest and the shallowest water and a bit of land
    local deep, shallow, land = nil, nil, nil
    for x = 8, size[1] - 8, 16 do
        for z = 8, size[2] - 8, 16 do
            local g, s = moho64ui_TerrainHeightAt(x, z)
            if g and s then
                local d = s - g
                if d < 0.05 then
                    land = land or { x, z }
                elseif d >= 1.5 and (not deep or d > deep.d) then
                    deep = { x, z, d = d }
                elseif d < 1.5 and (not shallow or d > shallow.d) then
                    shallow = { x, z, d = d }
                end
            end
        end
    end
    LOG("TEST note: deep " .. tostring(deep and deep.d) .. ", shallow " .. tostring(shallow and shallow.d) .. ", land " .. tostring(land ~= nil))
    local function Look(at)
        local y = moho64ui_TerrainHeightAt(at[1], at[2])
        GetCamera('WorldCamera'):SnapTo({ at[1], y, at[2] }, nil, 60)
        WaitSeconds(1.5)
        local p = view:Project({ at[1], y, at[2] })
        moho64ui_MouseMove(view.Left() + p.x - 20, view.Top() + p.y - 20)
        WaitSeconds(0.2)
        moho64ui_MouseMove(view.Left() + p.x, view.Top() + p.y)
        view.bMouseIn = true    -- (a hidden window's mouse events leave the view's flag false)
        WaitSeconds(0.5)
        view:OnUpdateCursor()   -- (the view's own update, which the game runs as the cursor moves)
        WaitSeconds(0.5)
    end
    check("the map has deep water to test on", deep ~= nil, true)
    if vanilla then
        Prefs.SetOption('reforged_water_depth', 3)
        check("Vanilla: the mode is 0", depth.Mode(), 0)
        if deep then Look(deep) end
        check("Vanilla: nothing is drawn", depth.State.active, false)
    else
        check("off at first: the mode is 0", depth.Mode(), 0)
        if deep then
            Look(deep)
            check("off: nothing is drawn", depth.State.active, false)
        end
        Prefs.SetOption('reforged_water_depth', 3)
        check("on: the mode is 3", depth.Mode(), 3)
        if deep then
            Look(deep)
            check("over deep water the marks are drawn", depth.State.active, true)
            check("the depth is about the scanned one", math.abs((depth.State.depth or -99) - deep.d) < 3, true)
            check("deep water: the floor mark is not red", depth.State.shallow, false)
            check("a chain of dots is drawn", (depth.State.dots or 0) > 0, true)
        end
        if shallow then
            Look(shallow)
            check("over shallow water the mark is red", depth.State.shallow, true)
        else
            LOG("TEST note: no shallow water of 1.5 or less found")
        end
        if land then
            Look(land)
            check("over land nothing is drawn", depth.State.active, false)
        end
        Prefs.SetOption('reforged_water_depth', 1)
        if deep then
            Look(deep)
            check("only when building: no command, nothing drawn", depth.State.active, false)
        end
        Prefs.SetOption('reforged_water_depth', 0)
    end
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
