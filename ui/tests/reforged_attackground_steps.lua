-- The open question of the area attack (ours, 2026-12-11; clean room, sim-p1.md F-sim-018): on our engine, does a unit
-- go on from one queued attack-ground order to the next after firing, or stay on the first? Each kind below is given
-- three attack-ground orders on open ground in its range (or ahead, for aircraft); the place of its first order is
-- logged every two seconds for 60 seconds (and the simulation's own view by the test callback TestAttackWatch: queue,
-- target, shots). Found 2026-12-11: they go on, each after its weapon's AttackGroundTries shots (3 unless the blueprint
-- says otherwise), and the finished order goes to the end of the queue, so the unit goes round its points until it is
-- given other orders; the queue keeps its length. Run by the test runner (work/tgt/tools/run_test_tgt.ps1 -Callbacks
-- -TestCallbacks -ThreeArmies); the test callbacks TestSpawn, TestQueueGround and TestAttackWatch in a scratch copy of
-- the fixes. Game options: ASKinds, the kinds ("uea0103,uel0103,uel0304,uel0201,uea0203,uel0111" unless given);
-- ASStep, the kinds checked to go on within the 60 s ("uel0201,uea0203,uel0103,uel0304" unless given; a tech 1
-- bomber needs about three runs at a point; the mobile missile launcher fired no missile here).
-- The last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function ours(category)
    UISelectionByCategory(category, false, false, false, false)
    local list = GetSelectedUnits() or {}
    SelectUnits(nil)
    return list
end

ForkThread(function()
    WaitSeconds(5)
    local info = SessionGetScenarioInfo and SessionGetScenarioInfo()
    local o = (info and info.Options) or {}
    local kinds = {}
    for k in string.gfind(o.ASKinds or "uea0103,uel0103,uel0304,uel0201,uea0203,uel0111", "[^,]+") do table.insert(kinds, k) end
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    local d = { -0.694, 0.720 }
    local p = { 0.720, 0.694 }
    local function at(along, across) return home[1] + along * d[1] + across * p[1], home[3] + along * d[2] + across * p[2] end
    -- each kind in its own lane, 25 apart across; its three points ahead of it, 8 apart across
    local lanes = {}
    for i, bp in kinds do
        local across = (i - (table.getn(kinds) + 1) / 2) * 25
        local x, z = at(-10, across)
        SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = bp, x = x, z = z, count = 1 } })
        lanes[bp] = { across = across, x = x, z = z }
    end
    WaitSeconds(2)
    local units = {}
    for _, u in ours('ALLUNITS') do
        local id = u:GetBlueprint().BlueprintId
        if lanes[id] and not units[id] then units[id] = u end
    end
    for _, bp in kinds do
        local u = units[bp]
        if not u then
            check("a unit of " .. bp, false, true)
        else
            -- the points: 18 ahead for direct fire, 40 for artillery and aircraft
            local ahead = 18
            if EntityCategoryContains(categories.INDIRECTFIRE + categories.AIR, u) then ahead = 40 end
            if EntityCategoryContains(categories.TECH3 * categories.ARTILLERY, u) then ahead = 70 end
            local pts = {}
            for j = 1, 3 do
                local x, z = at(-10 + ahead, lanes[bp].across + (j - 2) * 8)
                table.insert(pts, { x, z })
            end
            SelectUnits({ u })
            SimCallback({ Func = 'TestQueueGround', Args = { points = pts, clear = true } }, true)
            WaitSeconds(0.3)
        end
    end
    -- the simulation's own view of the same, logged by the test callback TestAttackWatch
    local all = {}
    for _, bp in kinds do if units[bp] then table.insert(all, units[bp]) end end
    SelectUnits(all)
    WaitSeconds(0.2)
    SimCallback({ Func = 'TestAttackWatch', Args = { seconds = 60 } }, true)
    WaitSeconds(0.2)
    SelectUnits(nil)
    -- each kind's first order's place, every 2 s: a kind goes on when that place changes (the queue keeps its length:
    -- a finished attack on the ground goes to the queue's end, so the unit goes round its points again and again)
    local seen, places = {}, {}
    for t = 0, 60, 2 do
        local line = {}
        for _, bp in kinds do
            local u = units[bp]
            local q = (u and not u:IsDead()) and u:GetCommandQueue() or {}
            local c = q[1]
            local key = c and c.position and (math.floor(c.position[1]) .. "," .. math.floor(c.position[3])) or "none"
            seen[bp] = seen[bp] or {}
            if not seen[bp][key] then
                seen[bp][key] = true
                places[bp] = (places[bp] or 0) + 1
            end
            table.insert(line, bp .. "=" .. table.getn(q) .. "@" .. key)
        end
        LOG("TEST note: t=" .. t .. " s: " .. table.concat(line, ' '))
        WaitSeconds(2)
    end
    local must = {}
    for k in string.gfind(o.ASStep or "uel0201,uea0203,uel0103,uel0304", "[^,]+") do must[k] = true end
    for _, bp in kinds do
        LOG("TEST note: " .. bp .. ": " .. tostring(places[bp]) .. " places first in 60 s" .. ((places[bp] or 0) > 1 and " (goes on)" or " (stays on its first)"))
        if must[bp] then check(bp .. " goes on from its first attack on the ground", (places[bp] or 0) > 1, true) end
    end
    LOG("TEST done: " .. failed .. " failed")
end)
