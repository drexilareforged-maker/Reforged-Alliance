-- Reforged's orders spread over a selection, the simulation's half (ours, 2026-12-11; built
-- only from the clean-room notes sim-p1.md F-sim-015 to F-sim-017 and ui-p1.md F-ui-010 and
-- F-ui-011). The interface's half is /moho64ui/reforged/distribute.lua; the orders come through our hook of
-- /lua/SimCallbacks.lua, each with the selected units:
--   ReforgedDistributeOrders    { Source = entity id, Clear = bool }   the source's queue spread over the selection
--   ReforgedCopyOrders          { Source = entity id, Clear = bool }   the source's queue given whole to the selection
--   ReforgedDistributeAssisters { }                                    the selection's shields, stealth fields and
--                                                                       scouts spread as guards over the rest of it
-- The source must be a live unit of the sender's army. Structures that are factories are never a source or a receiver
-- (they take other kinds of orders); a mobile factory (a Fatboy) takes part as any unit.
--
-- How a queue is spread (Distribute):
--   1. the source's queue is cut into runs of one order kind; inside a run, an order on a unit already named earlier in
--      that run is dropped;
--   2. the receivers are sorted by their distance to the first order that has a place (x and z above 0; a unit
--      target's place is that unit's), nearest first (then by entity id: the same order on every machine);
--   3. with Clear, the receivers' queues are emptied;
--   4. a run of transport loads (the last one): the receivers that are not aircraft and not transports are loaded into
--      the run's transports, shared out in turn by their size; the orders up to that run are dropped, the rest are
--      spread over the loaded units only;
--   5. each run by its kind (Kinds below): in batches; in batches with every target backed up (attack, repair,
--      capture); one by one with up to 3 or 1 orders each (patrol; missiles, teleport, unload); builds (mobile build);
--      the other kinds are not spread.
--   An attack on an intelligence blip is given again only while the army may see it: a structure it has ever seen, or
--   anything it sees now by sight, radar, sonar or omni. A reclaim of something gone is dropped.
-- Everything here depends only on the order's data and the simulation's state, so every player's game and every
-- replay does the same.

local CT = {
    Move = 2, FormMove = 4, BuildMobile = 8, Attack = 10, FormAttack = 11, Nuke = 12, Tactical = 13, Teleport = 14,
    Guard = 15, Patrol = 16, FormPatrol = 18, Reclaim = 19, Repair = 20, Capture = 21, TransportLoadUnits = 22,
    TransportUnloadUnits = 24, AssistCommander = 29, Sacrifice = 32, AggressiveMove = 35, FormAggressiveMove = 36,
}

-- each kind: how it is spread ('batch', 'redundant', 'one' with its most orders a unit, 'build', 'load'); a kind not
-- here is not spread
Kinds = {
    [CT.Move] = { how = 'batch' }, [CT.FormMove] = { how = 'batch' },
    [CT.Attack] = { how = 'redundant' }, [CT.FormAttack] = { how = 'redundant' },
    [CT.Repair] = { how = 'redundant' }, [CT.Capture] = { how = 'redundant' },
    [CT.Guard] = { how = 'batch' }, [CT.AssistCommander] = { how = 'batch' },
    [CT.Reclaim] = { how = 'batch' }, [CT.Sacrifice] = { how = 'batch' },
    [CT.AggressiveMove] = { how = 'batch' }, [CT.FormAggressiveMove] = { how = 'batch' },
    [CT.Patrol] = { how = 'one', most = 3 }, [CT.FormPatrol] = { how = 'one', most = 3 },
    [CT.Nuke] = { how = 'one', most = 1 }, [CT.Tactical] = { how = 'one', most = 1 },
    [CT.Teleport] = { how = 'one', most = 1 }, [CT.TransportUnloadUnits] = { how = 'one', most = 1 },
    [CT.BuildMobile] = { how = 'build' },
    [CT.TransportLoadUnits] = { how = 'load' },
}
local RedundantMost = 10
local Formation = 'AttackFormation'

