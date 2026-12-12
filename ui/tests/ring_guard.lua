-- No range ring for an enemy radar blip that is not identified (players' report PR-05; /moho64ui/reforged/ringguard.lua,
-- our hook of /lua/ui/game/unitview.lua). Run with TestSpawn (-ThreeArmies -Callbacks): army 1 the player, army 3 the enemy.
-- An enemy radar stands outside every vision, inside the range of the player's radar (a blip never seen), another enemy
-- one stands at the edge of the player's commander's sight (seen; no weapon, so nothing shoots it). The mouse is put over each in turn and the rings the program would draw
-- for the unit under the mouse are read (moho64ui_RangeRings; the pass "highlighted"):
--   - over the blip (GetRolloverInfo says "unknown"): no ring of the highlighted pass, and ringguard.Held() is true;
--   - over the seen enemy radar: its rings (the option "Range Rings Under the Mouse" on), Held() false again;
--   - over the player's own commander: its rings;
--   - the option off (the console switch range_RenderHighlightedAll off): none over the seen enemy.
-- Both game modes alike (Vanilla: -Options ReforgedMode=vanilla). Every check logs "TEST ok ..." or "TEST FAIL ...".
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
    local okRG, RG = pcall(import, '/moho64ui/reforged/ringguard.lua')
    if not okRG then RG = { Held = function() return false end } end   -- (the tree without the guard: the leak shows)
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cdr = GetArmyAvatars()[1]
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    if not cdr or not view then
        check("a commander and a world view", false, true)
        done()
        return
    end
    local home = cdr:GetPosition()
    local function spawn(bp, army, dx, dz)
        SimCallback({ Func = 'TestSpawn', Args = { bp = bp, army = army, x = home[1] + dx, z = home[3] + dz, count = 1 } }, false)
    end
    -- the radar of the player's, the blip's tank well outside every sight, and a seen radar at the edge of the commander's sight
    spawn('ueb3101', 1, -10, -10)
    spawn('ueb3101', 3, 0, 70)
    spawn('ueb3101', 3, 25, 0)
    GetCamera('WorldCamera'):SnapTo(home, nil, 150)
    WaitSeconds(6)

    local unitview = import('/lua/ui/game/unitview.lua')
    -- (the camera looks at the place, the mouse goes to the middle of the view, as factory_queue_ui3 does)
    local function hover(dx, dz)
        local pos = { home[1] + dx, home[2], home[3] + dz }
        GetCamera('WorldCamera'):SnapTo(pos, nil, 70)
        WaitSeconds(1)
        local p = view:Project(pos)
        moho64ui_MouseMove(view.Left() + p.x - 30, view.Top() + p.y - 30)
        WaitSeconds(0.2)
        moho64ui_MouseMove(view.Left() + p.x, view.Top() + p.y)
        WaitSeconds(1.5)
    end
    local function highlighted()
        local rings = moho64ui_RangeRings()
        local n = 0
        for _, r in rings or {} do
            if r.pass == 'highlighted' then n = n + 1 end
        end
        return n
    end
    local function away()
        moho64ui_MouseMove(view.Left() + 5, view.Top() + 5)
        WaitSeconds(0.6)
    end

    -- (what the panel asked of the guard by itself comes first, then the rollover read here)
    local function info() return unitview.GetRolloverInfo() end

    -- the seen enemy radar
    hover(25, 0)
    check("by the commander: a seen enemy radar under the mouse", info() and info().blueprintId, 'ueb3101')
    check("the seen enemy radar: its rings are drawn", highlighted() > 0, true)
    check("the guard holds nothing", RG.Held(), false)

    -- the blip
    hover(0, 70)
    local heldByPanel = RG.Held()
    check("far off: a blip never seen under the mouse", info() and info().blueprintId, 'unknown')
    check("the panel's own asking made the guard hold the rings back", heldByPanel, true)
    check("the blip: no ring of the highlighted pass", highlighted(), 0)

    -- the mouse leaves the blip: the rings are as the option has them again
    away()
    check("off the blip: the guard lets go (the panel's asking)", RG.Held(), false)
    hover(25, 0)
    check("the seen enemy radar again: its rings", highlighted() > 0, true)

    -- the player's own commander
    hover(0, 0)
    local cinfo = info()
    check("the player's own commander under the mouse", cinfo and cinfo.armyIndex, 0)
    check("its own rings are drawn", highlighted() > 0, true)

    -- the option off: nothing for the seen enemy
    ConExecute("range_RenderHighlightedAll false")
    hover(25, 0)
    check("the option off: no ring for the seen enemy", highlighted(), 0)
    ConExecute("range_RenderHighlightedAll true")
    away()
    done()
end)
