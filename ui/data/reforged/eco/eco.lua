-- Reforged AI: the round-7 economy's driver (ours, 2026-12-03; requested: everything learned from the M28
-- analysis built in). Written for this project from a plain-words description (archive/ai-plans/
-- m28-clean-room-economy.md); nothing of it comes from another AI. The contract every module follows:
-- archive/ai-plans/round-7-build-contract.md.
--
-- On when the level has `m28eco` (a test level or the tuning's settings): ai.lua then calls Step in place of its own
-- engineer stage and upgrades. Each module is loaded on its own (one that fails to load or errors is left out, and
-- logged), and each has its own switch `eco_<module>` (false turns it off). Every step, in this order:
--   zones (the map's zones, once, then their counts), safety (engineers run from danger), power (stall memory, wants),
--   reclaim (the reclaim map), expand (who is heading where), stall (pausing), opening (the commander's first minutes),
--   upgrades (extractor upgrades), factories (factory counts and upgrades), board (the job board: every engineer a job).
--   (round 10: pace, after stall, the reference line's shortfalls for E1c; it does nothing unless st.L.eco_e1c)
--   (round 11: script, before opening, M28's observed opening to 5:00 (E1d); on only with st.L.eco_e1d. While it runs
--   (st.eco.script.active) the opening's Step is not called and the script answers WantEngineer first)
--   (2026-12-04: plan, after zones, the calculator's opening carried out (eco/plan.lua); on only with st.L.eco_plan.
--   While it runs (st.eco.plan.active) the stall manager, the script, the opening, upgrades, factories and the board
--   are not called (kPlanSkips) and the plan answers WantEngineer first)

--   (round 15 E, P4: live, after stall, the live calculator's ledger and budgets (eco/live.lua); on only with st.L.ecoLive;
--   it measures while the plan runs and decides with upgrades, factories and power after the hand-over)
local kOrder = { 'zones', 'plan', 'safety', 'power', 'reclaim', 'expand', 'stall', 'live', 'grow', 'pace', 'script', 'opening', 'upgrades', 'factories', 'board' }
local kStepFn = { zones = 'Update', plan = 'Step', safety = 'Step', power = 'Update', reclaim = 'Update', expand = 'Update', stall = 'Step',
    live = 'Step', grow = 'Step', pace = 'Update', script = 'Step', opening = 'Step', upgrades = 'Step', factories = 'Step', board = 'Step' }
local kPlanSkips = { stall = true, script = true, opening = true, upgrades = true, factories = true, board = true }

local Mods = {}
local LoadErrors = {}
for _, name in kOrder do
    local ok, m = pcall(import, '/moho64ui/reforged/eco/' .. name .. '.lua')
    if ok and m then
        Mods[name] = m
    else
        table.insert(LoadErrors, name .. ': ' .. tostring(m))
    end
end

function Module(name)
    return Mods[name]
end

local function On(st, name)
    -- (round 11: the script only with its flag, eco_e1d; off, nothing of it runs)
    if name == 'script' then return Mods.script ~= nil and st.L.eco_e1d and st.L.eco_script ~= false and true or false end
    -- (2026-12-04: the plan only with its flag, eco_plan; off, nothing of it runs)
    if name == 'plan' then return Mods.plan ~= nil and st.L.eco_plan and true or false end
    -- (round 15 E: the live calculator only with its flag, ecoLive; off, nothing of it runs)
    if name == 'live' then return Mods.live ~= nil and st.L.ecoLive and true or false end
    -- (round 18: growing by its own numbers, eco/grow.lua; r18Look: it only measures; off, nothing of it runs)
    if name == 'grow' then return Mods.grow ~= nil and (st.L.r18Grow or st.L.r18Look) and true or false end
    return Mods[name] ~= nil and st.L['eco_' .. name] ~= false
end

-- (round 11, E1d) the script runs now: it has the commander and the first say on engineers
local function ScriptHolds(st)
    local S = st.eco and st.eco.script
    return (S and S.active and On(st, 'script')) and true or false
end

-- (2026-12-04) the plan runs now: it has the commander, the engineers and the factories
local function PlanHolds(st)
    local P = st.eco and st.eco.plan
    return (P and P.active and On(st, 'plan')) and true or false
end

-- (round 12, P2, TEST ONLY: st.L.eco_r12prof times each module's step with the engine's profile clock, for a log line
-- a minute; the time is never read by any decision. Off: nothing of it)
local ProfClock = rawget(_G, 'GetSystemTimeSecondsOnlyForProfileUse')

local function ProfLog(st)
    local P = st.eco.prof
    if not P or st.tick - (P.logTick or 0) < 600 then return end
    P.logTick = st.tick
    local names = {}
    for k in pairs(P.t) do table.insert(names, k) end
    table.sort(names)
    local parts = {}
    for _, k in ipairs(names) do table.insert(parts, string.format('%s %.0f ms (%d)', k, 1000 * P.t[k], P.n[k] or 0)) end
    LOG(string.format('Reforged eco prof army %d at %d: %s', st.index or 0, st.tick, table.concat(parts, ', ')))
    P.t, P.n = {}, {}
end

-- (TEST ONLY) add dt seconds to a named timer (the other modules call it through eco.Prof)
function Prof(st, name, dt)
    local P = st.eco and st.eco.prof
    if not P then return end
    P.t[name] = (P.t[name] or 0) + dt
    P.n[name] = (P.n[name] or 0) + 1
end

function ProfNow()
    if ProfClock then return ProfClock() end
    return 0
end

-- a module's function, guarded: an error is counted and logged (the first three a module, then one a minute)
local function Call(st, name, fname, a, b)
    local m = Mods[name]
    local fn = m and m[fname]
    if not fn then return nil end
    if st.L.eco_r12prof and ProfClock then
        st.eco.prof = st.eco.prof or { t = {}, n = {}, logTick = st.tick }
        local t0 = ProfClock()
        local ok, r = pcall(fn, st, a, b)
        Prof(st, name, ProfClock() - t0)
        ProfLog(st)
        if ok then return r end
        local E = st.eco.errors
        E[name] = (E[name] or 0) + 1
        WARN(string.format('Reforged eco %s army %d (%d errors): %s', name, st.index, E[name], tostring(r)))
        return nil
    end
    local ok, r = pcall(fn, st, a, b)
    if not ok then
        local E = st.eco.errors
        E[name] = (E[name] or 0) + 1
        if E[name] <= 3 or (st.tick - (st.eco.errorTick[name] or -9999)) >= 600 then
            st.eco.errorTick[name] = st.tick
            WARN(string.format('Reforged eco %s army %d (%d errors): %s', name, st.index, E[name], tostring(r)))
        end
        return nil
    end
    return r
end

function Step(st, A)
    if not st.eco then
        st.eco = { errors = {}, errorTick = {} }
        LOG(string.format('Reforged eco army %d: on; modules %s%s', st.index,
            table.concat((function()
                local l = {}
                for _, n in kOrder do if On(st, n) then table.insert(l, n) end end
                return l
            end)(), ', '),
            LoadErrors[1] and ('; NOT LOADED: ' .. table.concat(LoadErrors, ' | ')) or ''))
    end
    st.eco.errors = st.eco.errors or {}
    st.eco.errorTick = st.eco.errorTick or {}
    for _, name in kOrder do
        if On(st, name) and not (name == 'opening' and ScriptHolds(st)) and not (kPlanSkips[name] and PlanHolds(st)) then
            if name == 'zones' and not st.eco.zonesReady then
                Call(st, 'zones', 'Build', A)
            elseif name ~= 'zones' or st.eco.zonesReady then
                Call(st, name, kStepFn[name], A)
            end
        end
    end
end

-- the factories' question (ai.lua's Factories, for each idle land factory): the tier of engineer to make now, or nil
function WantEngineer(st, A, factory)
    if not st.eco then return nil end
    -- (2026-12-04: while the plan runs, its factories' next units; nil leaves it to the rest)
    if PlanHolds(st) then
        local t = Call(st, 'plan', 'WantEngineer', A, factory)
        if t then return t end
    end
    -- (2026-12-05, P1: after the plan's early hand-over, engineers first until the plan's count: eco/plan.lua Rebuild)
    if st.eco.plan and st.eco.plan.rebuild and On(st, 'plan') then
        local t = Call(st, 'plan', 'Rebuild', A, factory)
        if t then return t end
    end
    -- (round 11, E1d: while the script runs, its word first: engineers to M28's army start; nil leaves it to the rest)
    if ScriptHolds(st) then
        local t = Call(st, 'script', 'WantEngineer', A, factory)
        if t then return t end
    end
    if On(st, 'factories') then return Call(st, 'factories', 'WantEngineer', A, factory) end
    if On(st, 'opening') and not (st.eco.opening and st.eco.opening.done) then return Call(st, 'opening', 'WantEngineer', A, factory) end
    return nil
end

-- a factory has just ordered an engineer of this tier: the board takes it off this tick's want (else every idle
-- factory reads the same want and over-orders)
function NoteOrdered(st, tier)
    if Mods.board and Mods.board.NoteOrdered then pcall(Mods.board.NoteOrdered, st, tier or 1) end
end

-- has the opening handed the commander back (or is there no opening module)?
function OpeningDone(st)
    if not On(st, 'opening') then return true end
    return st.eco and st.eco.opening and st.eco.opening.done and true or false
end
