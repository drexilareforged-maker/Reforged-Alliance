-- [supcom-fork] Area reclaim on the original game's own scripts (SupCom 64 step 7, 2026-12-01): data/fixes/hook's
-- SimCallbacks.lua (ours, written for FAF's scripts) with what the original's lack: their SimCallbacks has no
-- SecureUnits (here: the units the order's sender may command, OkayToMessWithArmy, as FAF's does) and their units no
-- `Army` field (here: GetArmy()). Joined to the end of /lua/SimCallbacks.lua with the engine's script fixes.
local function SC64Secure(units)
    local out = {}
    for _, u in (type(units) == 'table' and units or {}) do
        if type(u) == 'table' and u.BeenDestroyed and not u:BeenDestroyed() and not u.Dead and OkayToMessWithArmy(u:GetArmy()) then
            table.insert(out, u)
        end
    end
    return out
end
local function SC64Army(u)
    return u.Army or u:GetArmy()
end


-- [supcom-fork] Area reclaim, the simulation's half: the hunt (by request). Joined to the end of
-- /lua/SimCallbacks.lua when Sim::fixes is on; never in the playback of the original's replays. The interface's half
-- is ui/data/lua/areareclaim.lua: a box dragged in the reclaim mode sends
--   RemasterReclaimArea { Corners = { {x, z} x 4 }, Clear = bool }   with the selected units, and Stop sends
--   RemasterReclaimAreaStop {}                                         with the units stopped.
--
-- The hunt: each engineer of the area, when it has nothing to do, is given ONE reclaim order: the prop inside the area
-- nearest to where it stands that no other engineer of the area has taken (if every one left is taken, the nearest
-- taken one: it helps). When that prop is gone it takes the next, until the area holds nothing reclaimable. Only
-- props (wrecks, rocks, trees, whatever has mass or energy left): never a unit of anybody's. A prop made there
-- meanwhile (a new wreck) is hunted too. One order at a time, so an area may be as big as the map.
-- The hunt of an engineer ends when it is given any other order (its queue then holds something that is not the
-- hunt's order, or loses that order while the prop still stands and no failure explains it), at Stop, when it dies
-- or changes army, and when the area is empty. An order that cannot be carried out (the prop out of reach) is dropped
-- by the engine: that prop is passed over, and after MaxFailures such in a row the engineer stops hunting.
--
-- SimCallbacks' callback table is a local of that file; the two names are taken in front of DoCallback, which the
-- engine looks up in this module for every callback (sim/command_stream.cpp). Every other name goes to FAF's
-- DoCallback unchanged. Everything here depends only on the simulation's state, so every player's simulation and
-- every replay of our build does the same.
do
    local CheckTicks = 5     -- how often an engineer's hunt looks at its queue (half a second)
    local MaxFailures = 8
    local DebugOn = false    -- (true: each step to the log, with what each search looked at; for working on the hunt)
    local function Debug(text)
        if DebugOn then LOG("area reclaim: " .. text) end
    end

    local function Remaining(prop, field)
        local max = prop[field]
        if type(max) ~= 'number' then return 0 end
        local left = prop.ReclaimLeft
        if type(left) ~= 'number' then left = 1 end
        return max * left
    end
    local function Worth(prop)
        return Remaining(prop, 'MaxMassReclaim') + Remaining(prop, 'MaxEnergyReclaim') > 0
    end

    -- (FAF's blueprints loader turns CommandCaps into CommandCapsHash, which FAF's Unit.lua reads, line 382)
    local function CanReclaim(unit)
        if unit.Dead then return false end
        local general = unit:GetBlueprint().General or {}
        if general.CommandCapsHash then return general.CommandCapsHash['RULEUCC_Reclaim'] and true or false end
        if type(general.CommandCaps) == 'table' and general.CommandCaps.RULEUCC_Reclaim then return true end
        return unit.TestCommandCaps and unit:TestCommandCaps('RULEUCC_Reclaim') and true or false
    end

    local function Tell(army, text)
        if GetFocusArmy() == army then print(text) end
    end

    -- an entity's id: FAF's scripts keep it in the field EntityId, the original game's don't (2026-12-01: on the
    -- original's scripts every box failed at its first claim, "table index is nil", and nothing was reclaimed)
    local function IdOf(e)
        local id = e.EntityId
        if id == nil and e.GetEntityId then id = e:GetEntityId() end
        return id
    end

    -- inside a four-sided area (convex: the ground under a box on the screen), either way round
    local function Inside(q, x, z)
        local sign = 0
        for i = 1, 4 do
            local a, b = q[i], q[math.mod(i, 4) + 1]
            local c = (b[1] - a[1]) * (z - a[2]) - (b[2] - a[2]) * (x - a[1])
            if c ~= 0 then
                local s = c > 0 and 1 or -1
                if sign == 0 then sign = s elseif s ~= sign then return false end
            end
        end
        return true
    end

    -- The nearest prop of the area to (fx, fz) for `unit`: a square round the point that doubles until the nearest
    -- free prop found lies within it (then nothing nearer can lie outside it) or it covers the whole area.
    local examined = 0   -- (entities looked at by the last search: the debug log's measure of its cost)
    local function Nearest(job, unit, fx, fz)
        local r = 16
        examined = 0
        while true do
            local x0, z0 = math.max(job.x0, fx - r), math.max(job.z0, fz - r)
            local x1, z1 = math.min(job.x1, fx + r), math.min(job.z1, fz + r)
            local free, freeD, taken, takenD
            if x0 <= x1 and z0 <= z1 then
                local found = GetReclaimablesInRect(x0, z0, x1, z1) or {}
                examined = examined + table.getn(found)
                local props, worth, inside = 0, 0, 0
                for _, e in found do
                    local eid = IsProp(e) and not e:BeenDestroyed() and IdOf(e)
                    if eid ~= nil and eid ~= false then props = props + 1 end
                    if eid ~= nil and eid ~= false and not job.skip[eid] and Worth(e) then
                        worth = worth + 1
                        local ex, _, ez = e:GetPositionXYZ()
                        if Inside(job.quad, ex, ez) then inside = inside + 1 end
                        if Inside(job.quad, ex, ez) then
                            local dx, dz = ex - fx, ez - fz
                            local d = dx * dx + dz * dz
                            local owner = job.claims[eid]
                            if owner == nil or owner == unit then
                                if not freeD or d < freeD then free, freeD = e, d end
                            elseif not takenD or d < takenD then
                                taken, takenD = e, d
                            end
                        end
                    end
                end
                if DebugOn then Debug(string.format("search r %d: %d found, %d props, %d worth, %d inside", r, table.getn(found), props, worth, inside)) end
            end
            local whole = x0 <= job.x0 and z0 <= job.z0 and x1 >= job.x1 and z1 >= job.z1
            if free and (freeD <= r * r or whole) then return free end
            if whole then return taken end
            r = r * 2
        end
    end

    -- the hunt's order in the unit's queue: its index, and the queue's length
    local function FindOrder(unit, propId)
        local queue = unit:GetCommandQueue() or {}
        for i, c in queue do
            -- (both as text: the original's GetEntityId gives a number, FAF's EntityId field is text)
            if c.targetId ~= nil and tostring(c.targetId) == tostring(propId) then return i, table.getn(queue) end
        end
        return nil, table.getn(queue)
    end

    local function Release(job, unit, st)
        if st.propId and job.claims[st.propId] == unit then job.claims[st.propId] = nil end
        st.propId, st.prop = nil, nil
    end

    -- (job.list keeps the engineers in the order they were given, and every pass over them goes by it: a table keyed by
    -- the units themselves goes round in the order of their addresses, which differ between PCs and between a game and
    -- its replay, and the claims would then differ too)
    local function Leave(job, unit, why)
        local st = job.units[unit]
        if not st then return end
        Debug(string.format("tick %d unit %s leaves the hunt%s", GetGameTick(), tostring(IdOf(unit)), why and (": " .. why) or ""))
        Release(job, unit, st)
        job.units[unit] = nil
        for i, u in job.list do
            if u == unit then table.remove(job.list, i) break end
        end
        job.count = job.count - 1
        if unit.RemasterReclaimJob == job then unit.RemasterReclaimJob = nil end
        if why then Tell(job.army, why) end
    end

    -- the next prop for the unit, from (fx, fz); false when the area has nothing left for it
    local function Next(job, unit, st, fx, fz)
        Release(job, unit, st)
        local prop = Nearest(job, unit, fx, fz)
        if not prop then return false end
        st.prop, st.propId = prop, IdOf(prop)
        job.claims[st.propId] = unit
        IssueReclaim({ unit }, prop)
        if DebugOn then
            local px, _, pz = prop:GetPositionXYZ()
            local q = unit:GetCommandQueue() or {}
            Debug(string.format("tick %d unit %s -> prop %s %s at %.1f,%.1f (mass %.1f energy %.1f); queue now %d; searched %d",
                GetGameTick(), tostring(IdOf(unit)), tostring(st.propId), tostring(prop.Blueprint and prop.Blueprint.BlueprintId),
                px, pz, Remaining(prop, 'MaxMassReclaim'), Remaining(prop, 'MaxEnergyReclaim'), table.getn(q), examined))
        end
        return true
    end

    local function Watch(job)
        while job.count > 0 do
            WaitTicks(CheckTicks)
            local pass = {}
            for i, u in job.list do pass[i] = u end   -- (Leave takes units out of the list meanwhile)
            for _, unit in pass do
                local st = job.units[unit]
                if not st then
                    -- (left already)
                elseif unit.Dead or unit:BeenDestroyed() or SC64Army(unit) ~= job.army or unit.RemasterReclaimJob ~= job then
                    Leave(job, unit)
                elseif st.stopped then
                    Leave(job, unit)
                else
                    local at, n = nil, 0
                    if st.propId then at, n = FindOrder(unit, st.propId) end
                    if at then
                        if at < n then st.last = true end      -- orders queued behind it: the hunt ends after it
                    elseif n > 0 then
                        if DebugOn then
                            local ids = {}
                            for _, c in unit:GetCommandQueue() or {} do table.insert(ids, tostring(c.commandType) .. ":" .. tostring(c.targetId)) end
                            Debug("takeover: ours " .. tostring(st.propId) .. ", the queue " .. table.concat(ids, " "))
                        end
                        Leave(job, unit)                         -- another order took over
                    elseif st.last then
                        Leave(job, unit)                         -- its own orders came after the hunt's last one
                    else
                        -- the queue is empty: the prop is taken, gone, or could not be reached
                        if st.prop and not st.prop:BeenDestroyed() and Worth(st.prop) then
                            job.skip[st.propId] = true
                            st.failures = st.failures + 1
                        else
                            st.failures = 0
                        end
                        if st.failures >= MaxFailures then
                            Leave(job, unit, "Area reclaim: an engineer cannot reach what is left")
                        else
                            local ux, _, uz = unit:GetPositionXYZ()
                            if not Next(job, unit, st, ux, uz) then
                                Debug("nothing left for it in the area")
                                Leave(job, unit)
                                if job.count == 0 then Tell(job.army, "Area reclaim: the area is clear") end
                            end
                        end
                    end
                end
            end
        end
    end

    ---@param data { Corners: number[][], Clear: boolean }
    ---@param units Unit[]
    local function ReclaimArea(data, units)
        if type(data) ~= 'table' or type(data.Corners) ~= 'table' then return end
        local quad = {}
        for i = 1, 4 do
            local c = data.Corners[i]
            if type(c) ~= 'table' or type(c[1]) ~= 'number' or type(c[2]) ~= 'number' or c[1] ~= c[1] or c[2] ~= c[2] then
                return
            end
            quad[i] = { c[1], c[2] }
        end
        local job = {
            quad = quad, claims = {}, skip = {}, units = {}, list = {}, count = 0,
            x0 = math.min(quad[1][1], quad[2][1], quad[3][1], quad[4][1]),
            z0 = math.min(quad[1][2], quad[2][2], quad[3][2], quad[4][2]),
            x1 = math.max(quad[1][1], quad[2][1], quad[3][1], quad[4][1]),
            z1 = math.max(quad[1][2], quad[2][2], quad[3][2], quad[4][2]),
        }
        local reclaimers = {}
        for _, u in SC64Secure(units) do
            if CanReclaim(u) then table.insert(reclaimers, u) end
        end
        Debug(string.format("tick %d area %.0f,%.0f..%.0f,%.0f, %d units given, %d reclaimers, clear %s", GetGameTick(),
            job.x0, job.z0, job.x1, job.z1, table.getn(units or {}), table.getn(reclaimers), tostring(data.Clear)))
        if not reclaimers[1] then return end
        job.army = SC64Army(reclaimers[1])
        if data.Clear then IssueClearCommands(reclaimers) end

        local given = 0
        for _, u in reclaimers do
            if SC64Army(u) == job.army then
                local old = u.RemasterReclaimJob
                if old and old.units[u] then Leave(old, u) end
                u.RemasterReclaimJob = job
                local st = { failures = 0 }
                job.units[u] = st
                table.insert(job.list, u)
                job.count = job.count + 1
                -- from where it stands, or with Shift from its queue's last order
                local fx, _, fz = u:GetPositionXYZ()
                if not data.Clear then
                    local queue = u:GetCommandQueue() or {}
                    local last = queue[table.getn(queue)]
                    if last and type(last.x) == 'number' and (last.x ~= 0 or last.z ~= 0) then fx, fz = last.x, last.z end
                end
                if Next(job, u, st, fx, fz) then
                    given = given + 1
                else
                    Leave(job, u)
                end
            end
        end
        if job.count == 0 then
            Tell(job.army, "Area reclaim: nothing to reclaim there")
            return
        end
        Tell(job.army, string.format("Area reclaim: %d engineer%s hunting", job.count, job.count == 1 and "" or "s"))
        ForkThread(Watch, job)
    end

    ---@param units Unit[]
    local function StopReclaimArea(data, units)
        for _, u in SC64Secure(units) do
            local job = u.RemasterReclaimJob
            if job and job.units[u] then job.units[u].stopped = true end
        end
    end

    local DoCallbackUnfixed = DoCallback
    function DoCallback(name, data, units)
        if name == 'RemasterReclaimArea' then
            return ReclaimArea(data, units)
        elseif name == 'RemasterReclaimAreaStop' then
            return StopReclaimArea(data, units)
        end
        return DoCallbackUnfixed(name, data, units)
    end
end


-- [supcom-fork] Reforged's attack-move button, the simulation's half (ours, 2026-12-01; requested: our
-- own scripts in place of the removed FAF scripts). The interface's half is
-- /moho64ui/reforged/attackmove.lua: a click on the ground in the button's order mode sends
--   ReforgedAttackMove { Location = {x, y, z}, Clear = bool }   with the selected units.
-- Every mobile unit of the sender's among them is given an aggressive move there (it goes there and fights whatever it
-- meets on the way), after its other orders when Clear is false (Shift held), instead of them when it is true.
-- Buildings are left out (a factory's attack-move rally is Alt and a right click, the engine's own). Only the order's
-- data and the simulation's state decide, so every player's game and every replay does the same.
do
    local function Number(v) return type(v) == 'number' and v == v and v > -1e6 and v < 1e6 end

    ---@param data { Location: number[], Clear: boolean }
    ---@param units Unit[]
    local function AttackMove(data, units)
        if type(data) ~= 'table' or type(data.Location) ~= 'table' then return end
        local p = data.Location
        if not (Number(p[1]) and Number(p[2]) and Number(p[3])) then return end
        local movers = EntityCategoryFilterDown(categories.MOBILE, SC64Secure(units))
        if not movers[1] then return end
        if data.Clear then IssueClearCommands(movers) end
        IssueAggressiveMove(movers, { p[1], p[2], p[3] })
    end

    local DoCallbackBeforeAttackMove = DoCallback
    function DoCallback(name, data, units)
        if name == 'ReforgedAttackMove' then
            return AttackMove(data, units)
        end
        return DoCallbackBeforeAttackMove(name, data, units)
    end
end


-- [supcom-fork] Engineering drones for every faction (ours, 2026-12-01; requested: the UEF commander's
-- helper drones as a lobby option for every faction). With the lobby option ReforgedDrones = 'all',
-- a commander of any faction but the UEF (which has the game's own drone upgrades) may have up to two of the UEF
-- commander's drones (UEA0001), bought by the interface's drone button:
--   ReforgedDrone {}   with the selected units
-- Each commander of the sender's among them that has room for one more, and none on its way, pays what the UEF
-- commander's own drone upgrade costs (its blueprint's LeftPod: 120 mass, 2,400 energy, over its build time at the
-- commander's build rate, 40 s for 400 at 10), by the game's own economy event, as a teleport is paid for; the
-- commander goes on with its work meanwhile. The drone then comes out of it, assists it (guards it), and dies with it.
-- It builds nothing of the UEF's (a build restriction on the UEF's units): another faction's drone assists, repairs,
-- reclaims and captures. Only the order's data and the simulation's state decide, so every player's game and every
-- replay does the same.
do
    local MaxDrones = 2

    local function On()
        return ScenarioInfo and ScenarioInfo.Options and ScenarioInfo.Options.ReforgedDrones == 'all'
    end

    -- the UEF commander's own drone upgrade's cost: mass, energy, build time
    local function Cost()
        local bp = GetUnitBlueprintByName and GetUnitBlueprintByName('uel0001')
        local e = bp and bp.Enhancements and bp.Enhancements.LeftPod
        return (e and e.BuildCostMass) or 120, (e and e.BuildCostEnergy) or 2400, (e and e.BuildTime) or 400
    end

    local function Drones(acu)
        local alive = {}
        for _, d in (acu.ReforgedDrones or {}) do
            if not d.Dead and not d:BeenDestroyed() then table.insert(alive, d) end
        end
        acu.ReforgedDrones = alive
        return alive
    end

    local function Say(army, text)
        if GetFocusArmy() == army then print(text) end
    end

    local function Make(acu)
        local mass, energy, buildTime = Cost()
        local rate = acu.GetBuildRate and acu:GetBuildRate() or 10
        local seconds = math.max(1, buildTime / math.max(1, rate))
        local army = acu:GetArmy()
        acu.ReforgedDroneUnderWay = true
        Say(army, string.format("Engineering drone: under way, %d mass and %d energy over %d seconds", mass, energy, seconds))
        local event = CreateEconomyEvent(acu, energy, mass, seconds)
        WaitFor(event)
        RemoveEconomyEvent(acu, event)
        acu.ReforgedDroneUnderWay = false
        if acu.Dead or acu:BeenDestroyed() then return end
        local x, y, z = acu:GetPositionXYZ()
        local drone = CreateUnitHPR('UEA0001', army, x, y + 2, z, 0, 0, 0)
        if not drone then return end
        acu.ReforgedDroneCount = (acu.ReforgedDroneCount or 0) + 1
        -- (the drone's script tells its parent of its death; a commander of another faction has no such method of its own)
        if not acu.NotifyOfPodDeath then acu.NotifyOfPodDeath = function(self, podName) Drones(self) end end
        if drone.SetParent then drone:SetParent(acu, 'ReforgedDrone' .. acu.ReforgedDroneCount) end
        drone:SetCreator(acu)
        drone:AddBuildRestriction(categories.UEF)
        acu.Trash:Add(drone)
        table.insert(acu.ReforgedDrones, drone)
        IssueGuard({ drone }, acu)
        Say(army, "Engineering drone: ready")
    end

    ---@param units Unit[]
    local function Drone(data, units)
        if not On() then return end
        for _, acu in EntityCategoryFilterDown(categories.COMMAND - categories.UEF, SC64Secure(units)) do
            acu.ReforgedDrones = acu.ReforgedDrones or {}
            if not acu.ReforgedDroneUnderWay and table.getn(Drones(acu)) < MaxDrones then
                ForkThread(Make, acu)
            elseif not acu.ReforgedDroneUnderWay then
                Say(acu:GetArmy(), "Engineering drone: this commander has two already")
            end
        end
    end

    local DoCallbackBeforeDrone = DoCallback
    function DoCallback(name, data, units)
        if name == 'ReforgedDrone' then
            return Drone(data, units)
        end
        return DoCallbackBeforeDrone(name, data, units)
    end
end


-- [supcom-fork] Map painting, the simulation's half (ours, 2026-12-01; the QoL list's "Map painting": draw on the map,
-- seen by allies and kept in the replay). The interface's half is /moho64ui/reforged/paint.lua: a stroke drawn with
-- Ctrl, Alt and the right mouse button sends
--   ReforgedPaint { Points = { x1, y1, z1, x2, y2, z2, ... }, Color = 1..8 }   and a click without a stroke sends
--   ReforgedPaint { Clear = true }   (the sender's own strokes go).
-- The simulation only passes it on, with the sender's army (the army the order's command source may command), in
-- Sync.ReforgedPaint; since it goes through the game's orders, every player's game gets it at the same beat and the
-- replay keeps it. Nothing of the simulation's state changes. An observer's (no army) is dropped.
do
    local MaxPoints = 400

    local function SenderArmy()
        for _, brain in ArmyBrains do
            local i = brain:GetArmyIndex()
            if not ArmyIsCivilian(i) and OkayToMessWithArmy(i) then return i end
        end
    end

    local function Number(v) return type(v) == 'number' and v == v and v > -1e5 and v < 1e5 end

    local function Paint(data)
        if type(data) ~= 'table' then return end
        local army = SenderArmy()
        if not army then return end
        if not Sync.ReforgedPaint then Sync.ReforgedPaint = {} end
        if data.Clear then
            table.insert(Sync.ReforgedPaint, { army = army, clear = true })
            return
        end
        local p = data.Points
        if type(p) ~= 'table' then return end
        local n = table.getn(p)
        if n < 6 or n > MaxPoints * 3 or math.mod(n, 3) ~= 0 then return end
        local points = {}
        for i = 1, n do
            if not Number(p[i]) then return end
            points[i] = p[i]
        end
        local color = type(data.Color) == 'number' and math.floor(data.Color) or 1
        if color < 1 or color > 8 then color = 1 end
        table.insert(Sync.ReforgedPaint, { army = army, points = points, color = color, tick = GetGameTick() })
    end

    local DoCallbackBeforePaint = DoCallback
    function DoCallback(name, data, units)
        if name == 'ReforgedPaint' then
            return Paint(data)
        end
        return DoCallbackBeforePaint(name, data, units)
    end
end


-- [supcom-fork] Orders for a factory's queued units, the simulation's half (ours, 2026-12-03; requested:
-- a factory's queued item can be selected and given orders of its own,
-- different from the factory's; an item given none follows the factory's orders).
-- The interface's half is /moho64ui/reforged/queueorders.lua: a click in its order mode sends
--   ReforgedQueueOrders { Factory = entity id, Offset = n, Count = n, Id = blueprint, Location = {x, y, z},
--                         Kind = 'move' | 'attackmove', Add = bool }   with the selected units (the factory)
-- The factory's units are numbered as it begins them (a watch on its focus unit, every tick, from the first such
-- order on). The item's units are the Count after the Offset ahead of it in the queue (the unit under way the
-- first); each of them, when it is finished and has rolled out of the factory, is given the item's orders in place
-- of the factory's (a move, or an attack-move, to each place in turn). A unit of another blueprint at that number
-- (the queue changed) is left to the factory's orders. Only the orders' data and the simulation's state decide, so
-- every player's game and every replay does the same.
do
    local function Number(v) return type(v) == 'number' and v == v and v > -1e6 and v < 1e6 end

    local function Give(u, orders)
        if u.Dead or u:BeenDestroyed() then return end
        IssueClearCommands({ u })
        for _, o in orders do
            if o.kind == 'attackmove' then IssueAggressiveMove({ u }, o.at) else IssueMove({ u }, o.at) end
        end
    end

    -- each finished unit of a rule: wait until it has left the factory (or three seconds), then its orders
    local function Release(f, u, orders)
        ForkThread(function()
            local fx, _, fz = f:GetPositionXYZ()
            local bp = f:GetBlueprint()
            local size = math.max((bp and bp.Footprint and bp.Footprint.SizeX) or 4, (bp and bp.Footprint and bp.Footprint.SizeZ) or 4)
            for i = 1, 30 do
                WaitTicks(1)
                if u.Dead or u:BeenDestroyed() then return end
                local ux, _, uz = u:GetPositionXYZ()
                local dx, dz = ux - fx, uz - fz
                if i >= 4 and dx * dx + dz * dz > (size / 2 + 2) * (size / 2 + 2) then break end
            end
            Give(u, orders)
        end)
    end

    local function Watch(f)
        local Q = f.ReforgedQueue
        Q.watching = true
        ForkThread(function()
            local pending = {}   -- the units begun that a rule may want, until they are finished
            while not f.Dead and not f:BeenDestroyed() do
                local fu = f:GetFocusUnit()
                if fu and fu ~= Q.last and not fu.Dead and EntityCategoryContains(categories.MOBILE, fu) then
                    Q.started = Q.started + 1
                    Q.last = fu
                    table.insert(pending, { u = fu, n = Q.started })
                end
                local keep = {}
                for _, p in pending do
                    local u = p.u
                    if not u.Dead and not u:BeenDestroyed() then
                        if u:GetFractionComplete() >= 1 and not u:IsUnitState('BeingBuilt') then
                            for _, r in Q.rules do
                                if p.n >= r.from and p.n <= r.to and u:GetUnitId() == r.id then
                                    Release(f, u, r.orders)
                                    break
                                end
                            end
                        else
                            table.insert(keep, p)
                        end
                    end
                end
                pending = keep
                -- (rules wholly behind the count are done)
                local rules = {}
                for _, r in Q.rules do
                    if r.to >= Q.started or (pending[1] and r.to >= pending[1].n) then table.insert(rules, r) end
                end
                Q.rules = rules
                if not Q.rules[1] and not pending[1] then break end
                WaitTicks(1)
            end
            Q.watching = false
        end)
    end

    local function QueueOrders(data, units)
        if type(data) ~= 'table' or type(data.Location) ~= 'table' then return end
        local p = data.Location
        if not (Number(p[1]) and Number(p[2]) and Number(p[3]) and Number(data.Offset) and Number(data.Count)) then return end
        if type(data.Id) ~= 'string' then return end
        local f
        for _, u in EntityCategoryFilterDown(categories.FACTORY, SC64Secure(units)) do
            if tostring(u:GetEntityId()) == tostring(data.Factory) then f = u end
        end
        if not f then return end
        local Q = f.ReforgedQueue
        if not Q then
            Q = { started = 0, rules = {} }
            f.ReforgedQueue = Q
            -- (the unit under way now is the first one counted)
            local fu = f:GetFocusUnit()
            if fu and not fu.Dead and EntityCategoryContains(categories.MOBILE, fu) and fu:GetFractionComplete() < 1 then
                Q.started, Q.last = 1, fu
                Q.firstPending = fu
            end
        end
        -- the item's numbers: the queue's first unit is the one under way (if any), else the next one begun
        local fu = f:GetFocusUnit()
        local building = fu and not fu.Dead and fu == Q.last and fu:GetFractionComplete() < 1
        local base = building and Q.started or (Q.started + 1)
        local from = base + math.floor(data.Offset)
        local to = from + math.max(1, math.floor(data.Count)) - 1
        local order = { kind = (data.Kind == 'attackmove') and 'attackmove' or 'move', at = { p[1], p[2], p[3] } }
        local rule
        for _, r in Q.rules do
            if r.from == from and r.to == to and r.id == data.Id then rule = r end
        end
        if rule and data.Add then
            table.insert(rule.orders, order)
        else
            if rule then
                rule.orders = { order }
            else
                table.insert(Q.rules, { from = from, to = to, id = data.Id, orders = { order } })
            end
        end
        if not Q.watching then
            Watch(f)
        end
        -- (the unit under way when the first rule came is watched too)
        if Q.firstPending and not Q.firstWatched then
            Q.firstWatched = true
            local u0 = Q.firstPending
            ForkThread(function()
                while not u0.Dead and not u0:BeenDestroyed() and (u0:GetFractionComplete() < 1 or u0:IsUnitState('BeingBuilt')) do WaitTicks(1) end
                if u0.Dead or u0:BeenDestroyed() then return end
                for _, r in Q.rules do
                    if 1 >= r.from and 1 <= r.to and u0:GetUnitId() == r.id then
                        Release(f, u0, r.orders)
                        break
                    end
                end
            end)
        end
    end

    local DoCallbackBeforeQueueOrders = DoCallback
    function DoCallback(name, data, units)
        if name == 'ReforgedQueueOrders' then
            return QueueOrders(data, units)
        end
        return DoCallbackBeforeQueueOrders(name, data, units)
    end
end

-- [supcom-fork] Reforged or Vanilla (2026-12-06; the lobby's ReforgedMode): in a Vanilla game Reforged's own orders from the
-- interface (area reclaim, attack-move, the drones, map painting, a queued unit's orders) are not taken, as the original
-- game's interface sends none of them. The game's own callbacks are untouched.
do
    local Reforged = { RemasterReclaimArea = true, RemasterReclaimAreaStop = true, ReforgedAttackMove = true, ReforgedDrone = true,
        ReforgedPaint = true, ReforgedQueueOrders = true }
    local DoCallbackBeforeVanilla = DoCallback
    function DoCallback(name, data, units)
        if Reforged[name] and (ScenarioInfo.Options or {}).ReforgedMode == 'vanilla' then return end
        return DoCallbackBeforeVanilla(name, data, units)
    end
end

-- [ui3] (ours, 2026-12-11; Q3-ui3) Giving to an ally, checked by the simulation (the game's Diplomacy panel sends these,
-- and Reforged's score board; a changed interface could send anything). The game's own GiveResourcesToPlayer and
-- GiveUnitsToPlayer are carried out only when:
-- - the sender may command the army it gives from (OkayToMessWithArmy, as every other order);
-- - the army it gives to is another army, an ally of the giver, not a civilian one, and neither is defeated;
-- - for resources, each share is a fraction of what the giver has stored, from 0 to 1 (more is taken as all, less than
--   nothing or not a number as nothing: the game's own takes "a fraction" times what is stored, so a share of -1 took
--   from the ally and gave to the giver);
-- - for units, only the giver's own units are given (the game's own looked at the first unit's army alone).
-- Every case the game's own interface sends passes unchanged. In both Reforged and Vanilla games, as the engine's own
-- fixes: it only refuses what no interface of the game sends.
do
    local function Army(v)
        if type(v) ~= 'number' or v ~= math.floor(v) or v < 1 or v > table.getn(ArmyBrains) then return nil end
        return v
    end
    local function Share(v)
        if type(v) ~= 'number' or not (v > 0) then return 0 end
        return v < 1 and v or 1
    end
    -- the giver and the ally when giving between them is allowed, else nil
    local function Allies(data)
        if type(data) ~= 'table' then return nil end
        local from, to = Army(data.From), Army(data.To)
        if not (from and to) or from == to or not OkayToMessWithArmy(from) then return nil end
        if ArmyIsCivilian(to) or not IsAlly(from, to) then return nil end
        if GetArmyBrain(from):IsDefeated() or GetArmyBrain(to):IsDefeated() then return nil end
        return from, to
    end
    local DoCallbackBeforeGiving = DoCallback
    function DoCallback(name, data, units)
        if name == 'GiveResourcesToPlayer' then
            local from, to = Allies(data)
            if not from then return end
            return DoCallbackBeforeGiving(name, { From = from, To = to, Mass = Share(data.Mass), Energy = Share(data.Energy) }, units)
        elseif name == 'GiveUnitsToPlayer' then
            local from, to = Allies(data)
            if not from then return end
            local own = {}
            for _, u in (type(units) == 'table' and units or {}) do
                if type(u) == 'table' and u.BeenDestroyed and not u:BeenDestroyed() and not u.Dead and u:GetArmy() == from then
                    table.insert(own, u)
                end
            end
            if table.getn(own) == 0 then return end
            return DoCallbackBeforeGiving(name, { From = from, To = to }, own)
        end
        return DoCallbackBeforeGiving(name, data, units)
    end
end

-- [fixes] (2026-12-11, builder bugs2; clean-room sim.md F-sim-591) The original game's own callbacks take a request's
-- data as it comes, and a missing unit or a wrong field raises a script error part way (SpawnPing's then leaves its
-- lock on, so nobody's ping shows again). Here, in both modes (an honest request is never refused, so a game plays
-- as before): the army a request acts for must be a real army number the sender may command (OkayToMessWithArmy); an
-- army named as the other side must be a real army number; a self-destruct keeps only the living units the sender
-- may command, each one; a ping needs its place and owner as numbers. A request left with nothing valid does nothing.
-- (Gifts of units and resources: the give guard's block above.)
do
    local function ArmyNumber(n)
        return type(n) == 'number' and n == math.floor(n) and n >= 1 and n <= table.getn(ArmyBrains)
    end
    local function OwnArmy(n) return ArmyNumber(n) and OkayToMessWithArmy(n) end
    local guards = {
        SetResourceSharing = function(data, units) return type(data) == 'table' and OwnArmy(data.Army), data, units end,
        RequestAlliedVictory = function(data, units) return type(data) == 'table' and OwnArmy(data.Army), data, units end,
        SetOfferDraw = function(data, units) return type(data) == 'table' and OwnArmy(data.Army), data, units end,
        BreakAlliance = function(data, units)
            return type(data) == 'table' and OwnArmy(data.From) and ArmyNumber(data.To), data, units
        end,
        ToggleSelfDestruct = function(data, units)
            if type(data) ~= 'table' or type(data.units) ~= 'table' then return false end
            local ids = {}
            for _, id in data.units do
                local u = (type(id) == 'string' or type(id) == 'number') and GetEntityById(id)
                if u and u.GetArmy and not u.Dead and OkayToMessWithArmy(u:GetArmy()) then table.insert(ids, id) end
            end
            if table.getn(ids) == 0 then return false end
            local copy = {}
            for k, v in data do copy[k] = v end
            copy.units = ids
            return true, copy, units
        end,
        SpawnPing = function(data, units)
            if type(data) ~= 'table' or type(data.Owner) ~= 'number' or type(data.Location) ~= 'table' then return false end
            for i = 1, 3 do
                if type(data.Location[i]) ~= 'number' then return false end
            end
            return true, data, units
        end,
    }
    local DoCallbackBeforeChecks = DoCallback
    function DoCallback(name, data, units)
        local guard = guards[name]
        if guard then
            local ok, checkedData, checkedUnits = guard(data, units)
            if not ok then return end
            return DoCallbackBeforeChecks(name, checkedData, checkedUnits)
        end
        return DoCallbackBeforeChecks(name, data, units)
    end
end
