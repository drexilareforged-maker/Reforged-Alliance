-- Reforged AI, the economy, round 10's E1c (archive/ai-plans/round-10-plan.md, "Eco (E1c)"): the pace against the
-- reference line. Ours, 2026-12-04. Behind the flag st.L.eco_e1c (off by default; meant with m28eco on and without
-- eco_e1 / eco_e1b). With the flag off this module does nothing and st.eco.e1c is nil.
--
-- The reference (eco/reference.lua, our measured medians of M28 in our panels, fixed numbers) gives an opponent's pace
-- minute by minute; the rows of OUR faction (UEF, Aeon; any other faction: the mean of both), read 45 s ahead, straight
-- lines between the minutes. Every second: our counts, measured the way the panels measured M28 (tools/ai_ladder/
-- spy.lua: our units by category, part-built ones included, the energy income, the army's mass by blueprint cost times
-- the fraction built; tier 2: standing, or a tier-1 one going up, so an upgrade counts from its start), and
-- each item's shortfall = (reference - ours) / reference (0 when both are 0, -1 at most ahead). The items: factories,
-- engineers, extractors, energy income, army mass; from 6:00 T2 extractors and T2 factories too.
-- The other modules read st.eco.e1c:
--   factories.WantEngineer  a free land factory serves the most-behind item it can serve: an engineer (engineers, or
--                           factories / extractors / energy while the board has work for them no engineer took) or an
--                           army unit
--   board.Gather            the jobs of factories, extractors and energy that are behind: priority by their rank
--                           (the most behind first), build power times 1 + 2 x the shortfall; at most a third of the
--                           engineers on power jobs
--   factories, power        factories / generators behind the reference: jobs for them; none new under the brake
--   upgrades, factories     from 6:00 T2 extractors / T2 factories when they are the most behind: one goes up
-- The brake: the mass store at 0% and the mass stalled for 10 s: no new factory or generator.
--
-- State: st.eco.e1c = { tick, faction, ref = {}, ours = {}, short = {}, most, maxShort, raise = {}, mul = {},
--   brake, stallSince, handed, armyAdd, cnt = { the minute's counters, the other modules add to them } }.
-- Lua 5.0 (the game's): table.getn, math.mod; deterministic (counts only); module fields, not locals, for the numbers.

-- ---------------------------------------------------------------------------------------------------------------
-- the numbers

kE1cLead = 450              -- the reference read this far ahead (ticks: 45 s)
kE1cEvery = 10              -- our counts and the shortfalls once a second ...
kE1cArmyEvery = 30          -- ... the army's mass every 3 s (a walk over the army)
kE1cT2From = 3600           -- T2 extractors and T2 factories take part from 6:00
kE1cBrakeRatio = 0.01       -- the brake: the mass store under this share ...
kE1cBrakeTicks = 100        -- ... and the mass stalled this long
kE1cRaisePrio = { 21, 31, 41 }   -- the board's priority for the jobs of the most behind, the next, the third
kE1cBpPerShort = 2          -- their build power times 1 + this x the shortfall ...
kE1cBpMulMax = 3            -- ... at most this many times
kE1cPowerShare = 0.334      -- at most this share of the engineers on power jobs ...
kE1cPowerMin = 1            -- ... and this many at least
kE1cLogTicks = 600          -- the status line once a minute
kE1cMinutes = 30            -- (the reference's rows read: minutes 1 to this, as far as they go)

-- the items in the tie order (earlier first when two are as far behind), the reference's column of each, and the
-- items engineers serve through the board
kE1cItems = { 'eng', 'mex', 'energy', 'fac', 't2mex', 't2fac', 'army' }
kE1cCol = { energy = 2, mex = 3, t2mex = 4, fac = 6, t2fac = 7, eng = 9, army = 13 }
kE1cBuilt = { 'mex', 'energy', 'fac' }
kE1cT2 = { t2mex = true, t2fac = true }

-- ---------------------------------------------------------------------------------------------------------------
-- the reference

local RefMod                 -- the reference module (nil: not looked for yet; false: not there)
local Rows = {}              -- the rows by faction key ('uef', 'aeon', 'mean'), made once: { rows, n } or false

local function RefLine()
    if RefMod == nil then
        local ok, m = pcall(import, '/moho64ui/reforged/eco/reference.lua')
        RefMod = (ok and type(m) == 'table') and m or false
    end
    if not RefMod then return nil end
    local line = rawget(RefMod, 'Line')
    if type(line) ~= 'table' then return nil end
    return line
end

-- the consecutive rows from minute 1, or 0
local function RowCount(rows)
    local n = 0
    if type(rows) ~= 'table' then return 0 end
    for m = 1, kE1cMinutes do
        if type(rows[m]) ~= 'table' then break end
        n = m
    end
    return n
end

-- the rows for a faction key: its own, or (any other faction) the mean of the UEF's and the Aeon's
local function RowsFor(key)
    local r = Rows[key]
    if r ~= nil then return r or nil end
    local line = RefLine()
    local rows
    if line then
        if key == 'uef' or key == 'aeon' then
            rows = line[key]
        else
            local u, a = line.uef, line.aeon
            local nu, na = RowCount(u), RowCount(a)
            if nu > 0 and na > 0 then
                rows = {}
                for m = 1, math.min(nu, na) do
                    local row = {}
                    for c = 1, 13 do row[c] = ((u[m][c] or 0) + (a[m][c] or 0)) / 2 end
                    rows[m] = row
                end
            elseif nu > 0 then
                rows = u
            else
                rows = a
            end
        end
    end
    local n = RowCount(rows)
    if n > 0 then r = { rows = rows, n = n } else r = false end
    Rows[key] = r
    return r or nil
end

-- the reference's value of a column at a tick: the first minute's before it, the last's after, straight lines between
local function RefAt(R, col, tick)
    local rows, n = R.rows, R.n
    local m = tick / 600
    if m <= 1 then return rows[1][col] or 0 end
    if m >= n then return rows[n][col] or 0 end
    local lo = math.floor(m)
    local a, b = rows[lo][col] or 0, rows[lo + 1][col] or 0
    return a + (b - a) * (m - lo)
end

-- our faction's key, asked once: 'uef', 'aeon' or 'mean'
local function FactionKey(st)
    local ok, fi = pcall(function() return st.brain:GetFactionIndex() end)
    if ok and fi == 1 then return 'uef' end
    if ok and fi == 2 then return 'aeon' end
    if not ok and st.acu and not st.acu.Dead then
        if EntityCategoryContains(categories.UEF, st.acu) then return 'uef' end
        if EntityCategoryContains(categories.AEON, st.acu) then return 'aeon' end
    end
    return 'mean'
end

-- ---------------------------------------------------------------------------------------------------------------
-- our counts, as the panels counted M28's

local Cats

local function MakeCats()
    if Cats then return Cats end
    local mex = categories.STRUCTURE * categories.MASSEXTRACTION
    local fac = categories.STRUCTURE * categories.FACTORY
    Cats = {
        mex = mex, fac = fac,
        eng = categories.ENGINEER * categories.MOBILE - categories.COMMAND,
        army = (categories.LAND * categories.MOBILE - categories.ENGINEER - categories.COMMAND)
            + (categories.AIR * categories.MOBILE - categories.ENGINEER) + (categories.NAVAL * categories.MOBILE),
    }
    return Cats
end

local function ArmyMass(st, cat)
    local m = 0
    for _, u in (st.brain:GetListOfUnits(cat, false) or {}) do
        if not u.Dead and not u:BeenDestroyed() then
            local bp = u:GetBlueprint()
            m = m + ((bp and bp.Economy and bp.Economy.BuildCostMass) or 0) * u:GetFractionComplete()
        end
    end
    return m
end

-- our units of a category, part-built ones (and those a factory is making) included, as the panels' counts have them
local function Units(st, cat)
    return table.getn(st.brain:GetListOfUnits(cat, false) or {})
end

-- tier 2, standing or on the way: our finished tier-2 ones, and our tier-1 ones going up (the new unit an upgrade
-- builds is not counted again; so an upgrade counts from its start whatever the engine's counts do with it)
local function Tier2(A, list)
    local n = 0
    for _, u in (list or {}) do
        if not A.Gone(u) and u:GetFractionComplete() >= 1 then
            local t = A.Fact(u:GetUnitId()).tech or 1
            if t == 2 or (t <= 1 and u:IsUnitState('Upgrading')) then n = n + 1 end
        end
    end
    return n
end

local function Count(st, A, E, tick)
    local C = MakeCats()
    local o = E.ours
    o.fac = Units(st, C.fac)
    o.eng = Units(st, C.eng)
    o.mex = Units(st, C.mex)
    o.t2mex = Tier2(A, st.mexes)
    o.t2fac = Tier2(A, st.factories)
    o.energy = st.energyIn or 0
    if not E.armyTick or tick - E.armyTick >= kE1cArmyEvery then
        E.armyTick = tick
        o.army = ArmyMass(st, C.army)
        E.armyAdd = 0
    end
    o.army = o.army or 0
    -- (the engineers the factories were told to make since the last count are in it now)
    E.handed = 0
end

-- ---------------------------------------------------------------------------------------------------------------
-- the shortfalls

-- (exported: the share of the reference we are short of, as the other modules count it)
function Share(ref, ours)
    if ref <= 0 then
        if ours > 0 then return -1 end
        return 0
    end
    local s = (ref - ours) / ref
    if s < -1 then s = -1 end
    return s
end

local function Shortfalls(st, E, R, tick)
    local at = tick + kE1cLead
    local ref, ours, short = E.ref, E.ours, E.short
    local t2 = tick >= kE1cT2From
    local most, maxShort
    for i = 1, table.getn(kE1cItems) do
        local k = kE1cItems[i]
        ref[k] = RefAt(R, kE1cCol[k], at)
        short[k] = Share(ref[k], ours[k] or 0)
        if t2 or not kE1cT2[k] then
            if not maxShort or short[k] > maxShort then most, maxShort = k, short[k] end
        end
    end
    E.most, E.maxShort = most, maxShort or 0
    -- the board's ranks: factories, extractors and energy that are behind, the most behind first (ties: kE1cBuilt's order)
    local behind = {}
    for i = 1, table.getn(kE1cBuilt) do
        local k = kE1cBuilt[i]
        if short[k] > 0 then table.insert(behind, { k = k, s = short[k], i = i }) end
    end
    table.sort(behind, function(a, b)
        if a.s ~= b.s then return a.s > b.s end
        return a.i < b.i
    end)
    local raise, mul = {}, {}
    local nPrio = table.getn(kE1cRaisePrio)
    for r = 1, table.getn(behind) do
        local e = behind[r]
        raise[e.k] = kE1cRaisePrio[math.min(r, nPrio)]
        mul[e.k] = math.min(kE1cBpMulMax, 1 + kE1cBpPerShort * e.s)
    end
    E.raise, E.mul = raise, mul
end

-- the brake: the mass store at 0% and the mass stalled (the stall manager's word, else spending over income) for 10 s
local function Brake(st, E, tick)
    local sl = st.eco and st.eco.stall
    local stalled = (st.massRatio or 1) < kE1cBrakeRatio
        and ((sl and sl.mass) or (st.massIn or 0) < (st.massAsk or 0))
    if stalled then
        E.stallSince = E.stallSince or tick
    else
        E.stallSince = nil
    end
    local was = E.brake
    E.brake = (E.stallSince ~= nil and tick - E.stallSince >= kE1cBrakeTicks) and true or false
    local dt = tick - (E.prevTick or tick)
    E.prevTick = tick
    if was and E.brake then E.cnt.brakeTicks = E.cnt.brakeTicks + dt end
end

-- the engineers on power jobs (an EcoJob key starting 'power'), of our standing engineers (the commander left out)
local function PowerShare(st, E)
    local n, on = 0, 0
    for _, e in (st.engineers or {}) do
        if e ~= st.acu and not e.Dead and not e:BeenDestroyed() and e:GetFractionComplete() >= 1 then
            n = n + 1
            local j = e.EcoJob
            if j and not j.spare and type(j.key) == 'string' and string.sub(j.key, 1, 5) == 'power' then on = on + 1 end
        end
    end
    E.engStanding, E.powerOn = n, on
    E.powerCap = math.max(kE1cPowerMin, math.floor(n * kE1cPowerShare))
end

-- ---------------------------------------------------------------------------------------------------------------
-- the status line

local function NewCounters()
    return { engDirect = 0, engFor = 0, army = 0, opening = 0, brakeTicks = 0, facHeld = 0, genHeld = 0,
        t2mex = 0, t2fac = 0, facJobs = 0, genJobs = 0 }
end

local function Status(st, A, E, tick)
    if tick - (E.logTick or 0) < kE1cLogTicks then return end
    E.logTick = tick
    local o, r, s, c = E.ours, E.ref, E.short, E.cnt
    local raised = {}
    for i = 1, table.getn(kE1cBuilt) do
        local k = kE1cBuilt[i]
        if E.raise[k] then table.insert(raised, string.format('%s %d x%.1f', k, E.raise[k], E.mul[k] or 1)) end
    end
    local B = st.eco and st.eco.board
    local share = 0
    if (E.engStanding or 0) > 0 then share = (E.powerOn or 0) / E.engStanding end
    local text = string.format('ours/ref at +45 s: fac %d/%.1f, eng %d/%.1f, mex %d/%.1f, energy %.0f/%.0f, army %.0f/%.0f, t2mex %d/%.1f, t2fac %d/%.1f; most behind: %s (%.0f%%); power share %.2f (%d of %d, cap %d)',
        o.fac or 0, r.fac or 0, o.eng or 0, r.eng or 0, o.mex or 0, r.mex or 0, o.energy or 0, r.energy or 0,
        o.army or 0, r.army or 0, o.t2mex or 0, r.t2mex or 0, o.t2fac or 0, r.t2fac or 0,
        tostring(E.most), 100 * (E.maxShort or 0), share, E.powerOn or 0, E.engStanding or 0, E.powerCap or 0)
    text = text .. string.format('; short %% fac %.0f eng %.0f mex %.0f energy %.0f army %.0f t2mex %.0f t2fac %.0f; raised: %s; faction %s',
        100 * (s.fac or 0), 100 * (s.eng or 0), 100 * (s.mex or 0), 100 * (s.energy or 0), 100 * (s.army or 0),
        100 * (s.t2mex or 0), 100 * (s.t2fac or 0), raised[1] and table.concat(raised, ', ') or 'none', tostring(E.faction))
    text = text .. string.format('; this minute: factory turns engineer %d (for engineers %d, for the board %d), army %d, opening %d; brake %d s (now %s), held: factories %d, generators %d, power jobs %d; job listings (about one a second): factory %d, generator %d; T2 begun: extractors %d, factories %d',
        c.engDirect + c.engFor, c.engDirect, c.engFor, c.army, c.opening, math.floor(c.brakeTicks / 10),
        E.brake and 'on' or 'off', c.facHeld, c.genHeld, (B and B.e1cPowerHeld or 0) - (E.powerHeldSeen or 0),
        c.facJobs, c.genJobs, c.t2mex, c.t2fac)
    E.powerHeldSeen = (B and B.e1cPowerHeld) or 0
    if A and type(A.Log) == 'function' then
        A.Log(st, 'e1c', text)
    else
        LOG(string.format('Reforged eco e1c army %d: %s', st.index or 0, text))
    end
    E.cnt = NewCounters()
end

-- ---------------------------------------------------------------------------------------------------------------
-- the module's call (eco/eco.lua, every economy step)

function Update(st, A)
    if not st or not st.brain or not A then return end
    st.eco = st.eco or {}
    if not (st.L and st.L.eco_e1c) then
        st.eco.e1c = nil
        return
    end
    local tick = st.tick or GetGameTick()
    local E = st.eco.e1c
    if not E then
        E = { ref = {}, ours = {}, short = {}, raise = {}, mul = {}, cnt = NewCounters(), handed = 0, armyAdd = 0,
            logTick = tick, brake = false }
        E.faction = FactionKey(st)
        st.eco.e1c = E
    end
    local R = RowsFor(E.faction)
    if not R then
        -- (no reference: the flag does nothing; the others see no shortfalls)
        if not st.eco.e1cNoRef then
            st.eco.e1cNoRef = true
            WARN(string.format('Reforged eco e1c army %d: no reference line (eco/reference.lua); off', st.index or 0))
        end
        st.eco.e1c = nil
        return
    end
    Brake(st, E, tick)
    if not E.tick or tick - E.tick >= kE1cEvery then
        E.tick = tick
        Count(st, A, E, tick)
        Shortfalls(st, E, R, tick)
        PowerShare(st, E)
    end
    Status(st, A, E, tick)
end