local function Cat(name) return rawget(categories, name) end

-- a structure that is a factory: never a source nor a receiver
function IsFactory(unit)
    local f, s = Cat('FACTORY'), Cat('STRUCTURE')
    return f and s and EntityCategoryContains(f * s, unit) or false
end

local function Live(e)
    if not e then return false end
    local ok, gone = pcall(function() return e.BeenDestroyed and e:BeenDestroyed() end)
    return ok and not gone and not e.Dead
end

-- n things cut into `parts` consecutive runs of near-equal size, the larger first: the sizes
function Runs(n, parts)
    local sizes = {}
    if parts <= 0 then return sizes end
    local base = math.floor(n / parts)
    local extra = n - base * parts
    for i = 1, parts do sizes[i] = base + (i <= extra and 1 or 0) end
    return sizes
end

-- the list cut by Runs: { { first, last }, ... } (an empty run has last < first)
local function Spans(n, parts)
    local out, at = {}, 1
    for i, size in Runs(n, parts) do
        out[i] = { at, at + size - 1 }
        at = at + size
    end
    return out
end

-- A queue entry read once: kind, its target (an entity, a blip, or nil), its place, blueprint
local function Read(entry)
    local e = { kind = entry.commandType, bp = entry.blueprintId }
    if entry.targetId and entry.targetId ~= '' then
        e.targetId = entry.targetId
        e.target = GetEntityById(entry.targetId)
    end
    if entry.x and (entry.x ~= 0 or entry.z ~= 0) then
        e.pos = { entry.x, entry.y, entry.z }
    elseif e.target and Live(e.target) then
        local ok, p = pcall(function() return e.target:GetPosition() end)
        if ok and p then e.pos = { p[1], p[2], p[3] } end
    end
    return e
end

-- The source's queue as runs of one kind, repeated unit targets left out within a run
function Groups(queue)
    local groups = {}
    local current, seen = nil, nil
    for _, entry in queue or {} do
        local e = Read(entry)
        if not current or current.kind ~= e.kind then
            current = { kind = e.kind, orders = {} }
            seen = {}
            table.insert(groups, current)
        end
        if e.targetId and seen[e.targetId] then
            -- (the same unit twice in a run: once is enough)
        else
            if e.targetId then seen[e.targetId] = true end
            table.insert(current.orders, e)
        end
    end
    return groups
end

-- May the army attack this blip now: a structure it has ever seen, or anything it sees now by any means
local function MayAttackBlip(blip, army)
    local ok, may = pcall(function()
        if blip:IsSeenNow(army) or blip:IsOnRadar(army) or blip:IsOnSonar(army) or blip:IsOnOmni(army) then return true end
        if blip:IsSeenEver(army) then
            local source = blip:GetSource()
            local s = Cat('STRUCTURE')
            return source and s and EntityCategoryContains(s, source) or false
        end
        return false
    end)
    return ok and may or false
end

-- One order given to units (appended). False when it is not given (a target gone, an attack the army may not see).
local function Give(units, e, army)
    local k = e.kind
    local target = e.targetId and e.target or nil
    if e.targetId and not Live(target) then return false end
    if target and (k == CT.Attack or k == CT.FormAttack) and IsBlip and IsBlip(target) and not MayAttackBlip(target, army) then
        return false
    end
    local at = target or e.pos
    if not at then return false end
    local ok = pcall(function()
        if k == CT.Move then IssueMove(units, e.pos)
        elseif k == CT.FormMove then IssueFormMove(units, e.pos, Formation, 0)
        elseif k == CT.Attack or k == CT.FormAttack then IssueAttack(units, at)
        elseif k == CT.Repair then IssueRepair(units, target)
        elseif k == CT.Capture then IssueCapture(units, target)
        elseif k == CT.Guard or k == CT.AssistCommander then IssueGuard(units, target)
        elseif k == CT.Reclaim then IssueReclaim(units, target)
        elseif k == CT.Sacrifice then IssueSacrifice(units, target)
        elseif k == CT.AggressiveMove then IssueAggressiveMove(units, e.pos)
        elseif k == CT.FormAggressiveMove then IssueFormAggressiveMove(units, e.pos, Formation, 0)
        elseif k == CT.Patrol or k == CT.FormPatrol then IssuePatrol(units, e.pos)
        elseif k == CT.Nuke then IssueNuke(units, at)
        elseif k == CT.Tactical then IssueTactical(units, at)
        elseif k == CT.Teleport then IssueTeleport(units, e.pos)
        elseif k == CT.TransportUnloadUnits then IssueTransportUnload(units, e.pos)
        elseif k == CT.BuildMobile then IssueBuildAllMobile(units, e.pos, e.bp, {})
        else error('not spread') end
    end)
    return ok
