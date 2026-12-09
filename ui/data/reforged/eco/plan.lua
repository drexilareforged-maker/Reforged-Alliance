-- Reforged AI, the economy: the plan follower (ours, 2026-12-04; requested: make the in-game AI carry out the economy
-- calculator's best opening exactly, and debug execution until the game matches the calculator). Behind the flag
-- st.L.eco_plan (off by default; meant with m28eco and eco_e1c on, eco_e1d off). With the flag off eco/eco.lua does
-- not call this module and st.eco.plan is nil.
--
-- The plan (eco/plan_data.lua, made by tools/eco_calc/plan.js: the calculator's factories-first opening, k = 6, for a
-- seat: faction and start) lists every build to 8:00 with its builder, blueprint, place and time, each builder's
-- actions in order, and each factory's units in order. A seat is ours when our faction is its faction and our start
-- and an enemy's start are within kSeatTol of its two; with no seat nothing changes.
--
-- While it runs (to the plan's end, 8:00) a thread of its own looks every tick:
--   * builders by identity: the commander; engineer n = the unit the plan's factory makes for queue place k (the
--     plan numbers them in the order they come out); factory f = the unit plan build i made. Each builder takes its
--     actions in order, each at its time or later (never earlier), the next once the last is over: a build when its
--     structure stands (or failed), a help (resume) when its structure stands, an assist when the next action is due;
--   * places: the plan's, snapped to the build grid; refused or not buildable, the nearest buildable place within
--     kNearR that covers no resource point and no place of a later build of the plan (an extractor or a hydro: its
--     own point only). An order that comes to nothing (the builder idle kRefuseIdle ticks with nothing begun) is
--     given again kRetries times, then the build is passed over;
--   * factories: kept one unit ahead in their queue, the plan's units in its order, each not before its time; an idle
--     factory asked by ai.lua (WantEngineer) gets the plan's next unit (its blueprint left on the factory);
--   * energy: the calculator's rule (eco_calc/plan.js energyManager): the store under kSaveLow and production under
--     what is asked (3 s average): every factory and every builder whose last given action is not on power paused
--     until the store is over kSaveHigh;
--   * an engineer that safety takes (a run, or a gang's reclaim) is left to it, its action given again after.
-- While it runs eco/eco.lua leaves out the stall manager, the script, the opening, upgrades, factories and the board;
-- the commander is held from ai.lua's own code (the opening's Hold) and handed over at the end (HandOver), as are the
-- engineers (one with its building begun keeps it as a board job 'plan:<i>' the board finishes as an orphan) and the
-- pauses (all lifted). Every build's start and finish, every factory unit's, each engineer's coming out, refusals,
-- moved places and pauses are logged ('PLAN ...' lines) beside the plan's times, and a minute line holds the game's
-- counts against the plan's (tools/eco_calc/plan_compare.py reads them). Ten errors: the plan hands over.
-- Round 12, P1 (2026-12-04, the plan archive/ai-plans/round-12-plan.md), only with st.L.eco_plan10 (and
-- eco_plan): the plan is eco/plan_data10.lua's (the calculator's plan to 10:00, handed over at its end, 10:00) and
-- its builders' actions include reclaim jobs ('reclaim' j: reclaims[j], the props in order, each by its place and
-- mass): the props found at their places (kPropFind) are ordered reclaimed in order (IssueReclaim), the job over once
-- they are gone or the builder stands idle with none left it can take; a reclaimer is never paused for energy. Each
-- prop's begin and end and each job's mass are logged ('PLAN ... r<j> ...' lines) beside the plan's, and a minute
-- line of reclaim. Without eco_plan10 nothing of this runs: the 8:00 plan as before.
-- Round 13 (2026-12-04, both flags): the plan hands over early when it is off course (OffCourse: its engineers lost
-- in numbers, or its builds far behind), to the E1c board that copes with losses ('PLAN ... off course' line).
-- Round 14: a lost engineer's jobs go to the nearest free builder (Assign; one with jobs of its own only within
-- kHandR), and until kReplaceUntil a new engineer (a spare builder) is ordered from the factory with the fewest on
-- order; at each whole minute from 2:00 to 8:00 the plan hands over when the engineers standing are under 80% of its own.
-- State: st.eco.plan = { active, done, seat, builds, facs, engs, acu, builders, saving, n, rjobs, ... }.
-- Lua 5.0 (the game's): table.getn, math.mod; deterministic (lists in order, no pairs over units); module fields, not
-- locals, for the numbers (the upvalue limit).

-- ---------------------------------------------------------------------------------------------------------------
-- the numbers

kSeatTol = 12               -- our start (and an enemy's) within this of the plan's
kOrderGrace = 4             -- ticks after an order before an idle builder counts as refused ...
kRefuseIdle = 6             -- ... idle this many ticks with nothing begun: the order came to nothing
kRetries = 3                -- a build refused this often is passed over
kRepairs = 6                -- a builder that stopped on its part-built building is sent back this often
kWaitMax = 600              -- an action waiting for its target (a structure not begun, a builder not out) this long
kNearR = 12                 -- another place for a building within this of the plan's
kPointGap = 1               -- (a building keeps this clear of resource points, beyond its half size; ...
kPointGapBig = 4            -- ... one of kBigSize or more, this: a point's builder stands up to 4 from it)
kBigSize = 6
kSaveLow = 0.02             -- the energy rule, an emergency beside the plan's own pauses: save under this share of
kSaveHigh = 0.10            -- the store until over this one (the calculator's rule: 0.10 and 0.25)
kPreNear = 4                -- a builder setting off for a structure it will help stops this far short of its place
kOutMax = 30                -- a new engineer waits for its roll-out (its factory's next unit) this long at most
kAskTicks = 30              -- (what is asked: the average of this many ticks)
kEnergyEvery = 5            -- the energy rule looked at this often (ticks; the calculator's decisions)
kLookEvery = 5              -- a structure not found by its builder's focus looked for round its place this often
kFindR = 2.5                -- (the builder's focus within this of its place; ...
kOnPlace = 0.8              -- ... a structure found round its place: on it, within this)
kHandPrio = 50              -- the board job a builder keeps at the hand-over: its priority
kMaxErrors = 10
kMinute = 600
kWalkLog = 50               -- the builders on their way logged this often (ticks; 0: not)
kPropFind = 0.6             -- (round 12) a planned prop: ours within this of its place (x and z)
kReclaimRedo = 4            -- a reclaimer idle with props left is given them again this often
kPropLog = true             -- each prop's begin and end logged
kGroupR = 6                 -- a tree group's trees looked for this far round its place when it broke up ...
kGroupShare = 0.8           -- ... when what stands at its place holds under this share of its mass ...
kGroupFill = 0.95           -- ... until this share of its mass is taken
kReclaimSlack = 100         -- a reclaim job ends this long after its plan's length (ticks), props left or not
kOffEvery = 10              -- (round 13) off course looked at this often (ticks): the plan hands over early when ...
kOffLostN = 3               -- ... this many of its engineers are lost (replaced or not) ...
kOffLostShare = 0.3         -- ... and they are this share of those out, or ...
kOffLate = 600              -- ... builds not begun this long after their start (ticks) ...
kOffLateN = 8               -- ... number this many
kCheckLast = 4800           -- (round 14) the checkpoint: at each whole minute to this tick, the engineers standing ...
kCheckShare = 0.8           -- ... under this share of the plan's at that minute: the plan hands over (seed 777: 86% or more)
kCheckMin = 4               -- (not while the plan has fewer engineers than this)
kCheckGap = 3               -- (2026-12-05: nor while ours are fewer than the plan's by less than this: p1rr-777-B, 7 of
                            -- the plan's 9 at 3:00 with none lost, its engineers 13 s late, handed over)
kSpareAhead = 200           -- a builder whose own next action is due within this (ticks) takes no lost builder's job
kHandR = 60                 -- ... nor one farther than this from it (a spare builder: any)
kRebuildEvery = 10          -- (2026-12-05) after an early hand-over the engineers counted against the plan this often
kRebuildSoft = 0.6          -- ... and every other unit an engineer while under this share of the plan's count
kSweepEvery = 5             -- (2026-12-05, st.L.planSweep) the commander, on its way to a build or waiting for its next
kSweepR = 9                 -- action, reclaims the props within this of it (its reach is 10) ...
kSweepMin = 5               -- ... of this mass or more (the tree groups of 6 and the rocks), ...
kSweepItems = 4             -- ... this many at a time, ...
kSweepNear = 4              -- ... not within this of the build it goes to (it begins it there), ...
kSweepStore = 0.8           -- ... nor over this share of the mass store, ...
kSweepEnemyR = 40           -- ... nor with enemy fighting units this near
kReplaceUntil = 3600        -- a lost engineer is replaced by a new one (a spare) until this tick (6:00): the raids that
                            -- break the plan come early, and later losses are a small share (seed 777 A: from 5:39)

kFactions = { 'uef', 'aeon', 'cybran', 'seraphim' }
kLabel = { mex = 'mex', hydro = 'power', power = 'power', landFactory = 'factory', airFactory = 'factory' }
kHold = { mex = 300, hydro = 900, power = 400, landFactory = 900, airFactory = 900 }
kPowerKind = { power = true, hydro = true }
kPointKind = { mex = true, hydro = true }

-- ---------------------------------------------------------------------------------------------------------------
-- small helpers

local function Tm(tick)
    if not tick then return '-' end
    return string.format('%d:%02d.%d', math.floor(tick / 600), math.mod(math.floor(tick / 10), 60), math.mod(tick, 10))
end

local function Say(st, A, text)
    if A and type(A.Log) == 'function' then
        A.Log(st, 'plan', text)
    else
        LOG('Reforged eco plan army ' .. tostring(st.index) .. ': ' .. text)
    end
end

local function Id(u)
    if not u then return 0 end
    local ok, v = pcall(function() return u:GetEntityId() end)
    return (ok and tonumber(v)) or 0
end

local Loaded = {}
local function Mod(name)
    local m = Loaded[name]
    if m == nil then
        local ok, r = pcall(import, '/moho64ui/reforged/eco/' .. name .. '.lua')
        m = (ok and type(r) == 'table') and r or false
        Loaded[name] = m
    end
    return m or nil
end

local function OpeningCall(fname, a, b, c, d)
    local O = Mod('opening')
    local f = O and rawget(O, fname)
    if type(f) ~= 'function' then return nil end
    local ok, r1, r2 = pcall(f, a, b, c, d)
    if ok then return r1, r2 end
    return nil
end

local function Gone(u)
    return (not u) or u.Dead or u:BeenDestroyed()
end

local function Done(u)
    return u:GetFractionComplete() >= 1
end

-- a footprint's size along x and z, and the building's half size for keeping clear (its skirt)
local function Sizes(bp)
    local b = GetUnitBlueprintByName(bp) or {}
    local f, p = b.Footprint or {}, b.Physics or {}
    local fx, fz = f.SizeX or 1, f.SizeZ or 1
    local s = math.max(p.SkirtSizeX or fx, p.SkirtSizeZ or fz, fx, fz)
    return fx, fz, s
end

-- a place on the build grid: an odd footprint centred on a half, an even one on a whole
local function SnapOne(v, size)
    if math.mod(size, 2) == 1 then return math.floor(v) + 0.5 end
    return math.floor(v + 0.5)
end

local function Snap(bp, x, z)
    local fx, fz = Sizes(bp)
    return SnapOne(x, fx), SnapOne(z, fz)
end

-- ---------------------------------------------------------------------------------------------------------------
-- the seat

local function FactionKey(st)
    local ok, fi = pcall(function() return st.brain:GetFactionIndex() end)
    if ok and type(fi) == 'number' then return kFactions[fi] end
    return nil
end

local function FindSeat(st, A)
    -- (round 12: the plan to 10:00 with reclaim jobs, only with eco_plan10)
    -- (2026-12-05: a test game's st.L.planData names another data module of eco/, as 'plan_data10r')
    local name = (st.L and st.L.eco_plan10) and 'plan_data10' or 'plan_data'
    if st.L and type(st.L.planData) == 'string' and string.find(st.L.planData, '^plan_data[%w_]*$') then name = st.L.planData end
    local D = Mod(name)
    local seats = D and rawget(D, 'Seats')
    if type(seats) ~= 'table' then return nil, 'no plan data (eco/plan_data.lua)' end
    local fk = FactionKey(st)
    for _, s in ipairs(seats) do
        if type(s) == 'table' and s.faction == fk and s.x and A.Dist(s.x, s.z, st.x, st.z) <= kSeatTol then
            for _, e in ipairs(st.enemies or {}) do
                if A.Dist(s.ex, s.ez, e.x, e.z) <= kSeatTol then return s, nil end
            end
        end
    end
    return nil, string.format('no plan for %s at %.0f,%.0f', tostring(fk), st.x or 0, st.z or 0)
end

local function NewState(st, A)
    local P = { active = false, done = false, builds = {}, facs = {}, engs = {}, builders = {}, errors = 0, taken = {},
        saving = false, savingTicks = 0, saveSpells = 0, ask = {}, askN = 0, capE = 4000, paused = {},
        n = { refused = 0, moved = 0, failed = 0, taken = 0, early = 0, extra = 0, lost = 0, dropped = 0, skipped = 0 },
        lastMinute = 0, reclaimed0 = 0, rjobs = {}, propTaken = {},
        r = { begun = 0, done = 0, props = 0, found = 0, missing = 0, gone = 0, got = 0, plan = 0, redo = 0 } }
    local seat, why = FindSeat(st, A)
    if not seat then
        P.why = why
        return P
    end
    P.seat = seat
    P.endTick = (seat.seconds or 480) * 10
    for i, d in ipairs(seat.builds or {}) do
        local x, z = Snap(d.bp, d.x, d.z)
        local _, _, s = Sizes(d.bp)
        P.builds[i] = { i = i, d = d, state = 'wait', x = x, z = z, size = s, tries = 0, bad = {} }
    end
    for j, r in ipairs(seat.reclaims or {}) do P.rjobs[j] = { j = j, d = r, state = 'wait' } end
    for f, q in ipairs(seat.queues or {}) do
        local F = { f = f, name = 'f' .. f, b = P.builds[q.build], items = {}, first = 1 }
        for k, u in ipairs(q.units or {}) do F.items[k] = { k = k, d = u, state = 'wait' } end
        P.facs[f] = F
    end
    P.acu = { name = 'acu', isAcu = true, actions = (seat.actions and seat.actions.acu) or {}, k = 0 }
    table.insert(P.builders, P.acu)
    -- (round 14: each engineer's actions a list of its own, so that a lost builder's can be handed to another)
    P.orphans, P.spareN = {}, 0
    for n, e in ipairs(seat.engineers or {}) do
        local acts = {}
        for j, a in ipairs((seat.actions and seat.actions[n]) or {}) do acts[j] = a end
        local B = { name = 'e' .. n, n = n, d = e, actions = acts, k = 0 }
        P.engs[n] = B
        table.insert(P.builders, B)
    end
    -- (the plan's pauses for energy, by who: replayed at their times)
    P.windows = {}
    for _, w in ipairs(seat.pauses or {}) do
        if type(w.who) == 'string' and w.from then
            P.windows[w.who] = P.windows[w.who] or {}
            table.insert(P.windows[w.who], { from = w.from, to = w.to or 999999 })
        end
    end
    P.active = true
    return P
end

-- ---------------------------------------------------------------------------------------------------------------
-- places

-- a building of the plan's not begun yet whose place (or, ordered, the place it was sent to) a building of size s at
-- (x, z) would cover
local function CoversPlanned(P, self, x, z, s)
    for _, b in ipairs(P.builds) do
        if b ~= self and (b.state == 'wait' or b.state == 'issued') then
            local gap = (s + b.size) / 2
            local px, pz = b.x, b.z
            if b.state == 'issued' and b.ox then px, pz = b.ox, b.oz end
            if math.abs(x - px) < gap and math.abs(z - pz) < gap then return true end
        end
    end
    return false
end

-- the offsets round a place within kNearR, nearest first (ties by dx, then dz), made once
local Offsets
local function OffsetList()
    if Offsets then return Offsets end
    Offsets = {}
    local r = kNearR
    for dx = -r, r do
        for dz = -r, r do
            local d = dx * dx + dz * dz
            if d > 0 and d <= r * r then table.insert(Offsets, { dx = dx, dz = dz, d = d }) end
        end
    end
    table.sort(Offsets, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        if a.dx ~= b.dx then return a.dx < b.dx end
        return a.dz < b.dz
    end)
    return Offsets
end

-- a resource point that a building of size s at (x, z) would cover, or (a big building) stand so near that the
-- builder of that point would stand on its place: the calculator put the second factory on a mass point, it went 4
-- off, and the engineer building that extractor stood in its way 10 s
local function CoversPoint(A, x, z, s)
    local spots = A.Spots and A.Spots()
    if not spots then return false end
    local gap = s / 2 + ((s >= kBigSize) and kPointGapBig or kPointGap)
    for _, list in ipairs({ spots.mass or {}, spots.hydro or {} }) do
        for _, p in ipairs(list) do
            if math.abs(x - p.x) < gap and math.abs(z - p.z) < gap then return true end
        end
    end
    return false
end

local function Buildable(st, A, b, x, z)
    if b.bad[string.format('%.1f:%.1f', x, z)] then return false end
    return st.brain:CanBuildStructureAt(b.d.bp, A.Ground(x, z)) and true or false
end

-- the nearest buildable place to the plan's for a building (its own when it can): x, z, or nil
local function PlaceFor(st, A, P, b)
    if Buildable(st, A, b, b.x, b.z) then return b.x, b.z end
    if kPointKind[b.d.kind] then return nil end
    for _, o in ipairs(OffsetList()) do
        local x, z = b.x + o.dx, b.z + o.dz
        if not CoversPoint(A, x, z, b.size) and not CoversPlanned(P, b, x, z, b.size) and Buildable(st, A, b, x, z) then
            return x, z
        end
    end
    return nil
end

-- ---------------------------------------------------------------------------------------------------------------
-- builds

-- order build b of builder B: 'go', 'wait' (no place now) or 'skip' (passed over)
local function Order(st, A, P, B, b, tick)
    local x, z = PlaceFor(st, A, P, b)
    if not x then
        b.tries = b.tries + 1
        if b.tries >= kRetries or kPointKind[b.d.kind] then
            b.state = 'failed'
            P.n.failed = P.n.failed + 1
            LOG(string.format('PLAN army %d b%d failed %d %s %s by %s: no buildable place at %.1f,%.1f', st.index, b.i, tick, b.d.bp, b.d.kind, B.name, b.x, b.z))
            return 'skip'
        end
        return 'wait'
    end
    local u = B.unit
    if not A.Build(st, u, kLabel[b.d.kind] or 'opening', b.d.bp, x, z, kHold[b.d.kind] or 600) then return 'wait' end
    b.state, b.by, b.ox, b.oz, b.issuedTick = 'issued', B, x, z, tick
    if A.Dist(x, z, b.x, b.z) > 0.1 then
        P.n.moved = P.n.moved + 1
        LOG(string.format('PLAN army %d b%d moved %d %s from %.1f,%.1f to %.1f,%.1f (%.1f)', st.index, b.i, tick, b.d.bp, b.x, b.z, x, z, A.Dist(x, z, b.x, b.z)))
    end
    if not b.orderTick then b.orderTick = tick end
    return 'go'
end

-- builds given: begun (the builder's focus, else our structure of its blueprint at its place), stood, or lost
local function Watch(st, A, P, tick)
    for _, b in ipairs(P.builds) do
        if b.state == 'issued' then
            local u = b.by and b.by.unit
            local fu = (u and not Gone(u)) and u:GetFocusUnit() or nil
            local found
            if fu and not Gone(fu) and fu:GetUnitId() == b.d.bp and not P.taken[Id(fu)] then
                local fx, fz = A.PosOf(fu)
                if A.Dist(fx, fz, b.ox, b.oz) <= kFindR then found = fu end
            end
            -- (else ours of its blueprint standing on its place, not another build's: generators 2 apart were taken
            -- for each other, and one was never built)
            if not found and math.mod(tick, kLookEvery) == 0 then
                for _, s in ipairs(st.brain:GetUnitsAroundPoint(categories.STRUCTURE, A.Ground(b.ox, b.oz), kFindR, 'Ally') or {}) do
                    if not Gone(s) and s:GetArmy() == st.index and s:GetUnitId() == b.d.bp and not P.taken[Id(s)] then
                        local sx, sz = A.PosOf(s)
                        if A.Dist(sx, sz, b.ox, b.oz) <= kOnPlace then found = s break end
                    end
                end
            end
            if found then
                P.taken[Id(found)] = b.i
                b.unit, b.state, b.begunTick = found, 'begun', tick
                local fx, fz = A.PosOf(found)
                LOG(string.format('PLAN army %d b%d begun %d plan %s %s %s by %s at %.1f,%.1f plan %.1f,%.1f order %d plan %d',
                    st.index, b.i, tick, tostring(b.d.start), b.d.bp, b.d.kind, b.by.name, fx, fz, b.d.x, b.d.z, b.orderTick or -1, b.d.t))
            end
        end
        if b.state == 'begun' then
            if Gone(b.unit) then
                b.state = 'failed'
                P.n.lost = P.n.lost + 1
                LOG(string.format('PLAN army %d b%d lost %d %s', st.index, b.i, tick, b.d.bp))
            elseif Done(b.unit) then
                b.state, b.doneTick = 'done', tick
                LOG(string.format('PLAN army %d b%d done %d plan %s %s %s by %s', st.index, b.i, tick, tostring(b.d.done), b.d.bp, b.d.kind, b.by and b.by.name or '?'))
            end
        end
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- factories

local function NextItem(F)
    for k = F.first, table.getn(F.items) do
        if F.items[k].state == 'wait' then return F.items[k] end
    end
    return nil
end

-- a unit the factory has begun: the plan's next of its blueprint that was ordered
local function Product(st, A, P, F, u, tick)
    local id = u:GetUnitId()
    for k = F.first, table.getn(F.items) do
        local it = F.items[k]
        if it.state == 'issued' and it.d.bp == id then
            it.state, it.unit, it.begunTick = 'begun', u, tick
            local who = ''
            if it.d.eng then
                local E = P.engs[it.d.eng]
                if E then E.unit = u who = ' e' .. it.d.eng end
            elseif it.spare then
                -- (round 14: a spare builder for lost builders' jobs)
                P.spareN = P.spareN + 1
                local S = { name = 's' .. P.spareN, spare = true, d = { factory = F.f }, actions = {}, k = 0, unit = u }
                table.insert(P.builders, S)
                who = ' ' .. S.name
            end
            LOG(string.format('PLAN army %d %s.%d begun %d plan %s %s%s', st.index, F.name, k, tick, tostring(it.d.start), id, who))
            return
        end
    end
    P.n.extra = P.n.extra + 1
    LOG(string.format('PLAN army %d %s extra %d %s (not the plan\'s)', st.index, F.name, tick, id))
end

local function FactoryStep(st, A, P, F, tick)
    if not F.unit then
        local b = F.b
        if b and b.unit and (b.state == 'begun' or b.state == 'done') then F.unit = b.unit else return end
    end
    local f = F.unit
    if Gone(f) then
        if not F.lost then
            F.lost = tick
            LOG(string.format('PLAN army %d %s lost %d', st.index, F.name, tick))
        end
        return
    end
    if not Done(f) then return end
    if not F.ready then
        F.ready = tick
        -- (the rally point ai.lua gives a factory the first time it finds it idle, which the plan's factories never
        -- are: their tanks gather where ai.lua's do. The roll-out was measured with and without it: the same)
        if not f.ReforgedRally and st.gx and st.gz then
            f.ReforgedRally = true
            IssueFactoryRallyPoint({ f }, A.Ground(st.gx, st.gz))
        end
    end
    local fu = f:GetFocusUnit()
    if fu and not Gone(fu) and fu ~= F.last and not EntityCategoryContains(categories.STRUCTURE, fu) then
        F.last = fu
        Product(st, A, P, F, fu, tick)
    end
    local pending = 0
    for k = F.first, table.getn(F.items) do
        local it = F.items[k]
        if it.state == 'begun' then
            if Gone(it.unit) then
                it.state = 'lost'
            elseif Done(it.unit) then
                it.state, it.doneTick = 'done', tick
                LOG(string.format('PLAN army %d %s.%d done %d plan %s %s%s', st.index, F.name, k, tick, tostring(it.d.done), it.d.bp, it.d.eng and (' e' .. it.d.eng) or ''))
            else
                pending = pending + 1
            end
        elseif it.state == 'issued' then
            pending = pending + 1
        end
    end
    while F.items[F.first] and (F.items[F.first].state == 'done' or F.items[F.first].state == 'lost') do F.first = F.first + 1 end
    while pending < 2 do
        local it = NextItem(F)
        if not it or tick < it.d.t then break end
        IssueBuildFactory({ f }, it.d.bp, 1)
        it.state, it.issuedTick = 'issued', tick
        pending = pending + 1
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- reclaim jobs (round 12; only eco/plan_data10.lua has them)

local function IsPropObj(p)
    local f = rawget(_G, 'IsProp')
    if f then return f(p) and true or false end
    return type(p.GetUnitId) ~= 'function'
end

local function PropKey(p)
    local ok, v = pcall(function() return p.EntityId or p:GetEntityId() end)
    return ok and tostring(v) or tostring(p)
end

-- a prop's mass left (its script's MaxMassReclaim times what is left of it)
local function PropLeft(p)
    if not p or p:BeenDestroyed() then return 0 end
    local m = p.MaxMassReclaim or p.MassReclaim or 0
    if type(m) ~= 'number' then return 0 end
    local left = p.ReclaimLeft
    if type(left) ~= 'number' then left = 1 end
    return m * left
end

-- the prop of the plan at (x, z): ours not yet taken by another job, the nearest within kPropFind
local function FindProp(P, x, z)
    local get = rawget(_G, 'GetReclaimablesInRect')
    if not get then return nil end
    local best, bd
    for _, p in ipairs(get(x - kPropFind, z - kPropFind, x + kPropFind, z + kPropFind) or {}) do
        if IsPropObj(p) and not p:BeenDestroyed() and not P.propTaken[PropKey(p)] then
            local px, _, pz = p:GetPositionXYZ()
            local d = math.abs(px - x) + math.abs(pz - z)
            if d <= 2 * kPropFind and (not bd or d < bd) then best, bd = p, d end
        end
    end
    return best
end

-- the props within r of (x, z) not taken by a job, nearest first (ties by id): a tree group that broke into single
-- trees (in the plan games most groups near our start had, by our own units: the group's place held one tree of
-- 2 of its 8 mass)
local function NearProps(P, x, z, r)
    local get = rawget(_G, 'GetReclaimablesInRect')
    local out = {}
    if not get then return out end
    for _, p in ipairs(get(x - r, z - r, x + r, z + r) or {}) do
        if IsPropObj(p) and not p:BeenDestroyed() and not P.propTaken[PropKey(p)] then
            local m = PropLeft(p)
            local px, _, pz = p:GetPositionXYZ()
            local d = VDist2(px, pz, x, z)
            if m > 0 and d <= r then table.insert(out, { p = p, m = m, d = d, key = PropKey(p) }) end
        end
    end
    table.sort(out, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.key < b.key
    end)
    return out
end

-- (2026-12-05, st.L.planSweep: M28 has its commander reclaim the items near it as it moves) the commander on its way
-- to build b (b nil: waiting for its next action): the props in its reach reclaimed first, then build b ordered again
-- (true: it was sent). Not with the store nearly full, nor with enemies near, nor at the build's place
local function SweepNo(P, why)
    P.sweepWhy = P.sweepWhy or {}
    P.sweepWhy[why] = (P.sweepWhy[why] or 0) + 1
    return false
end

local function Sweep(st, A, P, B, b, tick)
    if not (st.L and st.L.planSweep) then return false end
    if P.sweepTick and tick - P.sweepTick < kSweepEvery then return false end
    P.sweepTick = tick
    local u = B.unit
    if not u or Gone(u) then return false end
    if u:IsUnitState('Building') or u:IsUnitState('Reclaiming') or u:IsUnitState('Repairing') or u:IsUnitState('Upgrading') then return SweepNo(P, 'state') end
    -- (its orders: the build alone (b), or none (waiting); a sweep's reclaims still queued, or a move on, are left be)
    local ok, q = pcall(u.GetCommandQueue, u)
    local nq = (ok and type(q) == 'table') and table.getn(q) or 99
    if (b and nq > 1) or (not b and nq > 0) then return SweepNo(P, 'queue') end
    if (st.massRatio or 0) > kSweepStore then return SweepNo(P, 'store') end
    local x, z = A.PosOf(u)
    if b and A.Dist(x, z, b.ox or b.x, b.oz or b.z) < kSweepNear then return SweepNo(P, 'near') end
    if (A.EnemyNear(st, x, z, kSweepEnemyR) or 0) > 0 then return SweepNo(P, 'enemy') end
    local list, small = {}, 0
    for _, it in ipairs(NearProps(P, x, z, kSweepR)) do
        if it.m >= kSweepMin then
            table.insert(list, it)
            if table.getn(list) >= kSweepItems then break end
        else
            small = small + 1
        end
    end
    if not list[1] then return SweepNo(P, small > 0 and 'small' or 'none') end
    IssueClearCommands({ u })
    local m = 0
    for _, it in ipairs(list) do
        IssueReclaim({ u }, it.p)
        P.propTaken[it.key] = true
        m = m + it.m
    end
    if b then IssueBuildMobile({ u }, A.Ground(b.ox or b.x, b.oz or b.z), b.d.bp, {}) end
    P.sweep = P.sweep or { n = 0, items = 0, m = 0 }
    P.sweep.n, P.sweep.items, P.sweep.m = P.sweep.n + 1, P.sweep.items + table.getn(list), P.sweep.m + m
    return true
end

-- begin reclaim job a.j of builder B: the props found ordered reclaimed in the plan's order
local function ReclaimBegin(st, A, P, B, a, tick)
    local R = P.rjobs[a.j]
    if not R or R.state ~= 'wait' then return 'skip' end
    -- (2026-12-05, the review: none into their remembered artillery or missile reach outside our cover, P3's
    -- eco/siege.lua InReach; the job's first prop stands for its place)
    local S = st.r15 and Mod('siege')
    local q1 = R.d.props and R.d.props[1]
    if S and q1 and type(rawget(S, 'InReach')) == 'function' then
        local ok, r = pcall(S.InReach, st, q1[1], q1[2])
        if ok and r then
            R.state = 'failed'
            P.r.reach = (P.r.reach or 0) + 1
            LOG(string.format('PLAN army %d r%d refused %d by %s: in their artillery or missile reach', st.index, R.j, tick, B.name))
            return 'skip'
        end
    end
    local u = B.unit
    local list, mass = {}, 0
    for i, q in ipairs(R.d.props or {}) do
        local p = FindProp(P, q[1], q[2])
        P.r.props = P.r.props + 1
        local got = 0
        if p then
            P.propTaken[PropKey(p)] = true
            local m0 = PropLeft(p)
            table.insert(list, { p = p, i = i, m0 = m0, plan = q[5], ticks = q[4] })
            mass = mass + m0
            got = m0
            P.r.found = P.r.found + 1
        end
        -- (a tree group broken up: its trees round its place, nearest first, to its mass)
        if q[6] == 1 and got < kGroupShare * q[3] then
            local near = NearProps(P, q[1], q[2], kGroupR)
            local n = 0
            for _, it in ipairs(near) do
                if got >= kGroupFill * q[3] then break end
                P.propTaken[it.key] = true
                table.insert(list, { p = it.p, i = i, m0 = it.m, plan = q[5], ticks = q[4], extra = true })
                mass = mass + it.m
                got = got + it.m
                n = n + 1
            end
            if n > 0 then
                P.r.trees = (P.r.trees or 0) + n
                if not p then P.r.found = P.r.found + 1 end
            end
            if not p and n == 0 then P.r.missing = P.r.missing + 1 end
        elseif not p then
            P.r.missing = P.r.missing + 1
        end
    end
    P.r.plan = P.r.plan + (R.d.mass or 0)
    if not list[1] then
        R.state = 'failed'
        LOG(string.format('PLAN army %d r%d failed %d by %s: none of its %d props found', st.index, R.j, tick, B.name, table.getn(R.d.props or {})))
        return 'skip'
    end
    IssueClearCommands({ u })
    for _, it in ipairs(list) do IssueReclaim({ u }, it.p) end
    R.state, R.list, R.k, R.by, R.begunTick, R.got, R.redo = 'go', list, 1, B, tick, 0, 0
    P.r.begun = P.r.begun + 1
    LOG(string.format('PLAN army %d r%d begun %d plan %s by %s props %d of %d mass %.1f plan %.1f done plan %s',
        st.index, R.j, tick, tostring(R.d.start), B.name, table.getn(list), table.getn(R.d.props or {}), mass, R.d.mass or 0, tostring(R.d.done)))
    return 'go'
end

-- reclaim job R under way: true while it is (props left that its builder works on or can be sent to again)
local function ReclaimKeep(st, A, P, B, R, c, tick)
    local u = B.unit
    local list = R.list
    -- (the props done, in order; each one's start and end beside the plan's)
    for k = R.k, table.getn(list) do
        local it = list[k]
        if not it.over then
            local left = PropLeft(it.p)
            if not it.seen and left < it.m0 - 0.001 then
                it.seen = tick
                if kPropLog and not it.extra then LOG(string.format('PLAN army %d r%d.%d begun %d plan %s', st.index, R.j, it.i, tick, tostring(it.plan))) end
            end
            if it.p:BeenDestroyed() then
                it.over = tick
                R.got = R.got + it.m0
                P.r.gone = P.r.gone + 1
                P.r.got = P.r.got + it.m0
                if kPropLog and not it.extra then LOG(string.format('PLAN army %d r%d.%d gone %d plan %s ticks %s took %s', st.index, R.j, it.i, tick, tostring(it.plan), tostring(it.ticks), it.seen and tostring(tick - it.seen) or '-')) end
            end
        end
    end
    while list[R.k] and list[R.k].over do R.k = R.k + 1 end
    local over = not list[R.k]
    if not over and (B.redo or u:IsIdleState()) then
        c.idle = c.idle or tick
        if B.redo or tick - c.idle >= kRefuseIdle then
            B.redo = nil
            c.idle = nil
            if R.redo < kReclaimRedo then
                R.redo = R.redo + 1
                P.r.redo = P.r.redo + 1
                IssueClearCommands({ u })
                for k = R.k, table.getn(list) do
                    if not list[k].over and not list[k].p:BeenDestroyed() then IssueReclaim({ u }, list[k].p) end
                end
            else
                over = true
            end
        end
    else
        c.idle = nil
    end
    -- (the job's time: its plan's length from when it began here, and kReclaimSlack; then the builder's next action,
    -- the props left as they are: in the plan games tree jobs ran 14 to 17 s long and their builders' extractors and
    -- factories came late after them)
    if not over and R.d.start and R.d.done and tick - R.begunTick > (R.d.done - R.d.start) + kReclaimSlack then
        over = true
        R.cut = true
        P.r.cut = (P.r.cut or 0) + 1
        IssueClearCommands({ u })
    end
    if over then
        R.state, R.doneTick = 'done', tick
        P.r.done = P.r.done + 1
        local left = 0
        for k = R.k, table.getn(list) do left = left + PropLeft(list[k].p) end
        LOG(string.format('PLAN army %d r%d done %d plan %s by %s got %.1f plan %.1f, %d props of %d, %.1f left, redo %d%s',
            st.index, R.j, tick, tostring(R.d.done), B.name, R.got, R.d.mass or 0, R.k - 1, table.getn(list), left, R.redo, R.cut and ', cut at its time' or ''))
        return false
    end
    return true
end

-- ---------------------------------------------------------------------------------------------------------------
-- builders

-- the unit an assist helps: the commander, engineer n, factory n
local function Target(P, who)
    local u
    if who == 'acu' then
        u = P.acu.unit
    elseif type(who) == 'string' and string.sub(who, 1, 1) == 'e' then
        local E = P.engs[tonumber(string.sub(who, 2))]
        u = E and E.unit
    elseif type(who) == 'string' and string.sub(who, 1, 1) == 'f' then
        local F = P.facs[tonumber(string.sub(who, 2))]
        u = F and F.unit
    end
    if u and not Gone(u) and Done(u) then return u end
    return nil
end

-- begin action a: 'go' (under way), 'wait' (not yet) or 'skip' (over at once, or passed over)
local function Begin(st, A, P, B, a, tick)
    local u = B.unit
    if a.a == 'build' then
        local b = P.builds[a.i]
        if not b or b.state ~= 'wait' then return 'skip' end
        return Order(st, A, P, B, b, tick)
    elseif a.a == 'resume' then
        local b = P.builds[a.i]
        if not b or b.state == 'done' or b.state == 'failed' then return 'skip' end
        if b.state ~= 'begun' then return 'wait' end
        IssueClearCommands({ u })
        IssueRepair({ u }, b.unit)
        return 'go'
    elseif a.a == 'assist' then
        local t = Target(P, a.target)
        if not t then return 'wait' end
        IssueClearCommands({ u })
        IssueGuard({ u }, t)
        return 'go'
    elseif a.a == 'reclaim' then
        return ReclaimBegin(st, A, P, B, a, tick)
    end
    IssueClearCommands({ u })
    return 'skip'
end

-- the builder on its build (or help): sent again when it stopped (refused, ran, stopped half-way)
local function Keep(st, A, P, B, c, b, tick)
    local u = B.unit
    local idle = u:IsIdleState()
    if B.redo then
        B.redo = nil
        if b.state == 'issued' and c.a.a == 'build' then
            b.state = 'wait'
            Order(st, A, P, B, b, tick)
        elseif b.state == 'begun' then
            IssueClearCommands({ u })
            IssueRepair({ u }, b.unit)
        end
        c.idle = nil
        return
    end
    if not idle then
        c.idle = nil
        return
    end
    c.idle = c.idle or tick
    if tick - c.idle < kRefuseIdle then return end
    c.idle = nil
    if b.state == 'issued' and c.a.a == 'build' then
        if tick - (b.issuedTick or tick) < kOrderGrace + kRefuseIdle then return end
        b.tries = b.tries + 1
        P.n.refused = P.n.refused + 1
        LOG(string.format('PLAN army %d b%d refused %d %s at %.1f,%.1f by %s (try %d)', st.index, b.i, tick, b.d.bp, b.ox, b.oz, B.name, b.tries))
        b.bad[string.format('%.1f:%.1f', b.ox, b.oz)] = true
        b.state = 'wait'
        if b.tries >= kRetries then
            b.state = 'failed'
            P.n.failed = P.n.failed + 1
            LOG(string.format('PLAN army %d b%d failed %d %s: refused %d times', st.index, b.i, tick, b.d.bp, b.tries))
            return
        end
        Order(st, A, P, B, b, tick)
    elseif b.state == 'begun' and (c.repairs or 0) < kRepairs then
        c.repairs = (c.repairs or 0) + 1
        IssueClearCommands({ u })
        IssueRepair({ u }, b.unit)
    end
end

-- (round 14) a lost builder's jobs: its current build (begun: to be helped to the end; else to be ordered again), and
-- its later builds, helps and reclaim jobs, each at its own time, for Assign to hand to the nearest free builder
local function Orphans(st, P, B, tick)
    local c = B.cur
    if c and c.a.a == 'build' then
        local b = P.builds[c.a.i]
        if b and (b.state == 'issued' or b.state == 'wait') then
            b.state = 'wait'
            table.insert(P.orphans, { a = c.a, from = B.name, t = tick })
        elseif b and b.state == 'begun' then
            table.insert(P.orphans, { a = { a = 'resume', i = b.i, t = tick }, from = B.name, t = tick })
        end
    elseif c and c.a.a == 'resume' then
        table.insert(P.orphans, { a = c.a, from = B.name, t = tick })
    elseif c and c.a.a == 'reclaim' then
        local R = P.rjobs[c.a.j]
        if R and R.state == 'go' then R.state = 'done' end
    end
    for j = B.k + 1, table.getn(B.actions) do
        local a = B.actions[j]
        if a.a == 'build' or a.a == 'resume' or a.a == 'reclaim' then
            table.insert(P.orphans, { a = a, from = B.name, t = a.t })
        end
    end
    B.k = table.getn(B.actions)
    B.cur = nil
end

-- (round 14) a new engineer for a lost one: next in its factory's queue (or the first factory standing), a spare
-- builder that takes lost builders' jobs
local function Replace(st, P, B, tick)
    if not P.engBp or tick > kReplaceUntil then return end
    -- (the standing factory with the fewest spares on order, first as numbered: in seed 3 six in a row went to one
    -- factory and the last came 80 s after its order)
    local F, fewest
    for _, G in ipairs(P.facs) do
        if G.unit and not Gone(G.unit) and Done(G.unit) then
            local n = 0
            for k = G.first, table.getn(G.items) do
                if G.items[k].spare and G.items[k].state ~= 'done' and G.items[k].state ~= 'lost' then n = n + 1 end
            end
            if not fewest or n < fewest then F, fewest = G, n end
        end
    end
    if not F then return end
    local pos = F.first
    while F.items[pos] and F.items[pos].state ~= 'wait' do pos = pos + 1 end
    table.insert(F.items, pos, { k = 0, d = { bp = P.engBp, t = tick }, state = 'wait', spare = true })
    P.n.spares = (P.n.spares or 0) + 1
    LOG(string.format('PLAN army %d %s replaced %d: a new engineer from %s', st.index, B.name, tick, F.name))
end

-- a builder free for a lost one's job: out, not taken, no action under way, and its own next one not due within
-- kSpareAhead ticks
local function FreeFor(B, tick)
    if B.isAcu or B.lost or not B.unit or Gone(B.unit) or not B.free or B.taken or B.cur then return false end
    local nx = B.actions[B.k + 1]
    return (not nx) or nx.t > tick + kSpareAhead
end

-- (round 14) the lost builders' jobs that are due, each to the nearest free builder (in the order lost, then given)
local function Assign(st, A, P, tick)
    if not P.orphans[1] then return end
    local keep = {}
    for _, o in ipairs(P.orphans) do
        local placed = false
        if o.t <= tick then
            local ox, oz = st.x, st.z
            if (o.a.a == 'build' or o.a.a == 'resume') and P.builds[o.a.i] then
                ox, oz = P.builds[o.a.i].x, P.builds[o.a.i].z
            elseif o.a.a == 'reclaim' and P.rjobs[o.a.j] and P.rjobs[o.a.j].d.props and P.rjobs[o.a.j].d.props[1] then
                ox, oz = P.rjobs[o.a.j].d.props[1][1], P.rjobs[o.a.j].d.props[1][2]
            end
            local best, bd
            for _, B in ipairs(P.builders) do
                if FreeFor(B, tick) then
                    local ux, uz = A.PosOf(B.unit)
                    local d = A.Dist(ux, uz, ox, oz)
                    -- (a builder with jobs of its own takes one only within kHandR: in p1g4a such jobs sent them 300 to
                    -- 460 away, out of their own plan; a spare goes anywhere)
                    if (B.spare or d <= kHandR) and (not bd or d < bd) then best, bd = B, d end
                end
            end
            if best then
                table.insert(best.actions, best.k + 1, { a = o.a.a, i = o.a.i, j = o.a.j, target = o.a.target, s = o.a.s, start = o.a.start, t = tick })
                P.n.handed = (P.n.handed or 0) + 1
                LOG(string.format('PLAN army %d %s %s%s of %s handed to %s %d (%.0f away)', st.index, o.a.a, (o.a.a == 'reclaim') and 'r' or 'b',
                    tostring(o.a.i or o.a.j), o.from, best.name, tick, bd))
                placed = true
            end
        end
        if not placed then table.insert(keep, o) end
    end
    P.orphans = keep
end

local function BuilderStep(st, A, P, B, tick)
    local u = B.unit
    if not u then return end
    if Gone(u) then
        if not B.lost then
            B.lost = tick
            P.n.lost = P.n.lost + 1
            LOG(string.format('PLAN army %d %s lost %d (action %d of %d)', st.index, B.name, tick, B.k, table.getn(B.actions)))
            if B.isAcu then return end
            -- (round 14: its jobs to the nearest free builder (Assign), and a new engineer from a factory)
            Orphans(st, P, B, tick)
            Replace(st, P, B, tick)
        end
        return
    end
    if not Done(u) then return end
    if not B.out then
        B.out = tick
        if not B.isAcu and not P.engBp then P.engBp = u:GetUnitId() end
        if not B.isAcu then
            LOG(string.format('PLAN army %d %s out %d plan %s id %d', st.index, B.name, tick, tostring(B.d.done), Id(u)))
        end
    end
    -- (a new engineer takes its first action once it has rolled out, as the calculator has it: its factory has begun
    -- the next unit, or kOutMax ticks; ordered at once, one sent off behind its factory came round it, and the factory
    -- waited 19 to 28 ticks for it to clear its way out instead of 10)
    if not B.isAcu and not B.free then
        local F = P.facs[B.d.factory]
        local f = F and F.unit
        if tick - B.out < kOutMax and f and not Gone(f) and F.last == u and not f:IsIdleState() then return end
        B.free = tick
        -- (out with no action due yet: it waits where it rolled out, as in the calculator, not on its way to the
        -- factory's rally point 28 out; the helpers of the eighth factory came 2 to 6 s late from there)
        local nx = B.actions[1]
        if not nx or tick < nx.t then IssueClearCommands({ u }) end
    end
    -- (taken by safety: a run, or a gang's reclaim)
    if (u.EcoRunUntil and u.EcoRunUntil > tick) or (u.EcoJob and type(u.EcoJob.key) == 'string' and string.sub(u.EcoJob.key, 1, 7) == 'safety:') then
        if not B.taken then
            B.taken = tick
            P.n.taken = P.n.taken + 1
            LOG(string.format('PLAN army %d %s taken by safety %d', st.index, B.name, tick))
        end
        return
    end
    if B.taken then
        B.taken = nil
        B.redo = true
    end
    local c = B.cur
    if c then
        local a = c.a
        if a.a == 'build' or a.a == 'resume' then
            local b = P.builds[a.i]
            if b and (b.state == 'issued' or b.state == 'begun' or (b.state == 'wait' and a.a == 'build')) then
                if b.state == 'wait' then
                    if Order(st, A, P, B, b, tick) == 'skip' then B.cur = nil end
                    return
                end
                -- (st.L.planSweep: the commander on its way reclaims what it passes)
                if B.isAcu and b.state == 'issued' and a.a == 'build' and Sweep(st, A, P, B, b, tick) then return end
                Keep(st, A, P, B, c, b, tick)
                return
            end
            B.cur = nil
        elseif a.a == 'reclaim' then
            local R = P.rjobs[a.j]
            if R and R.state == 'go' and ReclaimKeep(st, A, P, B, R, c, tick) then return end
            B.cur = nil
        elseif a.a == 'assist' then
            local nx = B.actions[B.k + 1]
            if not (nx and tick >= nx.t) then
                if B.redo then
                    B.redo = nil
                    local t = Target(P, a.target)
                    if t then
                        IssueClearCommands({ u })
                        IssueGuard({ u }, t)
                    end
                end
                return
            end
            B.cur = nil
        else
            B.cur = nil
        end
    end
    B.redo = nil
    local nx = B.actions[B.k + 1]
    if not nx then
        if B.isAcu then Sweep(st, A, P, B, nil, tick) end
        return
    end
    -- (a help comes next: the builder sets off for its structure now, as the calculator counts its walk from when it
    -- was free)
    if nx.a == 'resume' and B.pre ~= B.k + 1 then
        local b = P.builds[nx.i]
        if b and b.state ~= 'done' and b.state ~= 'failed' then
            local ux, uz = A.PosOf(u)
            local d = A.Dist(ux, uz, b.x, b.z)
            if d > kPreNear then
                IssueClearCommands({ u })
                IssueMove({ u }, A.Ground(b.x + (ux - b.x) / d * kPreNear, b.z + (uz - b.z) / d * kPreNear))
            end
        end
        B.pre = B.k + 1
    end
    if tick < nx.t then
        if B.isAcu then Sweep(st, A, P, B, nil, tick) end
        return
    end
    local r = Begin(st, A, P, B, nx, tick)
    if r == 'wait' then
        B.waitSince = B.waitSince or tick
        if tick - B.waitSince < kWaitMax then return end
        P.n.skipped = P.n.skipped + 1
        LOG(string.format('PLAN army %d %s skips %d action %d (%s): waited %d s', st.index, B.name, tick, B.k + 1, nx.a, math.floor((tick - B.waitSince) / 10)))
        r = 'skip'
    end
    B.waitSince = nil
    B.k = B.k + 1
    if r == 'go' then B.cur = { a = nx, tick = tick } else B.cur = nil end
end

-- ---------------------------------------------------------------------------------------------------------------
-- energy: the calculator's rule

-- the builder's last action given by now (the calculator's: the policy's last job for it) is on power going up
local function OnPower(P, B, tick)
    local la
    for j = 1, table.getn(B.actions) do
        if B.actions[j].t <= tick then la = B.actions[j] else break end
    end
    if not la then return false end
    -- (round 12: a reclaimer draws nothing and is never paused, as in the calculator)
    if la.a == 'reclaim' then
        local R = P.rjobs[la.j]
        return (R and R.state == 'go') and true or false
    end
    local i = (la.a == 'build' or la.a == 'resume') and la.i or (la.a == 'assist' and la.s) or nil
    local b = i and P.builds[i]
    if not b or not kPowerKind[b.d.kind] then return false end
    return b.state ~= 'done' and b.state ~= 'failed'
end

local function SetPause(P, u, want)
    if u:IsPaused() == want then return end
    u:SetPaused(want)
    if want then table.insert(P.paused, u) end
end

-- in one of the plan's pauses for this builder or factory now
local function Planned(P, who, tick)
    for _, w in ipairs(P.windows[who] or {}) do
        if tick >= w.from and tick < w.to then return true end
    end
    return false
end

local function Energy(st, A, P, tick)
    local brain = st.brain
    P.askN = P.askN + 1
    P.ask[math.mod(P.askN - 1, kAskTicks) + 1] = brain:GetEconomyRequested('ENERGY') * 10
    if math.mod(tick, kEnergyEvery) ~= 0 then return end
    local stored, ratio = brain:GetEconomyStored('ENERGY'), brain:GetEconomyStoredRatio('ENERGY')
    if ratio > 0.001 then P.capE = stored / ratio end
    local n = math.min(P.askN, kAskTicks)
    local ask = 0
    for i = 1, n do ask = ask + P.ask[i] end
    ask = ask / math.max(1, n)
    local prod = brain:GetEconomyIncome('ENERGY') * 10
    local was = P.saving
    if stored < kSaveLow * P.capE and prod < ask then
        P.saving = true
    elseif stored > kSaveHigh * P.capE then
        P.saving = false
    end
    if P.saving then P.savingTicks = P.savingTicks + kEnergyEvery end
    if P.saving ~= was then
        if P.saving then P.saveSpells = P.saveSpells + 1 end
        LOG(string.format('PLAN army %d saving %s %d energy %.0f of %.0f, +%.0f asked %.0f', st.index, P.saving and 'on' or 'off', tick, stored, P.capE, prod, ask))
    end
    for _, F in ipairs(P.facs) do
        if F.unit and not Gone(F.unit) and Done(F.unit) then SetPause(P, F.unit, P.saving or Planned(P, F.name, tick)) end
    end
    for _, B in ipairs(P.builders) do
        local u = B.unit
        if u and not Gone(u) and Done(u) then SetPause(P, u, (P.saving and not OnPower(P, B, tick)) or Planned(P, B.name, tick)) end
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- the minute line and the end

local function Count(st, cat)
    local n, mass = 0, 0
    for _, u in ipairs(st.brain:GetListOfUnits(cat, false) or {}) do
        if not Gone(u) and Done(u) then
            n = n + 1
            local bp = u:GetBlueprint()
            mass = mass + ((bp and bp.Economy and bp.Economy.BuildCostMass) or 0)
        end
    end
    return n, mass
end

local function Minute(st, A, P, tick)
    local m = math.floor(tick / kMinute)
    if m <= P.lastMinute then return end
    P.lastMinute = m
    local c = categories
    local mex = Count(st, c.STRUCTURE * c.MASSEXTRACTION)
    local fac = Count(st, c.STRUCTURE * c.FACTORY)
    local eng = Count(st, c.ENGINEER * c.MOBILE - c.COMMAND)
    local power = Count(st, c.STRUCTURE * c.ENERGYPRODUCTION)
    local tanks, army = Count(st, c.MOBILE - c.ENGINEER - c.COMMAND)
    local prod = 0
    for _, u in ipairs(st.brain:GetListOfUnits(c.STRUCTURE * c.MASSEXTRACTION + c.COMMAND, false) or {}) do
        if not Gone(u) and Done(u) then
            local ok, v = pcall(function() return u:GetProductionPerSecondMass() end)
            if ok and type(v) == 'number' then prod = prod + v end
        end
    end
    local rec = st.brain:GetArmyStat('Economy_Reclaimed_Mass', 0.0).Value or 0
    local begun, due, late, worst = 0, 0, {}, 0
    for _, b in ipairs(P.builds) do
        if b.d.start and b.d.start <= tick then
            due = due + 1
            if b.begunTick then
                begun = begun + 1
                local l = b.begunTick - b.d.start
                table.insert(late, l)
                if l > worst then worst = l end
            end
        end
    end
    table.sort(late)
    local med = late[1] and late[math.floor((table.getn(late) + 1) / 2)] or 0
    local row = P.seat.minutes and P.seat.minutes[m]
    LOG(string.format('PLAN army %d minute %d game: mass +%.1f (income +%.1f, reclaimed %.0f) energy +%.0f store %.0f%%/%.0f%% | mex %d fac %d eng %d power %d army %.0f (%d) | plan: %s | builds begun %d of %d due, late median %.1f s, worst %.1f s; refused %d, moved %d, failed %d, safety %d, saving %d s (%d spells), extra units %d, early %d, skipped %d',
        st.index, m, prod, st.brain:GetEconomyIncome('MASS') * 10, rec, st.brain:GetEconomyIncome('ENERGY') * 10,
        100 * st.brain:GetEconomyStoredRatio('MASS'), 100 * st.brain:GetEconomyStoredRatio('ENERGY'),
        mex, fac, eng, power, army, tanks,
        row and string.format('mass +%.1f (+%.1f reclaim) energy +%.0f | mex %d fac %d eng %d power %d army %d (%d) store %d/%d', row.mass, row.reclaim or 0, row.energy, row.mex, row.fac, row.eng, row.power, row.army, row.tanks, row.stored, row.storedE) or '-',
        begun, due, med / 10, worst / 10, P.n.refused, P.n.moved, P.n.failed, P.n.taken, math.floor(P.savingTicks / 10), P.saveSpells, P.n.extra, P.n.early, P.n.skipped))
    -- (round 12: the reclaim jobs' minute line, with the plan's mass reclaimed by now)
    if P.rjobs[1] then
        local due = 0
        for _, R in ipairs(P.rjobs) do
            if R.d.start and R.d.start <= tick then due = due + 1 end
        end
        LOG(string.format('PLAN army %d minute %d reclaim: game reclaimed %.0f, jobs %.0f (props gone %d) | plan reclaimed %s | jobs begun %d of %d due, done %d; props found %d of %d, missing %d, redo %d, trees of broken groups %d, cut %d',
            st.index, m, rec, P.r.got, P.r.gone, tostring(row and row.reclaimed or '-'), P.r.begun, due, P.r.done, P.r.found, P.r.props, P.r.missing, P.r.redo, P.r.trees or 0, P.r.cut or 0))
    end
    if st.L and st.L.planSweep then
        local S, W = P.sweep or { n = 0, items = 0, m = 0 }, P.sweepWhy or {}
        LOG(string.format('PLAN army %d minute %d commander sweeps %d: props %d, mass %.0f; not swept: state %d, queue %d, store %d, near %d, enemy %d, small %d, none %d',
            st.index, m, S.n, S.items, S.m, W.state or 0, W.queue or 0, W.store or 0, W.near or 0, W.enemy or 0, W.small or 0, W.none or 0))
    end
end

local function HandOver(st, A, P, why, tick)
    if not P.active then return end
    P.active = false
    P.done = true
    P.doneTick = tick
    -- (2026-12-05: handed over before its end: the factories make engineers first until the plan's count, Rebuild)
    if tick < P.endTick then P.early = true end
    for _, u in ipairs(P.paused) do
        if not Gone(u) and u:IsPaused() then u:SetPaused(false) end
    end
    P.paused = {}
    local kept = 0
    for _, B in ipairs(P.builders) do
        local u, c = B.unit, B.cur
        if B.n and u and not Gone(u) and c and (c.a.a == 'build' or c.a.a == 'resume') then
            local b = P.builds[c.a.i]
            if b and (b.state == 'begun' or b.state == 'issued') and not u.EcoJob then
                u.EcoJob = { key = 'plan:' .. b.i, since = tick, prio = kHandPrio }
                kept = kept + 1
            end
        end
    end
    OpeningCall('HandOver', st, A, 'the plan handed over: ' .. why)
    local begun, done = 0, 0
    for _, b in ipairs(P.builds) do
        if b.begunTick then begun = begun + 1 end
        if b.state == 'done' then done = done + 1 end
    end
    Say(st, A, string.format('%s the plan handed over (%s): builds begun %d, done %d of %d; refused %d, moved %d, failed %d, safety %d, lost %d, extra units %d, early %d, skipped %d; saving %d s; %d engineers keep their builds; %d errors',
        Tm(tick), why, begun, done, table.getn(P.builds), P.n.refused, P.n.moved, P.n.failed, P.n.taken, P.n.lost, P.n.extra,
        P.n.early, P.n.skipped, math.floor(P.savingTicks / 10), kept, P.errors))
    if P.sweep then
        Say(st, A, string.format('%s the commander swept %d times: %d props, %.0f mass', Tm(tick), P.sweep.n, P.sweep.items, P.sweep.m))
    end
end

-- the plan off course (round 13; the review: seed 3, start 1, M28's tanks from 2:12 killed the plan's builders one
-- by one, 23 by 10:00, and nothing replaced them or rebuilt power): kOffLostN of the plan's engineers lost and at least
-- kOffLostShare of those out, or kOffLateN builds of the plan not begun kOffLate ticks after their start. Measured
-- (seed 777, p1g2 and p1old2, both starts): at most 12% of the engineers out lost (once 3 were), at most 3 builds 60 s
-- late; r13def-3-A: 3 of 4 lost by 2:35, then all, and 100+ builds late. nil: on course
-- (round 14) the new engineers ordered for lost ones and not yet out
local function OnOrder(P)
    local n = 0
    for _, F in ipairs(P.facs) do
        for k = F.first, table.getn(F.items) do
            local it = F.items[k]
            if it.spare and (it.state == 'wait' or it.state == 'issued' or (it.state == 'begun' and not (it.unit and not Gone(it.unit) and Done(it.unit)))) then n = n + 1 end
        end
    end
    return n
end

local function OffCourse(P, tick)
    local lost, out = 0, 0
    for _, B in ipairs(P.builders) do
        if not B.isAcu then
            if B.lost then lost = lost + 1 end
            if B.out or B.lost then out = out + 1 end
        end
    end
    -- (every engineer lost counts, replaced or not: counting only the unreplaced ones kept the plan to its 4:00
    -- checkpoint at seed 3, start 1, and that game lost at 15:33 against 27:35 with the hand-over at 2:36 (P2, r14e-3-A))
    if lost >= kOffLostN and lost >= kOffLostShare * out then
        return string.format('%d of the %d engineers out lost', lost, out)
    end
    local late = 0
    for _, b in ipairs(P.builds) do
        if b.d.start and tick - b.d.start > kOffLate and (b.state == 'wait' or b.state == 'issued') then late = late + 1 end
    end
    if late >= kOffLateN then
        return string.format('%d builds not begun %d s after their start', late, math.floor(kOffLate / 10))
    end
    return nil
end

local function Tick(st, A, P, tick)
    local acu = st.acu
    if acu and not Gone(acu) then
        P.acu.unit = acu
    elseif tick > 300 then
        return HandOver(st, A, P, 'the commander is gone', tick)
    end
    if tick >= P.endTick then
        Minute(st, A, P, tick)
        return HandOver(st, A, P, 'the plan\'s end', tick)
    end
    Watch(st, A, P, tick)
    -- (the builders on their way, every kWalkLog ticks: where they are, for the walks' comparison)
    if kWalkLog > 0 and math.mod(tick, kWalkLog) == 0 then
        for _, b in ipairs(P.builds) do
            local u = b.state == 'issued' and b.by and b.by.unit
            if u and not Gone(u) then
                local ux, uz = A.PosOf(u)
                LOG(string.format('PLAN army %d walk %d %s b%d at %.1f,%.1f to %.1f,%.1f (%.0f)', st.index, tick, b.by.name, b.i, ux, uz, b.ox, b.oz, A.Dist(ux, uz, b.ox, b.oz)))
            end
        end
    end
    for _, F in ipairs(P.facs) do FactoryStep(st, A, P, F, tick) end
    for _, B in ipairs(P.builders) do BuilderStep(st, A, P, B, tick) end
    Assign(st, A, P, tick)
    Energy(st, A, P, tick)
    Minute(st, A, P, tick)
    -- (round 14, the checkpoint: at each whole minute to kCheckLast, engineers standing under kCheckShare of the plan's)
    if tick > 0 and tick <= kCheckLast and math.mod(tick, kMinute) == 0 then
        local m = tick / kMinute
        local row = P.seat.minutes and P.seat.minutes[m]
        if row and row.eng and row.eng >= kCheckMin then
            -- (standing only; the new ones on order for lost ones are logged, not counted)
            local alive = Count(st, categories.ENGINEER * categories.MOBILE - categories.COMMAND)
            LOG(string.format('PLAN army %d checkpoint %d: engineers %d (%d on order) of the plan\'s %d', st.index, m, alive, OnOrder(P), row.eng))
            if alive < kCheckShare * row.eng and row.eng - alive >= kCheckGap then
                LOG(string.format('PLAN army %d off course %d: engineers %d of the plan\'s %d at %d:00', st.index, tick, alive, row.eng, m))
                return HandOver(st, A, P, string.format('off course: engineers %d of the plan\'s %d at %d:00', alive, row.eng, m), tick)
            end
        end
    end
    -- (off course: the plan handed over early, round 13)
    if math.mod(tick, kOffEvery) == 0 then
        local why = OffCourse(P, tick)
        if why then
            Minute(st, A, P, tick)
            LOG(string.format('PLAN army %d off course %d: %s', st.index, tick, why))
            return HandOver(st, A, P, 'off course: ' .. why, tick)
        end
    end
end

local function Loop(st, A)
    local P = st.eco.plan
    while P and P.active and not st.stopped and not st.brain:IsDefeated() do
        local tick = GetGameTick()
        local ok, err = pcall(Tick, st, A, P, tick)
        if not ok then
            P.errors = P.errors + 1
            if P.errors <= 3 then WARN(string.format('Reforged eco plan army %d: error: %s', st.index or 0, tostring(err))) end
            if P.errors >= kMaxErrors then pcall(HandOver, st, A, P, 'errors', tick) end
        end
        WaitTicks(1)
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- the module's calls (eco/eco.lua)

-- (2026-12-05, the seed-3 collapse: after the hand-over at 2:36 the board kept its one engineer on reclaim and made no
-- engineers for ten minutes) the plan's engineer count at this tick, the minutes' counts joined by straight lines
local function PlanEngAt(P, tick)
    local rows = P.seat and P.seat.minutes
    if not rows or not rows[1] then return 0 end
    local m = math.floor(tick / kMinute)
    local a = (m >= 1 and rows[m] and rows[m].eng) or 0
    local b = rows[m + 1] and rows[m + 1].eng
    if not b then return (rows[table.getn(rows)].eng or 0) end
    return a + (b - a) * (tick - m * kMinute) / kMinute
end

-- after an early hand-over, to the plan's end, our engineers (standing and being built) against the plan's: under the
-- plan's count at the hand-over (P.rebuildN) the factories make engineers before anything else (P.rebuildHard: Rebuild,
-- asked first by eco.lua, and r15Small's hold on engineers lifted in ai.lua); then, while under kRebuildSoft of the
-- plan's count by the clock, every other unit of a factory an engineer, the rest left to the army. (p1rb1-3-A: engineers
-- first to the plan's count by the clock, 77 at 10:00, with 2 to 5 factories, left no army from 7:59 and lost at 21:59)
function RebuildState(st, P)
    -- (only with st.L.planRebuild, a test game's: eco/live.lua answers the seed-3 collapse now (P4: the T2 request waits
    -- for energy, the army floor, 3 land factories), and the two together did worse on the same snapshot: seed 3
    -- 26:28 / 23:34 against live.lua's alone 27:13 / 29:12 (p1rx-3, p1rxnr-3))
    if not (st.L and st.L.planRebuild) then
        P.rebuild, P.rebuildHard = false, false
        return
    end
    local tick = st.tick or GetGameTick()
    if P.rebuildTick and tick - P.rebuildTick < kRebuildEvery then return end
    P.rebuildTick = tick
    local was = P.rebuild and (P.rebuildHard and 'hard' or 'soft') or 'off'
    if tick > P.endTick then
        P.rebuild, P.rebuildHard = false, false
    else
        local have = 0
        for _, u in ipairs(st.brain:GetListOfUnits(categories.ENGINEER * categories.MOBILE - categories.COMMAND, false) or {}) do
            if not Gone(u) then have = have + 1 end
        end
        if not P.rebuildN then P.rebuildN = math.floor(PlanEngAt(P, P.doneTick or tick) + 0.5) end
        local want = PlanEngAt(P, tick)
        P.rebuildHard = have < P.rebuildN
        local soft = (st.L and type(st.L.rebuildSoft) == 'number') and st.L.rebuildSoft or kRebuildSoft
        P.rebuild = P.rebuildHard or have < soft * want
        P.rebuildHave, P.rebuildWant = have, want
    end
    local now = P.rebuild and (P.rebuildHard and 'hard' or 'soft') or 'off'
    if now ~= was then
        LOG(string.format('PLAN army %d rebuild %s %d: engineers %d; the plan\'s %.0f now, %d at the hand-over', st.index, now, tick,
            P.rebuildHave or 0, P.rebuildWant or 0, P.rebuildN or 0))
    end
end

-- an idle land factory after an early hand-over, while P.rebuild: an engineer (1) before anything else while
-- P.rebuildHard, else on every other turn of the factory (nil: the rest decide)
function Rebuild(st, A, factory)
    local P = st and st.eco and st.eco.plan
    if not (P and P.rebuild and factory) then return nil end
    if not P.rebuildHard then
        factory.ReforgedRebuildTurn = (factory.ReforgedRebuildTurn or 0) + 1
        if math.mod(factory.ReforgedRebuildTurn, 2) == 0 then return nil end
    end
    factory.EcoEngineerBp = nil
    P.rebuilt = (P.rebuilt or 0) + 1
    return 1
end

-- every economy step (only with st.L.eco_plan): the plan made once and its thread started
function Step(st, A)
    if not st or not A or not st.brain then return end
    st.eco = st.eco or {}
    if not (st.L and st.L.eco_plan) then
        st.eco.plan = nil
        return
    end
    if st.eco.plan then
        local P0 = st.eco.plan
        if P0.done and P0.early then RebuildState(st, P0) end
        return
    end
    local P = NewState(st, A)
    st.eco.plan = P
    local tick = st.tick or GetGameTick()
    if not P.active then
        P.done = true
        Say(st, A, 'no plan for this seat (' .. tostring(P.why) .. '): the economy as before')
        return
    end
    OpeningCall('Hold', st)
    local s = P.seat
    Say(st, A, string.format('%s the calculator\'s plan (%s; %s at %.0f,%.0f, reclaim %s) to %s: %d builds, %d factories, %d engineers',
        Tm(tick), tostring(s.policy), tostring(s.faction), s.x, s.z, tostring(s.reclaim), Tm(P.endTick),
        table.getn(P.builds), table.getn(P.facs), table.getn(P.engs)))
    P.thread = ForkThread(Loop, st, A)
end

-- an idle land factory asked by ai.lua: the plan's next unit for it (its blueprint left on the factory), or nil
function WantEngineer(st, A, factory)
    local P = st and st.eco and st.eco.plan
    if not (P and P.active) or not factory then return nil end
    local tick = st.tick or GetGameTick()
    for _, F in ipairs(P.facs) do
        if F.unit == factory then
            -- (idle with orders of ours not begun: they were dropped)
            for k = F.first, table.getn(F.items) do
                local it = F.items[k]
                if it.state == 'issued' and tick - (it.issuedTick or tick) > 2 then
                    it.state = 'wait'
                    P.n.dropped = P.n.dropped + 1
                end
            end
            local it = NextItem(F)
            if not it then return nil end
            it.state, it.issuedTick, it.viaAi = 'issued', tick, true
            if tick < it.d.t then
                P.n.early = P.n.early + 1
                LOG(string.format('PLAN army %d %s.%d early %d plan %d (ai.lua found the factory idle)', st.index, F.name, it.k, tick, it.d.t))
            end
            factory.EcoEngineerBp = it.d.bp
            return 1
        end
    end
    return nil
end

-- the plan runs now (it has the commander, the engineers and the factories)
function Holds(st)
    local P = st and st.eco and st.eco.plan
    return (P and P.active) and true or false
end
