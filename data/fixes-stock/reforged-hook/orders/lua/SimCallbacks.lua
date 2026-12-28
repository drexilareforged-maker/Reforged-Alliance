-- [cmd] Reforged orders from the interface (ours, 2026-12-11; task Q3-sim area "Orders", built from the plain-words
-- descriptions in the clean-room notes sim.md F-sim-102 to F-sim-109). A Reforged hook (package "orders"), joined to
-- the end of the game's own /lua/SimCallbacks.lua in a Reforged game only (a Vanilla game never reads it). Each takes
-- the sender's selected units (only those the sender may order) and changes nothing else; only the order's data and
-- the simulation's state decide, so every player's game and every replay does the same.
--
-- ReforgedRebuildWreck { Location = {x, y, z}, Clear = bool }: a repair order given on a wreck (the interface sends
--   this beside it: our hook of /lua/ui/game/commandmode.lua). The wreck nearest the place (within 6) that remembers
--   the structure it came from (the game's own wrecks keep its id as AssociatedBP) is rebuilt in place:
--   - the selected units that can build that structure each get a build order of it on the wreck's spot (the same
--     spot: they build it together); the others guard that spot (they help);
--   - without Shift (Clear) every selected unit's orders are cleared first;
--   - no wreck there, a wreck of a mobile unit, or no selected unit able to build it: nothing happens.
-- ReforgedStationsUpgrade { Target = 'xrb0204' | 'xrb0304', ClearTech2 = bool }: the Cybran engineering stations'
--   upgrade given without Shift starts at once instead of waiting behind the stations' work. Tech 1 stations not yet
--   upgrading: orders cleared, then the upgrade to tech 2. For tech 3 also: every tech 1 station of the selection gets
--   the tech 3 step queued, and tech 2 stations the upgrade to tech 3 (their orders cleared first only if asked; our
--   interface never asks).
-- ReforgedFactoryLoop { Target = entity id }: factories were told to assist the target. For each of them (of the
--   target's army) the chain "the target, the unit it assists, the unit that one assists, ..." is followed; when it
--   comes back to that factory (a loop), the target's orders are cleared, which ends the loop.
-- ReforgedLeadAssist { Leader = entity id, Clear = bool }: every selected unit but commanders (and the leader) assists
--   the leader (the interface picks it: the best engineer, /moho64ui/reforged/engineers.lua); with Clear their orders
--   are cleared first.
-- ReforgedAreaAssist { X, Z, Radius, Clear = bool }: the interface's assist ring on the ground (our Guard-mode drag:
--   /moho64ui/reforged/areaassist.lua; the rules are /moho64ui/reforged/areaassist_sim.lua's): the selected engineers are
--   given the game's own assist orders (and repair orders for hurt units) for every piece of work of their side's and its
--   allies' within the ring, spread over the pieces; with Clear their orders are cleared first. The sender is told when
--   there is no work in the ring.
-- ReforgedStopPathing {}: the selected engineers and commanders not on patrol or attack-move stop their walk (the
--   navigator's AbortMove: one walking to a build site builds from where it stands once the site is in reach), and the
--   engineers assisting them are told to assist them again (they look again from where they are). Once per sender per
--   6 beats; the sender is told how many were stopped, or why none.
-- ReforgedClearOrders { Ids = { entity ids } or none }: the orders of those units (none given: the selection) cleared.
-- ReforgedDiveNow { Ids = { entity ids } or none }: those units (none given: the selection) that are submarines dive or
-- surface at once and keep their orders (the engine's IssueDiveNow).
-- ReforgedNote { ... }: nothing at all. It puts an interface's message with its data in the game's orders, where every
--   player's interface and every replay sees it.
do
    local function Number(v) return type(v) == 'number' and v == v and v > -1e6 and v < 1e6 end

    local function Alive(u)
        return type(u) == 'table' and u.BeenDestroyed and not u:BeenDestroyed() and not u.Dead
    end

    local function Owned(units)
        local out = {}
        for _, u in (type(units) == 'table' and units or {}) do
            if Alive(u) and IsUnit(u) and OkayToMessWithArmy(u:GetArmy()) then
                table.insert(out, u)
            end
        end
        return out
    end

    local function UnitOf(id)
        if type(id) ~= 'string' and type(id) ~= 'number' then return nil end
        local u = GetEntityById(id)
        if Alive(u) and IsUnit(u) then return u end
        return nil
    end

    local function IdOf(u) return string.lower(u:GetBlueprint().BlueprintId or '') end

    local function Tell(army, text)
        if army and GetFocusArmy() == army then print(text) end
    end

    -- F-sim-104 ------------------------------------------------------------------------------------------------------
    -- the wreck nearest (x, z) within `r` that names its structure, or nil
    -- ((TODO 214) a unit's wreck lying on a factory's was often the nearer one, and the order did nothing. Now, with a
    -- unit's wreck the nearest, a structure's counts when the place lies on the ground that structure took: not one beside
    -- it that nobody pointed at. The builder reclaims the unit's wreck first, the engine's way with what lies on a site.)
    local function Covers(id, p, x, z)
        local bp = __blueprints[id]
        local ph, fp = bp.Physics or {}, bp.Footprint or {}
        local w = math.max(ph.SkirtSizeX or 0, fp.SizeX or 0, bp.SizeX or 0, 1) / 2 + 0.5
        local h = math.max(ph.SkirtSizeZ or 0, fp.SizeZ or 0, bp.SizeZ or 0, 1) / 2 + 0.5
        return math.abs(p[1] - x) <= w and math.abs(p[3] - z) <= h
    end

    local function WreckAt(x, z, r)
        local near, nearD, nearBuilt = nil, r * r, false   -- the nearest of all, and whether it is a structure's
        local best, bestD = nil, r * r                     -- the nearest structure's with the place on its ground
        for _, e in GetReclaimablesInRect(Rect(x - r, z - r, x + r, z + r)) or {} do
            local id = type(e) == 'table' and e.AssociatedBP
            if id and not e.Dead and (not e.BeenDestroyed or not e:BeenDestroyed()) and IsProp(e) then
                id = string.lower(id)
                local built = __blueprints[id] and EntityCategoryContains(categories.STRUCTURE, id) and true or false
                local p = e:GetPosition()
                local d = (p[1] - x) * (p[1] - x) + (p[3] - z) * (p[3] - z)
                if d <= nearD then near, nearD, nearBuilt = e, d, built end
                if built and d <= bestD and Covers(id, p, x, z) then best, bestD = e, d end
            end
        end
        if nearBuilt then return near end
        return best
    end

    local function RebuildWreck(data, units)
        if type(data) ~= 'table' or type(data.Location) ~= 'table' then return end
        local at = data.Location
        if not (Number(at[1]) and Number(at[3])) then return end
        local list = Owned(units)
        if not list[1] then return end
        local wreck = WreckAt(at[1], at[3], 6)
        if not wreck then return end
        local id = string.lower(wreck.AssociatedBP)
        local bp = __blueprints[id]
        if not bp or not EntityCategoryContains(categories.STRUCTURE, id) then return end
        local builders, helpers = {}, {}
        for _, u in list do
            if u:CanBuild(id) then table.insert(builders, u) else table.insert(helpers, u) end
        end
        if not builders[1] then return end
        local p = wreck:GetPosition()
        local spot = { p[1], GetTerrainHeight(p[1], p[3]), p[3] }
        if data.Clear then IssueClearCommands(list) end
        for _, u in builders do
            IssueBuildMobile({ u }, spot, id, {})
        end
        if helpers[1] then IssueGuard(helpers, spot) end
    end

    -- F-sim-102 ------------------------------------------------------------------------------------------------------
    local function StationsUpgrade(data, units)
        if type(data) ~= 'table' then return end
        local target = data.Target
        if target ~= 'xrb0204' and target ~= 'xrb0304' then return end
        local fresh, tech1, tech2 = {}, {}, {}
        for _, u in Owned(units) do
            local id = IdOf(u)
            if id == 'xrb0104' then
                table.insert(tech1, u)
                if not u:IsUnitState('Upgrading') then table.insert(fresh, u) end
            elseif id == 'xrb0204' then
                table.insert(tech2, u)
            end
        end
        if fresh[1] then
            IssueClearCommands(fresh)
            IssueUpgrade(fresh, 'xrb0204')
        end
        if target == 'xrb0304' then
            if tech1[1] then IssueUpgrade(tech1, 'xrb0304') end
            if tech2[1] then
                if data.ClearTech2 then IssueClearCommands(tech2) end
                IssueUpgrade(tech2, 'xrb0304')
            end
        end
    end

    -- F-sim-103 ------------------------------------------------------------------------------------------------------
    local function FactoryLoop(data, units)
        local target = type(data) == 'table' and UnitOf(data.Target)
        if not target then return end
        local army = target:GetArmy()
        for _, f in Owned(units) do
            if f ~= target and f:GetArmy() == army and EntityCategoryContains(categories.FACTORY, f) then
                local u, steps = target, 0
                while u and steps < 256 do
                    u = u:GetGuardedUnit()
                    steps = steps + 1
                    if u == f then
                        IssueClearCommands({ target })
                        return
                    end
                end
            end
        end
    end

    -- F-sim-105 ------------------------------------------------------------------------------------------------------
    local function LeadAssist(data, units)
        local leader = type(data) == 'table' and UnitOf(data.Leader)
        if not leader or not OkayToMessWithArmy(leader:GetArmy()) then return end
        local list = {}
        for _, u in Owned(units) do
            if u ~= leader and not EntityCategoryContains(categories.COMMAND, u) then table.insert(list, u) end
        end
        if not list[1] then return end
        if data.Clear then IssueClearCommands(list) end
        IssueGuard(list, leader)
    end

    -- F-sim-106 ------------------------------------------------------------------------------------------------------
    local Roaming = { [16] = true, [18] = true, [35] = true, [36] = true }   -- Patrol, FormPatrol, AggressiveMove, Form..
    local function Roams(u)
        if u:IsUnitState('Patrolling') then return true end
        local first = (u:GetCommandQueue() or {})[1]
        return first and Roaming[first.commandType] or false
    end
    local lastStop = {}
    local function StopPathing(data, units)
        local sender = GetCurrentCommandSource()
        local now = GetGameTick()
        if sender and lastStop[sender] and now - lastStop[sender] < 6 then
            Tell(sender, "Unable to interrupt path finding")
            return
        end
        if sender then lastStop[sender] = now end
        local stopped, roaming = {}, 0
        for _, u in Owned(units) do
            if EntityCategoryContains((categories.ENGINEER + categories.COMMAND) * categories.MOBILE, u) then
                if Roams(u) then roaming = roaming + 1 else table.insert(stopped, u) end
            end
        end
        if not stopped[1] then
            Tell(sender, roaming > 0 and "Unable to interrupt path finding of units on patrol or attack move"
                or "Unable to interrupt path finding")
            return
        end
        for _, u in stopped do
            local nav = u:GetNavigator()
            if nav then nav:AbortMove() end
            for _, g in u:GetGuards() or {} do
                if Alive(g) and OkayToMessWithArmy(g:GetArmy()) and EntityCategoryContains(categories.ENGINEER, g) then
                    IssueClearCommands({ g })
                    IssueGuard({ g }, u)
                end
            end
        end
        Tell(sender, "Interrupted pathfinding for " .. table.getn(stopped) .. " unit(s)")
    end

    -- PR-133 ---------------------------------------------------------------------------------------------------------
    local function AreaAssist(data, units)
        local list = Owned(units)
        local sender = GetCurrentCommandSource()
        local helpers, work = import('/moho64ui/reforged/areaassist_sim.lua').Apply(list, data)
        if work == 0 and list[1] then
            Tell(sender, "Nothing to assist or repair within that ring")
        end
    end

    -- F-sim-107 ------------------------------------------------------------------------------------------------------
    local function ClearOrders(data, units)
        local list = units
        if type(data) == 'table' and type(data.Ids) == 'table' then
            list = {}
            for _, id in data.Ids do
                local u = UnitOf(id)
                if u then table.insert(list, u) end
            end
        end
        list = Owned(list)
        if list[1] then IssueClearCommands(list) end
    end

    -- rules1 (players' report 15.12 no. 25) ---------------------------------------------------------------------------
    -- ReforgedDiveNow { Ids }: the submarines dive (or surface) at once and keep their orders; a Dive order that sits
    -- behind a Move in the queue waited for the move's end in the game (the interface's Dive button, our hook of
    -- /lua/ui/game/orders.lua, sends this instead of that queued order when Shift is not held).
    local function DiveNow(data, units)
        local list = units
        if type(data) == 'table' and type(data.Ids) == 'table' then
            list = {}
            for _, id in data.Ids do
                local u = UnitOf(id)
                if u then table.insert(list, u) end
            end
        end
        list = Owned(list)
        if list[1] and IssueDiveNow then IssueDiveNow(list) end
    end

    local Orders = {
        ReforgedRebuildWreck = RebuildWreck,
        ReforgedStationsUpgrade = StationsUpgrade,
        ReforgedFactoryLoop = FactoryLoop,
        ReforgedLeadAssist = LeadAssist,
        ReforgedStopPathing = StopPathing,
        ReforgedClearOrders = ClearOrders,
        ReforgedAreaAssist = AreaAssist,
        ReforgedDiveNow = DiveNow,
        ReforgedNote = function() end,   -- F-sim-109
    }
    local DoCallbackBeforeOrders = DoCallback
    function DoCallback(name, data, units)
        local fn = Orders[name]
        if fn then return fn(data, units) end
        return DoCallbackBeforeOrders(name, data, units)
    end
end
