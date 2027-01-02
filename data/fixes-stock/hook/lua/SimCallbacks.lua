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
-- [reclaimline] (2026-12-24, TODO 79, a player's video: "still cannot be collected everywhere")
--   * A box takes what it touches, not only what has its middle in it: a tree group's trees stand up to six units from the
--     group's own place, a large rock reaches three, and a small box over the trees one sees found "nothing to reclaim".
--   * Areas given with Shift stand in line: each is hunted empty before the next (before, a second box ended the first
--     one's hunt after a single prop). One order of each waiting area stays in the engineer's queue, so that its line on
--     the map shows where it goes next; the orders are laid anew each time the hunt takes its next prop.
--   * A box with nothing in it changes nothing: the engineer keeps its orders and its hunt.
--
-- [onekind] (2026-12-27; wish from the Russian chat of 2026-12-25: "a held key that takes one kind only, all T1 generators,
-- rocks only") Alt held as the box begins: RemasterReclaimArea has Only = { x, z }, the ground under the box's first corner.
-- What stands there says what is hunted: a tree (trees only), a rock (rocks only), a wreck (wrecks only), or a finished or
-- unfinished building of the player's own (all of his buildings of that type in the box). Never a mobile unit, a
-- commander, or anything of another player's. Nothing there: a line of text, and no order is touched.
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
        if not IsProp(prop) then return not prop.Dead end   -- [onekind] (a building of the player's own)
        return Remaining(prop, 'MaxMassReclaim') + Remaining(prop, 'MaxEnergyReclaim') > 0
    end

    -- [onekind] a prop's kind: a wreck; else what it gives more of (a tree energy, a rock mass)
    local function KindOf(prop)
        if prop.AssociatedBP or prop.IsWreckage then return 'wrecks' end
        if (prop.MaxEnergyReclaim or 0) > (prop.MaxMassReclaim or 0) then return 'trees' end
        return 'rocks'
    end
    -- [onekind] whether the area's hunt takes it: any prop, or only what `job.only` says
    local function Wanted(job, e)
        local only = job.only
        if IsProp(e) then return not only or only.kind == KindOf(e) end
        return only and only.building and IsUnit(e) and not e.Dead and SC64Army(e) == job.army
            and e:GetBlueprint().BlueprintId == only.building or false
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

    -- [reclaimline] how far (x, z) lies outside the area (0: inside)
    local function Outside(q, x, z)
        if Inside(q, x, z) then return 0 end
        local least
        for i = 1, 4 do
            local a, b = q[i], q[math.mod(i, 4) + 1]
            local ex, ez = b[1] - a[1], b[2] - a[2]
            local l = ex * ex + ez * ez
            local t = l > 0 and math.max(0, math.min(1, ((x - a[1]) * ex + (z - a[2]) * ez) / l)) or 0
            local dx, dz = x - a[1] - ex * t, z - a[2] - ez * t
            local d = dx * dx + dz * dz
            if not least or d < least then least = d end
        end
        return math.sqrt(least)
    end

    -- [reclaimline] whether the area touches the prop: its middle inside, or a tree of a tree group (each a bone of it), or
    -- the prop's own size round its middle (a wreck's: its unit's)
    local Farthest = 7       -- (how far outside the area a prop's middle is looked for: the largest tree groups reach 6)
    local TreeReach = 1.0
    local function Touches(q, prop, x, z)
        local out = Outside(q, x, z)
        if out <= 0 then return true end
        if out > Farthest then return false end
        local bp = prop:GetBlueprint()
        if bp.ScriptClass == 'TreeGroup' and prop.GetBoneCount then
            for b = 0, prop:GetBoneCount() - 1 do
                local p = prop:GetPosition(b)
                if Outside(q, p[1], p[3]) <= TreeReach then return true end
            end
            return false
        end
        local size = math.max(bp.SizeX or 0, bp.SizeZ or 0)
        local of = prop.AssociatedBP and __blueprints[prop.AssociatedBP]
        if of then size = math.max(size, of.SizeX or 0, of.SizeZ or 0) end
        return out <= math.max(TreeReach, size * 0.5)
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
                    local eid = Wanted(job, e) and not e:BeenDestroyed() and IdOf(e)
                    if eid ~= nil and eid ~= false then props = props + 1 end
                    if eid ~= nil and eid ~= false and not job.skip[eid] and Worth(e) then
                        worth = worth + 1
                        local ex, _, ez = e:GetPositionXYZ()
                        if Touches(job.quad, e, ex, ez) then
                            inside = inside + 1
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

    -- [reclaimline] the orders after the unit's own hunt order (all of them when it is not in the queue) that are neither it
    -- nor a waiting area's: how many
    local function Foreign(unit, st)
        local at = st.propId and FindOrder(unit, st.propId) or 0
        local ours = {}
        if st.propId then ours[tostring(st.propId)] = true end
        for _, w in st.waiting do ours[tostring(w.propId)] = true end
        local n = 0
        for i, c in unit:GetCommandQueue() or {} do
            if i > at and not (c.targetId ~= nil and ours[tostring(c.targetId)]) then n = n + 1 end
        end
        return n
    end

    local function Release(job, unit, st)
        if st.propId and job.claims[st.propId] == unit then job.claims[st.propId] = nil end
        st.propId, st.prop = nil, nil
    end

    -- (job.list keeps the engineers in the order they were given, and every pass over them goes by it: a table keyed by
    -- the units themselves goes round in the order of their addresses, which differ between PCs and between a game and
    -- its replay, and the claims would then differ too)
    -- [reclaimline] `goesOn`: to its next area, the waiting ones stay in line
    local function Leave(job, unit, why, goesOn)
        local st = job.units[unit]
        if not st then return end
        if not goesOn then
            for _, w in st.waiting do
                if w.job.claims[w.propId] == unit then w.job.claims[w.propId] = nil end
            end
            st.waiting = {}
        end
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

    -- [reclaimline] an area put in line for the unit: its nearest prop to (fx, fz) claimed and ordered; false: nothing there
    local function Mark(w, unit, fx, fz)
        if w.propId and w.job.claims[w.propId] == unit then w.job.claims[w.propId] = nil end
        w.prop = Nearest(w.job, unit, fx, fz)
        if not w.prop then
            w.propId = nil
            return false
        end
        w.propId = IdOf(w.prop)
        w.job.claims[w.propId] = unit
        IssueReclaim({ unit }, w.prop)
        return true
    end

    -- [reclaimline] the unit's next prop, and the waiting areas' orders behind it anew (its queue holds only those by now)
    local function Go(job, unit, st)
        local ux, _, uz = unit:GetPositionXYZ()
        if not st.waiting[1] then return Next(job, unit, st, ux, uz) end
        if not Nearest(job, unit, ux, uz) then
            Release(job, unit, st)
            return false
        end
        IssueClearCommands({ unit })
        Next(job, unit, st, ux, uz)
        local x, _, z = st.prop:GetPositionXYZ()
        local still = {}
        for _, w in st.waiting do
            local kept = w.prop and not w.prop:BeenDestroyed() and Worth(w.prop) and not w.job.skip[w.propId]
            if kept then IssueReclaim({ unit }, w.prop) else kept = Mark(w, unit, x, z) end
            if kept then
                table.insert(still, w)
                local wx, wy, wz = w.prop:GetPositionXYZ()   -- (never `_` here: in this Lua it is the loop's own key)
                x, z = wx, wz
            end
        end
        st.waiting = still
        return true
    end

    local Watch
    local function Join(job, unit, st)
        unit.RemasterReclaimJob = job
        job.units[unit] = st
        table.insert(job.list, unit)
        job.count = job.count + 1
    end
    local function Guard(job)
        if job.count > 0 and not job.watched then
            job.watched = true
            ForkThread(Watch, job)
        end
    end

    -- [reclaimline] on to the next area in line; false: none has anything left
    local function Advance(job, unit)
        local waiting = job.units[unit].waiting
        Leave(job, unit, nil, true)
        while waiting[1] do
            local w = table.remove(waiting, 1)
            if w.job.claims[w.propId] == unit then w.job.claims[w.propId] = nil end
            local st = { failures = 0, waiting = waiting }
            Join(w.job, unit, st)
            if Go(w.job, unit, st) then
                Guard(w.job)
                return true
            end
            waiting = st.waiting
            Leave(w.job, unit, nil, true)
        end
        return false
    end

    Watch = function(job)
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
                    local others = n > 0 and Foreign(unit, st) or 0
                    if at then
                        if others > 0 then st.last = true end  -- orders queued behind it: the hunt ends after it
                    elseif others > 0 then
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
                            if not (st.waiting[1] and Advance(job, unit)) then
                                Leave(job, unit, "Area reclaim: an engineer cannot reach what is left")
                            end
                        elseif not Go(job, unit, st) then
                            Debug("nothing left for it in the area")
                            if not (st.waiting[1] and Advance(job, unit)) then Leave(job, unit) end
                            if job.count == 0 then Tell(job.army, "Area reclaim: the area is clear") end
                        end
                    end
                end
            end
        end
        job.watched = false
    end

    -- [onekind] what the hunt is limited to by the thing at (x, z): { kind = 'trees' } or { building = id, name = };
    -- nil: nothing there. A building of the army's own before a prop, the nearest of each.
    local function OnlyAt(army, x, z)
        local r = 0.75
        local spot = { { x - r, z - r }, { x + r, z - r }, { x + r, z + r }, { x - r, z + r } }
        local building, buildingD, prop, propD
        for _, e in GetReclaimablesInRect(x - Farthest, z - Farthest, x + Farthest, z + Farthest) or {} do
            if not e:BeenDestroyed() and Worth(e) then
                local ex, _, ez = e:GetPositionXYZ()
                if Touches(spot, e, ex, ez) then
                    local d = (ex - x) * (ex - x) + (ez - z) * (ez - z)
                    if IsProp(e) then
                        if not propD or d < propD then prop, propD = e, d end
                    elseif IsUnit(e) and SC64Army(e) == army and EntityCategoryContains(categories.STRUCTURE, e) then
                        if not buildingD or d < buildingD then building, buildingD = e, d end
                    end
                end
            end
        end
        if building then return { building = building:GetBlueprint().BlueprintId, name = 'this building' } end
        if prop then return { kind = KindOf(prop), name = KindOf(prop) } end
        return nil
    end

    ---@param data { Corners: number[][], Clear: boolean, Only: number[] | nil }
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
            -- ([reclaimline] and round it, for what reaches into it)
            x0 = math.min(quad[1][1], quad[2][1], quad[3][1], quad[4][1]) - Farthest,
            z0 = math.min(quad[1][2], quad[2][2], quad[3][2], quad[4][2]) - Farthest,
            x1 = math.max(quad[1][1], quad[2][1], quad[3][1], quad[4][1]) + Farthest,
            z1 = math.max(quad[1][2], quad[2][2], quad[3][2], quad[4][2]) + Farthest,
        }
        local reclaimers = {}
        for _, u in SC64Secure(units) do
            if CanReclaim(u) then table.insert(reclaimers, u) end
        end
        Debug(string.format("tick %d area %.0f,%.0f..%.0f,%.0f, %d units given, %d reclaimers, clear %s", GetGameTick(),
            job.x0, job.z0, job.x1, job.z1, table.getn(units or {}), table.getn(reclaimers), tostring(data.Clear)))
        if not reclaimers[1] then return end
        job.army = SC64Army(reclaimers[1])
        local at = data.Only
        if type(at) == 'table' and type(at[1]) == 'number' and type(at[2]) == 'number' and at[1] == at[1] and at[2] == at[2] then  -- [onekind]
            job.only = OnlyAt(job.army, at[1], at[2])
            if not job.only then
                Tell(job.army, "Area reclaim: with Alt, begin the box on a tree, a rock, a wreck or a building of yours")
                return
            end
        end
        do  -- [reclaimline] (nothing there: no order is touched)
            local x, _, z = reclaimers[1]:GetPositionXYZ()
            if not Nearest(job, reclaimers[1], x, z) then
                Tell(job.army, "Area reclaim: nothing to reclaim there")
                return
            end
        end
        if data.Clear then IssueClearCommands(reclaimers) end

        local given, inLine = 0, 0
        for _, u in reclaimers do
            if SC64Army(u) == job.army then
                local old = u.RemasterReclaimJob
                -- from where it stands, or with Shift from its queue's last order
                local fx, _, fz = u:GetPositionXYZ()
                if not data.Clear then
                    local queue = u:GetCommandQueue() or {}
                    local last = queue[table.getn(queue)]
                    if last and type(last.x) == 'number' and (last.x ~= 0 or last.z ~= 0) then fx, fz = last.x, last.z end
                end
                local was = old and old.units[u]
                if was and not data.Clear and not was.last and not was.stopped and Foreign(u, was) == 0 then
                    -- [reclaimline] it hunts already, and nothing else is queued behind that: this area next in line
                    local w = { job = job }
                    if Mark(w, u, fx, fz) then
                        table.insert(was.waiting, w)
                        inLine = inLine + 1
                    end
                else
                    if was then Leave(old, u) end
                    local st = { failures = 0, waiting = {} }
                    Join(job, u, st)
                    if Next(job, u, st, fx, fz) then
                        given = given + 1
                    else
                        Leave(job, u)
                    end
                end
            end
        end
        if given > 0 then
            Tell(job.army, string.format("Area reclaim: %d engineer%s hunting%s", given, given == 1 and "" or "s",
                job.only and (", " .. job.only.name .. " only") or ""))
        elseif inLine > 0 then
            Tell(job.army, "Area reclaim: this area is next in line")
        else
            Tell(job.army, "Area reclaim: nothing to reclaim there")
        end
        Guard(job)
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
--   ReforgedPaint { Clear = true }   (the sender's own strokes go). Both with Army, the painter's own army.
-- The simulation only passes it on, with the sender's army (the army the order's command source may command), in
-- Sync.ReforgedPaint; since it goes through the game's orders, every player's game gets it at the same beat and the
-- replay keeps it. Nothing of the simulation's state changes. An observer's (no army) is dropped.
do
    local MaxPoints = 400

    -- (TODO 378) the army the painter names, when the order's sender may command it. Asked first: with cheats allowed
    -- every army may be commanded by everybody, and the first one of them was not the painter's.
    local function SenderArmy(named)
        if type(named) == 'number' and ArmyBrains[named] and not ArmyIsCivilian(named) and OkayToMessWithArmy(named) then
            return named
        end
        for _, brain in ArmyBrains do
            local i = brain:GetArmyIndex()
            if not ArmyIsCivilian(i) and OkayToMessWithArmy(i) then return i end
        end
    end

    local function Number(v) return type(v) == 'number' and v == v and v > -1e5 and v < 1e5 end

    local function Paint(data)
        if type(data) ~= 'table' then return end
        local army = SenderArmy(data.Army)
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

-- [cmd] Reforged's self-destruct (2026-12-11, task AQ item 3; /lua/selfdestruct.lua's hook): ReforgedSelfDestruct
-- { instant = bool } with the selection, the countdown key's and the instant key's. Not taken in a Vanilla game (as the
-- block above, which this one wraps: its check comes after this one's).
do
    local DoCallbackBeforeSelfDestruct = DoCallback
    function DoCallback(name, data, units)
        if name == 'ReforgedSelfDestruct' then
            if (ScenarioInfo.Options or {}).ReforgedMode == 'vanilla' then return end
            return import('/lua/selfdestruct.lua').ReforgedSelfDestruct(data, units)
        end
        return DoCallbackBeforeSelfDestruct(name, data, units)
    end
end

-- [cmd] Ringing a structure with engineers (2026-12-11, task AQ item 4; /lua/BuildingTemplates.lua's hook):
-- ReforgedRing { target = entity id, kind = 'storages' | 'fabricators4' | 'fabricators8' | 'power1' | 'power3',
-- clear = bool } with the selection, sent by the interface after an assist order on a structure or by the cap key.
-- Not taken in a Vanilla game.
do
    local DoCallbackBeforeRing = DoCallback
    function DoCallback(name, data, units)
        if name == 'ReforgedRing' then
            if (ScenarioInfo.Options or {}).ReforgedMode == 'vanilla' then return end
            return import('/lua/BuildingTemplates.lua').ReforgedRing(data, units)
        end
        return DoCallbackBeforeRing(name, data, units)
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
    -- the giver and the ally when giving between them is allowed, else nil ([U5]: Pair is the part a queued gift
    -- shares, below; an army a recall vote has sent home neither gives nor takes)
    local function Pair(from, to)
        if not (from and to) or from == to then return nil end
        if ArmyIsCivilian(to) or not IsAlly(from, to) then return nil end
        local giver, taker = GetArmyBrain(from), GetArmyBrain(to)
        if giver:IsDefeated() or taker:IsDefeated() or giver.ReforgedRecalled or taker.ReforgedRecalled then return nil end
        return from, to
    end
    local function Allies(data)
        if type(data) ~= 'table' then return nil end
        local from, to = Army(data.From), Army(data.To)
        if not (from and to) or not OkayToMessWithArmy(from) then return nil end
        return Pair(from, to)
    end
    -- [U3] (bugs1, 2026-12-11; F-ui-126 "Players may give units", F-sim-402) Two more for a gift of units, in Reforged
    -- games only (the lobby's ReforgedMode; a Vanilla game gives as above):
    -- - the lobby's ReforgedGive: 'all' (or none set) gives any unit; 'nobuilders' keeps engineers, factories,
    --   commanders and support commanders with the giver; 'none' keeps every unit. The giver is told what was kept
    --   (their own interface alone: GetFocusArmy is this client's, the game's state is not changed by it).
    -- - every unit given is marked with the giver's army (ReforgedGiver), for Share on defeat (aibrain.lua part 3): what a
    --   defeated player lent to a teammate, and what a teammate lent them. The units given are the receiver's new ones
    --   after the game's own hand-off (the game's transfer makes a new unit of each, its carried units too).
    -- Only the simulation's state decides which units go and which are marked: every player's game the same.
    local Builders = categories.ENGINEER + categories.FACTORY + categories.COMMAND + categories.SUBCOMMANDER
    local function Reforged() return (ScenarioInfo.Options or {}).ReforgedMode ~= 'vanilla' end
    local function GiveRule(from, own)
        local rule = (ScenarioInfo.Options or {}).ReforgedGive
        if rule ~= 'none' and rule ~= 'nobuilders' then return own end
        local kept = {}
        if rule == 'nobuilders' then
            for _, u in own do
                if not EntityCategoryContains(Builders, u) then table.insert(kept, u) end
            end
        end
        local held = table.getn(own) - table.getn(kept)
        if held > 0 and GetFocusArmy() == from then
            print(rule == 'none' and "Giving units is off in this game." or
                string.format("Builders can't be given in this game: %d kept.", held))
        end
        return kept
    end
    local function Marked(from, to, handOff)
        local brain = GetArmyBrain(to)
        local before = {}
        for _, u in brain:GetListOfUnits(categories.ALLUNITS, false) or {} do before[u] = true end
        local result = handOff()
        for _, u in brain:GetListOfUnits(categories.ALLUNITS, false) or {} do
            if not before[u] then u.ReforgedGiver = from end
        end
        return result
    end
    -- the giver's own living units of a list, each once
    local function Own(from, units)
        local own, seen = {}, {}
        for _, u in (type(units) == 'table' and units or {}) do
            if type(u) == 'table' and u.BeenDestroyed and not seen[u] and not u:BeenDestroyed() and not u.Dead and u:GetArmy() == from then
                seen[u] = true
                table.insert(own, u)
            end
        end
        return own
    end

    -- [U5] (bugs1, 2026-12-11; clean-room sim.md F-sim-436, F-sim-101, ui.md F-ui-152) Reforged games only: the one way
    -- units are given. The callback's gift (after Allies: the sender's check) and a queued gift (ReforgedQueuedGift
    -- below, after Pair: there the engine's order check stands for the sender's, as a player can give an order only to
    -- units of an army it may command) both come here, and nothing else gives units on a player's word:
    -- - the giver's own living units (Own), then the lobby's rule ([U3] GiveRule);
    -- - not given: commanders; a unit still being built, being captured, or carried by another (it goes with its
    --   carrier); one of no weight in the game (the category INSIGNIFICANTUNIT, where the game has it);
    -- - the rest the most valuable (mass) first, so that an ally at the unit cap is given the best of it (the engine's
    --   transfer refuses a unit past the cap, one at a time), by the game's own TransferUnitsOwnership, each marked with
    --   the giver ([U3] Marked);
    -- - "<giver> sent <receiver> N units" (or engineers, when every one is) to the giver's team
    --   (Sync.ReforgedGifts; every army's to a watcher, in a replay and after the game: ReforgedSeenHere).
    -- Returns the units given (the receiver's new ones).
    local Insignificant = categories.INSIGNIFICANTUNIT
    local Engineers = categories.ENGINEER - categories.COMMAND - categories.SUBCOMMANDER
    local function Movable(u)
        if EntityCategoryContains(categories.COMMAND, u) then return false end
        if Insignificant and EntityCategoryContains(Insignificant, u) then return false end
        if u:GetFractionComplete() < 1 or u:IsUnitState('BeingCaptured') or u:IsUnitState('Attached') then return false end
        local carrier = u:GetParent()
        return not carrier or carrier == u
    end
    local function ByValue(list)
        local rows = {}
        for _, u in list do
            local e = u:GetBlueprint().Economy
            table.insert(rows, { u = u, mass = e and e.BuildCostMass or 0, id = tonumber(u:GetEntityId()) or 0 })
        end
        table.sort(rows, function(a, b) if a.mass ~= b.mass then return a.mass > b.mass end return a.id < b.id end)
        local out = {}
        for k, r in rows do out[k] = r.u end
        return out
    end
    local function Told(from, to, given)
        if not ReforgedSeenHere({ [from] = true })[from] then return end
        local engineers = true
        for _, u in given do
            if not EntityCategoryContains(Engineers, u) then
                engineers = false
                break
            end
        end
        if not Sync.ReforgedGifts then Sync.ReforgedGifts = {} end
        table.insert(Sync.ReforgedGifts, { from = from, to = to, count = table.getn(given), engineers = engineers })
    end
    local function GiveChecked(from, to, units)
        local own = GiveRule(from, Own(from, units))
        local list = {}
        for _, u in own do
            if Movable(u) then table.insert(list, u) end
        end
        if not list[1] then return {} end
        list = ByValue(list)
        local given = {}
        Marked(from, to, function() given = import('/lua/SimUtils.lua').TransferUnitsOwnership(list, to) or {} end)
        LOG(string.format("Reforged: army %d gave army %d %d of %d units", from, to, table.getn(given), table.getn(list)))
        if given[1] then Told(from, to, given) end
        return given
    end

    -- [U5] (F-sim-101) A queued gift: a unit that reaches its gift order (the give package's hook of
    -- /lua/sim/ScriptTask.lua: { TaskName = 'ReforgedGive', ReforgedGiveTo = army }) is collected; a tick later every
    -- unit collected for the same giver and receiver goes together through GiveChecked (a unit that died or changed
    -- hands meanwhile is left out there), and the receiver's team sees an alert ping where the first one given stands.
    local Batches = {}
    local function Ping(to, u)
        local p = u:GetPosition()
        local ok, why = pcall(function()
            import('/lua/SimPing.lua').SpawnPing({ Owner = to - 1, Type = 'alert', Location = { p[1], p[2], p[3] }, Lifetime = 10,
                Mesh = 'alert_marker', Ring = '/game/marker/ring_yellow02-blur.dds', ArrowColor = 'yellow', Sound = 'UEF_Select_Radar' })
        end)
        if not ok then WARN("Reforged: a queued gift's ping: " .. tostring(why)) end
    end
    function ReforgedQueuedGift(unit, to)
        if not Reforged() or type(unit) ~= 'table' or not unit.BeenDestroyed or unit:BeenDestroyed() or unit.Dead then return end
        local from = unit:GetArmy()
        to = Army(to)
        if not Pair(from, to) then return end
        local key = from .. ':' .. to
        local batch = Batches[key]
        if not batch then
            batch = { units = {} }
            Batches[key] = batch
            ForkThread(function()
                WaitTicks(1)
                Batches[key] = nil
                if not Pair(from, to) then return end
                local given = GiveChecked(from, to, batch.units)
                if given[1] then Ping(to, given[1]) end
            end)
        end
        table.insert(batch.units, unit)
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
            if Reforged() then return GiveChecked(from, to, units) end  -- [U3], [U5] (above)
            local own = Own(from, units)
            if table.getn(own) == 0 then return end
            return DoCallbackBeforeGiving(name, { From = from, To = to }, own)
        end
        return DoCallbackBeforeGiving(name, data, units)
    end
end

-- [U5] (bugs1, 2026-12-11; clean-room sim.md F-sim-442, ui.md F-ui-151) Reforged's team recall vote:
--   ReforgedRecall { Army = the sender's army, Vote = true | false }
-- sent by /moho64ui/reforged/recall.lua; every rule (the sender must command Army, the team, the times, the count) is
-- /moho64ui/reforged/recall_sim.lua's. Not taken in a Vanilla game.
do
    local DoCallbackBeforeRecall = DoCallback
    function DoCallback(name, data, units)
        if name == 'ReforgedRecall' then
            if (ScenarioInfo.Options or {}).ReforgedMode == 'vanilla' then return end
            return import('/moho64ui/reforged/recall_sim.lua').Order(data)
        end
        return DoCallbackBeforeRecall(name, data, units)
    end
end

-- [supcom-fork] Reforged's target priorities, the simulation's half (ours, 2026-12-11; built
-- from the clean-room notes only). The interface's half is /moho64ui/reforged/targeting.lua: snipe mode (a right click
-- on the Attack button), the type under the cursor first, back to default, each sends
--   ReforgedTargetPriority { Preset = 'default' | 'snipe' | 'unit' | 'custom', ... }   with the selected units.
-- The lists and the rules are /moho64ui/reforged/targeting_sim.lua's. Not taken in a Vanilla game. Only the order's
-- data and the simulation's state decide, so every player's game and every replay does the same.
do
    local DoCallbackBeforeTargeting = DoCallback
    function DoCallback(name, data, units)
        if name == 'ReforgedTargetPriority' then
            if (ScenarioInfo.Options or {}).ReforgedMode == 'vanilla' then return end
            return import('/moho64ui/reforged/targeting_sim.lua').Apply(SC64Secure(units), data)
        end
        return DoCallbackBeforeTargeting(name, data, units)
    end
end

-- [supcom-fork] Reforged's orders spread over a selection, the simulation's half (ours, 2026-12-11; built from the
-- clean-room notes only). The interface's half is /moho64ui/reforged/distribute.lua; each with
-- the selected units:
--   ReforgedDistributeOrders    { Source = id, Clear = bool }   the source's queue spread over the selection
--   ReforgedCopyOrders          { Source = id, Clear = bool }   the source's queue given whole to the selection
--   ReforgedDistributeAssisters { }                             shields, stealth and scouts guard the rest, shared out
-- The rules are /moho64ui/reforged/distribute_sim.lua's (the source must be a live unit of the sender's army). Not
-- taken in a Vanilla game. Only the order's data and the simulation's state decide, so every player's game and every
-- replay does the same.
do
    local Spreads = { ReforgedDistributeOrders = 'Distribute', ReforgedCopyOrders = 'Copy', ReforgedDistributeAssisters = 'Assisters' }
    local DoCallbackBeforeDistribute = DoCallback
    function DoCallback(name, data, units)
        local f = Spreads[name]
        if f then
            if (ScenarioInfo.Options or {}).ReforgedMode == 'vanilla' then return end
            return import('/moho64ui/reforged/distribute_sim.lua')[f](SC64Secure(units), type(data) == 'table' and data or {})
        end
        return DoCallbackBeforeDistribute(name, data, units)
    end
end

-- [supcom-fork] Reforged's area attack, the simulation's half (ours, 2026-12-11; built from the
-- clean-room notes only). The interface's half is /moho64ui/reforged/areaattack.lua: after its click's attack on the
-- ground, a ring of at least 4 world units sends
--   ReforgedAreaAttack { Radius = world units }   with the selected units.
-- The points and the rules are /moho64ui/reforged/areaattack_sim.lua's. Not taken in a Vanilla game. Only the order's
-- data and the simulation's state decide, so every player's game and every replay does the same.
do
    local DoCallbackBeforeAreaAttack = DoCallback
    function DoCallback(name, data, units)
        if name == 'ReforgedAreaAttack' then
            if (ScenarioInfo.Options or {}).ReforgedMode == 'vanilla' then return end
            return import('/moho64ui/reforged/areaattack_sim.lua').Apply(SC64Secure(units), data)
        end
        return DoCallbackBeforeAreaAttack(name, data, units)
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

-- [coop] (2026-12-27) a mission with partners: the operation's questions to the interface (a film or a camera move is over, the
-- faction chosen, a marker on the screen) are answered by one computer alone, the leader's (/moho64ui/reforged/coop_sim.lua)
do
    for _, name in {'OnMovieFinished', 'OnCameraFinish', 'FactionSelection', 'MarkerOnScreen'} do
        local answer = Callbacks[name]
        if answer then
            local question = name
            Callbacks[name] = function(data, units)
                local how = ScenarioInfo.Options and ScenarioInfo.Options.ReforgedCoop
                if how == 'on' or how == 'shared' then
                    return import('/moho64ui/reforged/coop_sim.lua').Answer(question, function() return answer(data, units) end)
                end
                return answer(data, units)
            end
        end
    end
end

-- [skipnis] (TODO 265, 2026-12-30) a cinematic of a campaign mission is skipped: told to every PC at the same beat; the simulation
-- itself changes nothing (/moho64ui/reforged/skipnis.lua)
Callbacks.ReforgedSkipCinematic = function()
    if not ScenarioInfo.OpEnded then return end  -- (EnterNISMode sets it, ExitNISMode takes it back)
    local how = ScenarioInfo.Options and ScenarioInfo.Options.ReforgedCoop
    if (how == 'on' or how == 'shared') and not import('/moho64ui/reforged/coop_sim.lua').MaySkip() then return end
    Sync.ReforgedSkipCinematic = true
end