end

-- The spreading of one run over the units (sorted): how many orders went out
local function Spread(units, group, army)
    local n, orders = table.getn(units), group.orders
    local m = table.getn(orders)
    if n == 0 or m == 0 then return 0 end
    local how = Kinds[group.kind] and Kinds[group.kind].how
    local given = 0
    local function give(list, e) if Give(list, e, army) then given = given + 1 end end
    if how == 'batch' or (how == 'build' and m ~= n) then
        if m >= n then
            for k, span in Spans(m, n) do
                for i = span[1], span[2] do give({ units[k] }, orders[i]) end
            end
        else
            for k, span in Spans(n, m) do
                local run = {}
                for i = span[1], span[2] do table.insert(run, units[i]) end
                if run[1] then give(run, orders[k]) end
            end
        end
    elseif how == 'build' then
        for k = 1, n do give({ units[k] }, orders[k]) end
    elseif how == 'redundant' then
        -- every target gets its group first (run k, from 0, starts at order k + 1), then the others as back-ups, forward
        -- from it for an odd run and backward for an even one, round the list, up to RedundantMost
        local most = math.min(m, RedundantMost)
        for k, span in Spans(n, m) do
            local run = {}
            for i = span[1], span[2] do table.insert(run, units[i]) end
            if run[1] then
                local index = k - 1
                local step = math.mod(index, 2) == 1 and 1 or -1
                local at = math.mod(index, m)
                for _ = 1, most do
                    give(run, orders[at + 1])
                    at = math.mod(at + step + m, m)
                end
            end
        end
    elseif how == 'one' then
        local most = math.min(m, Kinds[group.kind].most or 1)
        local cursor = 0
        for k = 1, n do
            for _ = 1, most do
                give({ units[k] }, orders[math.mod(cursor, m) + 1])
                cursor = cursor + 1
            end
        end
    end
    return given
end

-- The receivers sorted by distance to `place` (then by entity id)
local function Sorted(units, place)
    local list = {}
    for _, u in units do
        local p = u:GetPosition()
        local d = place and ((p[1] - place[1]) * (p[1] - place[1]) + (p[3] - place[3]) * (p[3] - place[3])) or 0
        table.insert(list, { u = u, d = d, id = tonumber(u:GetEntityId()) or 0 })
    end
    table.sort(list, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.id < b.id
    end)
    local out = {}
    for i, x in list do out[i] = x.u end
    return out
end

