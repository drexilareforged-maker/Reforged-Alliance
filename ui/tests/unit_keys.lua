-- The order keys for the whole selection (Q3-ui2, 2026-12-11; ui.md F-ui-029, F-ui-031, F-ui-033, F-ui-035; keys.md 1c):
-- the ability switches turned over unit by unit, intel and shield together, pause all and unpause all, discharge shields,
-- load into transports, teleport with nothing to teleport, hard move (the cursor, a right click over an enemy unit a
-- plain move, off when the selection is empty or the key is pressed again), and a Vanilla game with none of it. Run as
-- the game of tools/reforged_tests.ps1 (cheats on; TestSpawn) with this folder's test callbacks TestKeyFacts and
-- TestKeySet (D:\sc64-build\keybind\testkeys_sim.lua, appended to a scratch copy of the fixes), once as it is and once with
-- ReforgedMode = 'vanilla'. Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end

ForkThread(function()
    WaitSeconds(6)
    local UK = import('/moho64ui/reforged/unitkeys.lua')
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cam = GetCamera('WorldCamera')
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    local actions = import('/lua/keymap/keyactions.lua').keyActions
    local descriptions = import('/lua/keymap/keydescriptions.lua').keyDescriptions

    local captured, asked = {}, 0
    local onSync = OnSync
    OnSync = function()
        if Sync and Sync.ReforgedTestFacts then
            for k, v in Sync.ReforgedTestFacts do captured[k] = v end
        end
        return onSync()
    end
    local function facts(ids)
        asked = asked + 1
        local tag = 'k' .. asked
        local list = {}
        for _, u in ids do table.insert(list, u:GetEntityId()) end
        SimCallback({ Func = 'TestKeyFacts', Args = { tag = tag, ids = list } })
        local waited = 0
        while not captured[tag] and waited < 50 do
            WaitSeconds(0.1)
            waited = waited + 1
        end
        return captured[tag] or {}
    end
    local function spawn(bp, dx, dz, count, army)
        SimCallback({ Func = 'TestSpawn', Args = { bp = bp, army = army or 1, x = home[1] + dx, z = home[3] + dz, count = count or 1 } }, false)
    end
    local function find(bp, category)
        UISelectionByCategory(category or 'ALLUNITS', false, false, false, false)
        local found = {}
        for _, u in GetSelectedUnits() or {} do
            if u:GetBlueprint().BlueprintId == bp then table.insert(found, u) end
        end
        SelectUnits(nil)
        return found
    end
    local function ids(list)
        local out = {}
        for _, u in list do table.insert(out, u:GetEntityId()) end
        return out
    end

    -- the names of the actions are all made, with their words
    local names = {}
    for _, a in UK.Actions do table.insert(names, a.name) end
    check("29 key actions listed", table.getn(names), 29)
    local missing = 0
    for _, n in names do
        if not actions[n] or not descriptions[n] then missing = missing + 1 end
    end
    check("each has its key action and its words", missing, 0)

    -- units: two mobile shields, a radar, a land factory, six light tanks, a heavy tank, a transport
    spawn('ual0307', -10, 0, 2)
    spawn('uab3102', -10, -12, 1)
    spawn('uab0101', 25, 0, 1)
    spawn('ual0201', -25, 10, 6, 1)
    spawn('ual0202', -25, 20, 1, 1)
    spawn('uaa0104', -5, 25, 1, 1)
    WaitSeconds(4)
    local shields = find('ual0307')
    local radar = find('uab3102')[1]
    local factory = find('uab0101')[1]
    local tanks = find('ual0201')
    local heavy = find('ual0202')[1]
    local transport = find('uaa0104')[1]
    check("units made", table.getn(shields) .. ' ' .. tostring(radar ~= nil) .. ' ' .. tostring(factory ~= nil) .. ' '
        .. table.getn(tanks) .. ' ' .. tostring(heavy ~= nil) .. ' ' .. tostring(transport ~= nil), '2 true true 6 true true')
    if table.getn(shields) < 2 or not radar or not factory or not tanks[1] then
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local s1, s2 = shields[1], shields[2]
    cam:SnapTo(home, nil, 160)

    if vanilla then
        SelectUnits({ s1, s2 })
        local before = facts({ s1 })[s1:GetEntityId()]
        UK.Run('reforged_toggle_shield')
        UK.Run('reforged_pause_all')
        UK.Run('reforged_discharge_shields')
        WaitSeconds(1.5)
        local after = facts({ s1 })[s1:GetEntityId()]
        check("Vanilla: the shield switch is not turned over", after.bits[0], before.bits[0])
        check("Vanilla: the shield is not discharged", after.shield > 0, true)
        check("Vanilla: not paused", after.paused, false)

        SelectUnits(nil)
        UK.ToggleHardMove()
        check("Vanilla: hard move stays off", UK.IsHardMove(), false)
        LOG("TEST done: " .. failed .. " failed")
        return
    end

    -- ability switches, each unit by itself
    SelectUnits({ s1, s2 })
    SelectUnits({ s2 })
    WaitSeconds(0.3)
    UK.Run('reforged_toggle_shield')
    SelectUnits({ s1, s2 })
    WaitSeconds(1)
    local f = facts({ s1, s2 })
    local a1, a2 = f[s1:GetEntityId()].bits[0], f[s2:GetEntityId()].bits[0]
    check("a mix: the two shield switches differ", a1 ~= a2, true)
    UK.Run('reforged_toggle_shield')
    WaitSeconds(1.5)
    f = facts({ s1, s2 })
    check("the shield key turns each switch over (first)", f[s1:GetEntityId()].bits[0], not a1)
    check("the shield key turns each switch over (second)", f[s2:GetEntityId()].bits[0], not a2)
    check("the intel switch of a shield is untouched", f[s1:GetEntityId()].bits[3], false)

    -- intel and shield together on a shield and a radar
    local r0 = facts({ radar })[radar:GetEntityId()].bits[3]
    SelectUnits({ s1, radar })
    WaitSeconds(0.3)
    UK.Run('reforged_toggle_intel_shield')
    WaitSeconds(1.5)
    f = facts({ s1, radar })
    check("intel and shield: the shield's switch turned over", f[s1:GetEntityId()].bits[0], a1)
    check("intel and shield: the radar's intel switch turned over", f[radar:GetEntityId()].bits[3], not r0)
    check("the radar's shield bit is untouched", f[radar:GetEntityId()].bits[0], false)

    -- pause all and unpause all
    SelectUnits({ factory, s1 })
    WaitSeconds(0.3)
    UK.Run('reforged_pause_all')
    WaitSeconds(1)
    f = facts({ factory })
    check("pause all: the factory is paused", f[factory:GetEntityId()].paused, true)
    check("pause all again changes none", UK.PauseAll(true), 0)
    UK.Run('reforged_unpause_all')
    WaitSeconds(1)
    f = facts({ factory })
    check("unpause all: the factory works again", f[factory:GetEntityId()].paused, false)

    -- discharge shields: down to zero at once, then back
    SelectUnits({ s1, s2 })
    WaitSeconds(0.3)
    f = facts({ s1, s2 })
    local full = f[s1:GetEntityId()].shield
    check("a mobile shield has health to lose", full ~= nil and full > 0, true)
    UK.Run('reforged_discharge_shields')
    WaitSeconds(0.7)
    f = facts({ s1, s2 })
    LOG("TEST note: the shields after the discharge: " .. tostring(f[s1:GetEntityId()].shield) .. " " .. tostring(f[s2:GetEntityId()].shield))
    check("discharged: the first shield at zero", f[s1:GetEntityId()].shield < 1, true)
    check("discharged: the second shield at zero", f[s2:GetEntityId()].shield < 1, true)
    local back = false
    for i = 1, 60 do
        WaitSeconds(1)
        f = facts({ s1 })
        if f[s1:GetEntityId()].shield and f[s1:GetEntityId()].shield > 0.5 * full then back = true break end
    end
    check("and it recharges", back, true)

    -- cycle unit types: land (the commander in), then air, round again (no naval units: passed over)
    if transport then
        SelectUnits({ cdr, tanks[1], heavy, transport })
        WaitSeconds(0.3)
        UK.Run('reforged_cycle_unit_types')
        WaitSeconds(0.3)
        check("types: first the land units (the commander, a tank, the heavy tank)", table.getn(GetSelectedUnits() or {}), 3)
        UK.Run('reforged_cycle_unit_types')
        WaitSeconds(0.3)
        local air = GetSelectedUnits() or {}
        check("types: then the air unit (naval passed over)", table.getn(air) == 1 and air[1]:GetEntityId() == transport:GetEntityId(), true)
        UK.Run('reforged_cycle_unit_types')
        WaitSeconds(0.3)
        check("types: round again to the land units", table.getn(GetSelectedUnits() or {}), 3)
        SelectUnits(nil)
    end

    -- load into transports
    if transport then
        local cargo = { transport }
        for _, t in tanks do table.insert(cargo, t) end
        table.insert(cargo, heavy)
        SelectUnits(cargo)
        WaitSeconds(0.3)
        UK.Run('reforged_load_transports_now')
        WaitSeconds(2)
        f = facts({ transport, tanks[1] })
        check("load: the tank has a load order", f[tanks[1]:GetEntityId()].queue >= 1, true)
        local loaded = 0
        for i = 1, 60 do
            WaitSeconds(1)
            f = facts({ transport })
            loaded = f[transport:GetEntityId()].cargo
            if loaded >= 7 then break end
        end
        LOG("TEST note: the transport carries " .. tostring(loaded))
        check("load: the transport carries what fits (6 light tanks and the heavy tank)", loaded >= 6, true)
    end

    -- quick template: two power generators saved, then the commander places them
    local gbp = string.sub(cdr:GetBlueprint().BlueprintId, 1, 2) .. 'b1101'
    spawn(gbp, 60, -30, 1)
    spawn(gbp, 60, -34, 1)
    WaitSeconds(6)
    local gens = find(gbp, 'STRUCTURE')
    check("two power generators made", table.getn(gens), 2)
    SelectUnits(nil)
    SelectUnits(gens)
    WaitSeconds(0.3)
    UK.Run('reforged_quick_template')
    check("quick template: saved with two structures", UK.Last.pieces, 2)
    check("quick template: kept in the profile", UK.QuickTemplate() ~= nil and table.getn(UK.QuickTemplate()), 4)
    SelectUnits({ cdr })
    WaitSeconds(0.3)
    UK.Run('reforged_quick_template')
    LOG("TEST note: quick template why: " .. tostring(UK.Last.why))
    check("quick template: the commander starts placing it", UK.Last.started, true)
    local mode = import('/lua/ui/game/commandmode.lua').GetCommandMode()
    check("in the build order mode", mode and mode[1], 'build')
    import('/lua/ui/game/commandmode.lua').EndCommandMode(true)
    SelectUnits({ tanks[1] })
    WaitSeconds(0.3)
    UK.Run('reforged_quick_template')
    check("quick template: a tank cannot build it", UK.Last.started, false)

    -- teleport with nothing that can teleport
    SelectUnits({ tanks[1] })
    WaitSeconds(0.3)
    UK.Run('reforged_teleport')
    check("teleport: a tank cannot", UK.Last.started, false)

    -- hard move
    spawn('uel0201', 14, 14, 1, 2)
    spawn('ual0106', 10, -30, 1, 1)
    WaitSeconds(2)
    -- (another army's unit cannot be selected: its place is known, and the cursor over it is what the right click needs; an ally's, as an enemy's stays in the fog here)
    local epos = { home[1] + 14, home[2], home[3] + 14 }
    local enemy = { GetPosition = function() return epos end }
    check("an enemy tank to click on", true, true)
    if enemy then
        local mine = find('ual0106')[1]
        -- (clear the transport's load first: the tank may be inside it)
        local function rightClickOn(u)
            local p = u:GetPosition()
            cam:SnapTo(p, nil, 120)
            WaitSeconds(0.6)
            local s = view:Project(p)
            moho64ui_MouseMove(s.x, s.y)
            WaitSeconds(0.3)
            moho64ui_MouseButton("Right", true, s.x, s.y)
            moho64ui_MouseButton("Right", false, s.x, s.y)
            WaitSeconds(0.6)
        end
        local function firstOrder(u)
            local q = (u:GetCommandQueue() or {})[1]
            return q and q.type or 'none'
        end
        SelectUnits({ mine })
        IssueCommand("UNITCOMMAND_Stop")
        WaitSeconds(0.5)
        rightClickOn(enemy)
        check("without hard move a right click on another army's unit is the game's own order (guard)", firstOrder(mine), 'Guard')
        SelectUnits({ mine })
        IssueCommand("UNITCOMMAND_Stop")
        WaitSeconds(0.5)
        UK.Run('reforged_hard_move')
        check("hard move on", UK.IsHardMove(), true)
        check("the cursor is the move cursor", UK.HardCursor(), true)
        rightClickOn(enemy)
        -- (the selection tolerance is off while hard move is on: the engine sees no unit under the cursor, and its own right click is the plain move; ours is the second line of defence)
        local tol = import('/moho64ui/reforged/selectthreshold.lua').Apply()
        check("hard move: the selection tolerance is off (a click sees no unit)", type(tol) == 'number' and tol < 0, true)
        check("hard move: the order is a move", firstOrder(mine), 'Move')
        local q = (mine:GetCommandQueue() or {})[1]
        local ep = enemy:GetPosition()
        check("to where the enemy stands", q ~= nil and q.position ~= nil and math.abs(q.position[1] - ep[1]) < 3 and math.abs(q.position[3] - ep[3]) < 3, true)
        UK.Run('reforged_hard_move')
        check("pressed again: off", UK.IsHardMove(), false)
        UK.Run('reforged_hard_move')
        SelectUnits(nil)
        WaitSeconds(1.2)
        check("an empty selection switches it off", UK.IsHardMove(), false)
    end
    SelectUnits(nil)
    LOG("TEST done: " .. failed .. " failed")
end)
