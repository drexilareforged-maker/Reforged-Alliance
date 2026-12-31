-- (TEST ONLY, TODO 305) Run by drag305.lua and, in a network game, by an ONLINE_EXTRA: a planned building dragged with Shift held stands
-- at its new place from the release on. Counts, frame by frame after the release, the ghosts handed to the picture at the old and
-- the new place. DRAG305_OLD = true: only notes the numbers (the program before the change).
function DRAG305(check, note)
    local view = import("/lua/ui/game/worldview.lua").viewLeft
    local CM = import("/lua/ui/game/commandmode.lua")
    local cdr = GetArmyAvatars()[1]
    local c = cdr:GetPosition()
    local function onScreen(at)
        local p = { at[1], at[2], at[3] }
        for i = 1, 4 do
            local g = UnProject(view, view:Project(p))
            if g and g[2] then p[2] = g[2] end
        end
        return view:Project(p)
    end
    GetCamera('WorldCamera'):SnapTo({ c[1], c[2], c[3] }, { 0, 1.2, 0 }, 90)
    WaitSeconds(1)
    local function place(bp, x, z)
        SelectUnits({ cdr })
        WaitSeconds(0.3)
        local s = onScreen({ x, c[2], z })
        moho64ui_MouseMove(s.x, s.y) WaitFrames(2)
        CM.StartCommandMode("build", { name = bp }) WaitFrames(2)
        moho64ui_MouseButton("Left", true, s.x, s.y, "Shift")
        moho64ui_MouseButton("Left", false, s.x, s.y, "Shift")
        WaitFrames(3)
    end
    local function ghostsAt(at)
        local n = 0
        local handed = moho64ui_HandedGhosts()  -- (its second answer would go to the loop)
        for _, g in handed do
            if math.abs(g.x - at[1]) < 1 and math.abs(g.z - at[3]) < 1 then n = n + 1 end
        end
        return n
    end
    local function sited()
        local all = {}
        for _, o in cdr:GetCommandQueue() or {} do if o.type == 'BuildMobile' then table.insert(all, o) end end
        return all
    end
    moho64ui_Key(306, "Shift", "down") WaitSeconds(0.3)
    local dir = c[1] > 100 and -1 or 1
    local X, Z = math.floor(c[1]) + 0.5, math.floor(c[3]) + 0.5
    place('ueb1101', X + dir * 14, Z - 8)
    place('ueb1101', X + dir * 14, Z)
    place('ueb1101', X + dir * 14, Z + 8)
    CM.EndCommandMode(true)
    WaitSeconds(2.5)
    local q = sited()
    check("three buildings planned", table.getn(q), 3)
    if table.getn(q) ~= 3 then moho64ui_Key(306, "", "up") return end
    local last = q[3]
    -- (a game whose window makes no picture, as the network test's, hands no ghosts: there the queue alone is looked at)
    local handed = moho64ui_HandedGhosts()
    local pictured = table.getn(handed) > 0
    note('ghosts handed to the picture: ' .. table.getn(handed))
    local id = tonumber(last.ID)
    -- one drag: from the order's place now to (x, z); then the frames after the release
    local function drag(x, z, frames)
        local from
        for _, o in sited() do if tonumber(o.ID) == id then from = { o.position[1], o.position[2], o.position[3] } end end
        local a, b = onScreen(from), onScreen({ x, c[2], z })
        moho64ui_MouseMove(a.x, a.y) WaitFrames(3)
        moho64ui_MouseButton("Left", true, a.x, a.y, "Shift") WaitFrames(2)
        moho64ui_MouseMove((a.x + b.x) / 2, (a.y + b.y) / 2) WaitFrames(2)
        moho64ui_MouseMove(b.x, b.y) WaitFrames(3)
        local dragged = moho64ui_OrderGraph().dragged
        moho64ui_MouseButton("Left", false, b.x, b.y, "Shift")
        local to = { x, 0, z }
        local old, new, firstNew, lastOld, queueLate, t0 = 0, 0, nil, nil, 0, GetSystemTimeSeconds()
        for f = 1, frames do
            WaitFrames(1)
            local t = GetSystemTimeSeconds() - t0
            if ghostsAt(from) > 0 then old = old + 1 lastOld = t end
            if ghostsAt(to) > 0 then new = new + 1 firstNew = firstNew or t end
            for _, o in sited() do
                if tonumber(o.ID) == id and (math.abs(o.position[1] - x) > 1 or math.abs(o.position[3] - z) > 1) then queueLate = queueLate + 1 end
            end
        end
        return dragged, old, new, firstNew, lastOld, queueLate
    end
    local function say(what, frames, dragged, old, new, firstNew, lastOld, late)
        note(string.format("%s: of %d frames after the release the ghost stood at the old place in %d (last after %.2f s), at the new one in %d (first after %.2f s); the queue read the old place in %d",
            what, frames, old, lastOld or 0, new, firstNew or -1, late))
        check(what .. ": the order was dragged", dragged ~= nil, true)
        if rawget(_G, 'DRAG305_OLD') then return end
        -- (the scene of the first frame after the release may still be the one made before it)
        if pictured then
        check(what .. ": not at the old place any more", old <= 1, true)
        check(what .. ": at the new place at once and for good", new >= frames - 1, true)
        end
        check(what .. ": the queue the scripts read has the new place", late, 0)
    end
    say("a drag", 120, drag(X + dir * 24, Z + 8, 120))
    say("a second drag", 120, drag(X + dir * 24, Z - 2, 120))
    -- dragged on and back again before the simulation's queues can show the first one
    drag(X + dir * 24, Z + 10, 1)
    say("dragged on and back at once", 120, drag(X + dir * 24, Z - 2, 120))
    -- onto another planned building: refused, stays where it was
    local keep = { X + dir * 24, 0, Z - 2 }
    drag(X + dir * 14, Z, 30)
    local stays = false
    for _, o in sited() do if tonumber(o.ID) == id then stays = math.abs(o.position[1] - keep[1]) < 1 and math.abs(o.position[3] - keep[3]) < 1 end end
    check("dragged onto another planned building: it stays where it was", stays and (not pictured or ghostsAt(keep) > 0), true)
    -- the freed place takes a new building
    place('ueb1101', X + dir * 14, Z + 8)
    CM.EndCommandMode(true)
    WaitSeconds(2)
    check("the freed place takes a new building", table.getn(sited()), 4)
    moho64ui_Key(306, "", "up")
    WaitSeconds(0.3)
end