-- the transport loads: the land units shared out over the transports by size, in turn; the units given a seat
-- `fresh` (2026-12-27, TODO 184, a player: "the command is issued to only one transport ... the others remain where they are"): the
-- transports' own halves of the old loads are cleared too. Without it each transport went on waiting for the load order it had
-- shared with the units, whose half was gone, and never took the new one: nobody boarded. The interface asks for it (data.Fresh),
-- so an order recorded before does in a replay or a saved game what it did then.
local function Load(units, group, fresh)
    local transports = {}
    for _, e in group.orders do
        if e.target and Live(e.target) and e.target.GetArmy and EntityCategoryContains(Cat('TRANSPORTATION') or categories.ALLUNITS, e.target) then
            table.insert(transports, e.target)
        end
    end
    if not transports[1] then return {} end
    if fresh then IssueClearCommands(transports) end
    local air, carrier = Cat('AIR'), Cat('TRANSPORTATION')
    local riders = {}
    for _, u in units do
        if fresh and u:IsUnitState('Attached') then
            -- (aboard already)
        elseif not ((air and EntityCategoryContains(air, u)) or (carrier and EntityCategoryContains(carrier, u))) then
            table.insert(riders, u)
        end
    end
    local share = {}
    for i = 1, table.getn(transports) do share[i] = { load = 0, units = {} } end
    for _, u in riders do
        -- (the transport with the least load so far takes the next unit, its load counted by the unit's size class)
        local bp = u:GetBlueprint()
        local size = bp and bp.Transport and bp.Transport.TransportClass or 1
        if size == 3 then size = 4 end
        local best = 1
        for i = 2, table.getn(share) do
            if share[i].load < share[best].load then best = i end
        end
        share[best].load = share[best].load + size
        table.insert(share[best].units, u)
    end
    local seated = {}
    for i, s in share do
        if s.units[1] then
            local ok = pcall(IssueTransportLoad, s.units, transports[i])
            if ok then
                for _, u in s.units do table.insert(seated, u) end
            end
        end
    end
    return seated
end

local function Say(army, text)
    if army and GetFocusArmy() == army then print(text) end
end

local function Receivers(units, except)
    local out = {}
    for _, u in units or {} do
        if u ~= except and not IsFactory(u) then table.insert(out, u) end
    end
    return out
end

-- The source unit of an order: a live unit of the sender's army, not a factory
local function SourceOf(data)
    local id = type(data) == 'table' and data.Source
    if type(id) ~= 'string' and type(id) ~= 'number' then return nil end
    local u = GetUnitById(tostring(id))
    if not u or not Live(u) or IsFactory(u) then return nil end
    if not OkayToMessWithArmy(u:GetArmy()) then return nil end
    return u
end

-- Spread a queue (its runs, Groups) over the units; the count of orders given out
function SpreadQueue(units, groups, clear, army, fresh)
    local place = nil
    for _, g in groups do
        for _, e in g.orders do
            if e.pos and e.pos[1] > 0 and e.pos[3] > 0 then place = e.pos break end
        end
        if place then break end
    end
    units = Sorted(units, place)
    if clear then IssueClearCommands(units) end
    -- a run of transport loads: the last one; the orders up to it dropped, the rest for the units given a seat
    local lastLoad = nil
    for i, g in groups do
        if g.kind == CT.TransportLoadUnits then lastLoad = i end
    end
    local first = 1
    if lastLoad then
        units = Load(units, groups[lastLoad], fresh)
        first = lastLoad + 1
    end
    local given = 0
    for i = first, table.getn(groups) do
        local g = groups[i]
        if Kinds[g.kind] and Kinds[g.kind].how ~= 'load' then given = given + Spread(units, g, army) end
    end
    return given, lastLoad ~= nil
end

-- (data.Fresh, TODO 184) The transports of every unit's own loads join the source's last run of them: the units a full transport left
-- out have it no longer on their list, and the source may be one of those.
local function JoinLoads(groups, receivers)
    local last = nil
    for _, g in groups do
        if g.kind == CT.TransportLoadUnits then last = g end
    end
    if not last then return end
    local have = {}
    for _, e in last.orders do
        if e.targetId then have[e.targetId] = true end
    end
    for _, u in receivers do
        for _, entry in u:GetCommandQueue() or {} do
            if entry.commandType == CT.TransportLoadUnits and entry.targetId and entry.targetId ~= '' and not have[entry.targetId] then
                have[entry.targetId] = true
                table.insert(last.orders, Read(entry))
            end
        end
    end
end

-- ReforgedDistributeOrders
function Distribute(units, data)
    local source = SourceOf(data)
    local army = source and source:GetArmy() or (units[1] and units[1]:GetArmy())
    local receivers = Receivers(units)
    if not source or not receivers[1] then
        Say(army, "No orders to distribute")
        return 0
    end
    local groups = Groups(source:GetCommandQueue())
    local spread = 0
    for _, g in groups do
        if Kinds[g.kind] then spread = spread + table.getn(g.orders) end
    end
    if spread == 0 then
        Say(army, "No orders to distribute")
        return 0
    end
    if data.Fresh then JoinLoads(groups, receivers) end
    local given = SpreadQueue(receivers, groups, data.Clear ~= false, army, data.Fresh)
    Say(army, "Distributed " .. given .. " orders")
    return given
end

-- ReforgedCopyOrders: every order of the source to every receiver, in order (not the source itself)
function Copy(units, data)
    local source = SourceOf(data)
    local army = source and source:GetArmy() or (units[1] and units[1]:GetArmy())
    local receivers = Receivers(units, source)
    if not source or not receivers[1] then
        Say(army, "Can not copy orders")
        return 0
    end
    local groups = Groups(source:GetCommandQueue())
    if data.Clear then IssueClearCommands(receivers) end
    local given = 0
    for _, g in groups do
        local kind = Kinds[g.kind]
        if kind and kind.how ~= 'load' then
            for _, e in g.orders do
                if Give(receivers, e, army) then given = given + 1 end
            end
        end
    end
    Say(army, "Copied " .. given .. " orders")
    return given
end

-- The selection's assisters: scouts, and unarmed mobile shields and stealth fields (not transports); never dummy,
-- insignificant or unselectable units. Shared with the interface (/moho64ui/reforged/distribute.lua).
function AssisterCategory()
    local function c(name) return Cat(name) end
    local armed = nil
    for _, name in { 'DIRECTFIRE', 'INDIRECTFIRE', 'ANTIAIR', 'ANTINAVY', 'GROUNDATTACK', 'BOMBER', 'STRATEGICBOMBER', 'TRANSPORTATION' } do
        local x = c(name)
        if x then armed = armed and (armed + x) or x end
    end
    local support = nil
    for _, name in { 'SHIELD', 'OVERLAYCOUNTERINTEL' } do
        local x = c(name)
        if x then support = support and (support + x) or x end
    end
    local out = nil
    if support and c('MOBILE') then
        out = c('MOBILE') * support
        if armed then out = out - armed end
    end
    if c('SCOUT') then out = out and (out + c('SCOUT')) or c('SCOUT') end
    if not out then return nil end
    for _, name in { 'DUMMYUNIT', 'INSIGNIFICANTUNIT', 'UNSELECTABLE' } do
        local x = c(name)
        if x then out = out - x end
    end
    return out
end

-- ReforgedDistributeAssisters: the first assister guards every target; that queue spread over all of them
function Assisters(units, data)
    local cat = AssisterCategory()
    local army = units[1] and units[1]:GetArmy()
    if not cat then return 0 end
    local assisters, targets = {}, {}
    for _, u in units do
        if EntityCategoryContains(cat, u) then
            table.insert(assisters, u)
        elseif not IsFactory(u) then
            local free = true
            pcall(function()
                if u:IsUnitState('Attached') then free = false end
                local parent = u:GetParent()
                if parent and parent ~= u then free = false end
            end)
            local unselectable = Cat('UNSELECTABLE')
            if unselectable and EntityCategoryContains(unselectable, u) then free = false end
            if free then table.insert(targets, u) end
        end
    end
    if not assisters[1] or not targets[1] then return 0 end
    local group = { kind = CT.Guard, orders = {} }
    for _, t in targets do
        local p = t:GetPosition()
        table.insert(group.orders, { kind = CT.Guard, target = t, targetId = t:GetEntityId(), pos = { p[1], p[2], p[3] } })
    end
    local given = SpreadQueue(assisters, { group }, true, army)
    Say(army, table.getn(assisters) .. " assisters assisting " .. table.getn(targets) .. " units")
    return given
end
