-- Reforged AI: the commander as a weapon (ours, 2026-12-02; round 4 against M28, "Spearhead", plan step 1).
-- Written for this project; nothing of it comes from another AI. The levels with `spearhead`, from 6:30:
--   Upgrades  read off the commander's own blueprint (Enhancements), so every faction's work: first the cheapest one
--             that raises its gun (range, damage or rate), then one for its health, regeneration or a shield; begun
--             at home with +600 of energy coming in, six engineers helping.
--   Overcharge  fired whenever the energy store holds its cost with 30% of the store left over, at the dearest enemy in
--             its reach that is not a commander, the second and third tier and shields first.
--   Place     the rear of the army's body; held within 150 of home until the body outweighs their army as remembered
--             1.3 times; under 60% health back to the hold point's guns, under 40% home with six engineers mending
--             it; never standing in reach of a missile launcher, a tier-2 gun or a ship remembered there.
-- M28's commander killed more of ours than any other unit (4,147 and 5,489 mass by 17:00); ours stood among the
-- factories from seven minutes, with no upgrade and no overcharge.

-- [r17-perf] (round 17 fix 7: the engine's VDist2 itself, not a Lua function around it: the same numbers, one call less)
local Dist = VDist2
local function Ground(x, z) return { x, GetTerrainHeight(x, z), z } end
local function Gone(u) return (not u) or u.Dead or u:BeenDestroyed() end
local function PosOf(u)
    local x, _, z = u:GetPositionXYZ()
    return x, z
end

-- ---- the upgrades ----
local Plans = {}

local function Fields(e)
    local keys = {}
    for k, v in e do
        if type(v) ~= 'table' then table.insert(keys, tostring(k)) end
    end
    table.sort(keys)
    return table.concat(keys, ' ')
end

local function GunLike(name, e)
    if e.NewDamage or e.NewMaxRadius or e.NewRateOfFire or e.NewDamageMod or e.ZephyrDamageMod or e.NewROF or e.RateOfFire then return true end
    local n = string.lower(name)
    return string.find(n, 'cannon') ~= nil or string.find(n, 'crysalis') ~= nil or string.find(n, 'heatsink') ~= nil
        or string.find(n, 'cooling') ~= nil or string.find(n, 'rateoffire') ~= nil or string.find(n, 'gun') ~= nil
        or string.find(n, 'focus') ~= nil
end

local function HealthLike(name, e)
    if e.NewHealth or e.NewMaxHealth or e.NewRegenRate or e.ShieldMaxHealth or e.ShieldSize or e.ACUAddHealth then return true end
    local n = string.lower(name)
    return string.find(n, 'shield') ~= nil or string.find(n, 'stabilization') ~= nil or string.find(n, 'armor') ~= nil
        or string.find(n, 'regen') ~= nil or string.find(n, 'nano') ~= nil
end

local function Plan(acu)
    local id = acu:GetUnitId()
    if Plans[id] then return Plans[id] end
    local enh = (acu:GetBlueprint() or {}).Enhancements or {}
    local names = {}
    for name, e in enh do
        if type(e) == 'table' and name ~= 'Slots' and not string.find(name, 'Remove') then table.insert(names, name) end
    end
    table.sort(names)
    local guns, health = {}, {}
    local seen = {}
    for _, name in names do
        local e = enh[name]
        table.insert(seen, name .. ' [' .. tostring(e.Slot) .. (e.Prerequisite and (' after ' .. tostring(e.Prerequisite)) or '') .. ': ' .. Fields(e) .. ']')
        if not e.Prerequisite then
            local c = { name = name, slot = e.Slot, cost = (e.BuildCostMass or 0) + (e.BuildCostEnergy or 0) / 20 }
            if GunLike(name, e) then table.insert(guns, c) elseif HealthLike(name, e) then table.insert(health, c) end
        end
    end
    local function cheap(a, b)
        if a.cost ~= b.cost then return a.cost < b.cost end
        return a.name < b.name
    end
    table.sort(guns, cheap)
    table.sort(health, cheap)
    local plan = {}
    if guns[1] then table.insert(plan, guns[1]) end
    for _, h in health do
        if (not guns[1]) or h.slot ~= guns[1].slot then
            table.insert(plan, h)
            break
        end
    end
    LOG("Reforged AI: commander " .. id .. " upgrades: " .. table.concat(seen, '; '))
    local parts = {}
    for _, p in plan do table.insert(parts, p.name .. ' (' .. tostring(p.slot) .. ', ' .. math.floor(p.cost) .. ')') end
    LOG("Reforged AI: commander " .. id .. " plan: " .. table.concat(parts, ', then '))
    Plans[id] = plan
    return plan
end

local function Has(acu, name)
    if acu.ReforgedEnh and acu.ReforgedEnh[name] then return true end
    if acu.HasEnhancement then
        local ok, r = pcall(acu.HasEnhancement, acu, name)
        if ok and r then return true end
    end
    return false
end

-- ---- overcharge ----
local OC = {}
local function OverchargeOf(acu)
    local id = acu:GetUnitId()
    if OC[id] ~= nil then return OC[id] end
    local found = false
    for _, wp in ((acu:GetBlueprint() or {}).Weapon or {}) do
        local label = string.lower(tostring(wp.Label or ''))
        if string.find(label, 'overcharge') then
            found = { cost = wp.EnergyRequired or 2000, range = wp.MaxRadius or 20 }
        end
    end
    OC[id] = found
    return found
end

local function Overcharge(st, acu)
    local oc = OverchargeOf(acu)
    if not oc then return end
    if acu.ReforgedOC and st.tick - acu.ReforgedOC < 50 then return end
    local stored = st.brain:GetEconomyStored('ENERGY')
    local ratio = st.brain:GetEconomyStoredRatio('ENERGY')
    local max = ratio > 0 and stored / ratio or stored
    if stored < oc.cost or stored - oc.cost < 0.3 * max then return end
    local ax, az = PosOf(acu)
    local best, bestV
    for _, f in (st.brain:GetUnitsAroundPoint(st.cats.enemyFighting, Ground(ax, az), oc.range, 'Enemy') or {}) do
        if not Gone(f) and not EntityCategoryContains(categories.COMMAND, f) then
            local bp = f:GetBlueprint()
            local v = (bp and bp.Economy and bp.Economy.BuildCostMass) or 0
            if EntityCategoryContains(categories.TECH2 + categories.TECH3 + categories.SHIELD, f) then v = v * 3 end
            local id = tonumber(f:GetEntityId()) or 0
            if (not bestV) or v > bestV or (v == bestV and id < (tonumber(best:GetEntityId()) or 0)) then best, bestV = f, v end
        end
    end
    if not best then return end
    acu.ReforgedOC = st.tick
    st.ocCount = (st.ocCount or 0) + 1
    IssueOverCharge({ acu }, best)
end

-- (for the blueprint's push: the overcharge, and engineers mending it)
function Fire(st, acu) return Overcharge(st, acu) end

-- ---- where it stands ----
-- a place is unsafe in the reach (and 10) of a remembered missile launcher (reach 40 and more), tier-2 gun or ship
local function Unsafe(st, x, z)
    if not st.cmd then return false end
    local T = st.cmd.T
    local tick = GetGameTick()
    for _, id in T.order do
        local m = T.mem[id]
        local s = m.stats
        if s and s.dps > 0 and ((not m.mobile) or tick - m.tick <= 600) then
            if (s.range >= 40 or m.naval or (m.guns and s.range >= 30)) and Dist(m.x, m.z, x, z) < s.range + 10 then return true end
        end
    end
    return false
end

function IsUnsafe(st, x, z) return Unsafe(st, x, z) end

-- (round 13 A, with r12Tml or r13Def: not an engineer on a defence build, nor one building or helping a build. After
-- a missile the commander stood under 60%, and this took the six engineers nearest it every 1.2 s: the tier-2 one
-- building the seat's missile defence among them, its build cleared each time (r12tml-777-B: 12 begun, none stood))
local kDefJobs = { keep = true, strong = true, post = true, r13def = true, r11tmd = true, defence = true }
-- (r22Mend, 2026-12-29) Who is repaired gains his full health times the builder's rate a second over his own build time,
-- and a commander's build time is 6,000,000: a tier-1 engineer gives him 0.01 health a second, his own body 10. On
-- X1MP_005 (yx_NB, 8:58 to 17:56) up to 12 of 15 engineers stood at the commander and he gained 2.5% each half minute, the
-- same with 2 of them as with 12, while no generator was begun for twelve minutes. So nobody mends him unless an engineer
-- gives at least kMendLeast of his health a second (a mod's commander), and those who help him, with a repair or with the
-- work on his upgrade, are one count: at most a third of the engineers, a quarter while there are fewer than twelve or the
-- board's jobs for extractors want hands, a sixth while the energy is short by the board's word (who is too many goes back);
-- the board leaves them there (their EcoJob is this one, eco/board.lua) and has them back when they have not been asked for in
-- kCrewTicks; a repair that has not brought kMendGain in a minute rests for two
local kMendLeast = 0.0005
local kMendGain = 0.05
local kCrewTicks = 50
function Mendable(acu)
    if Gone(acu) then return false end
    local e = (acu:GetBlueprint() or {}).Economy or {}
    return 5 / math.max(1, e.BuildTime or 1) >= kMendLeast
end

-- do the board's extractor jobs of the last cycle want hands?
local function MexWanting(b)
    for _, job in (b and b.jobs or {}) do
        if job.r12mex and not (job.failed or job.cooling or job.full) and (job.count or 0) < (job.maxEngineers or 1) then return true end
    end
    return false
end

-- the engineers who help the commander, at most n: those at it stay, the nearest with the least to lose are added
local function Crew(st, n, acu, verb)
    local tick = st.tick
    if verb == 'repair' then
        if not Mendable(acu) then return end
        local hp = acu:GetHealth() / math.max(1, acu:GetMaxHealth())
        local M = acu.R22Mend
        if not M or tick - M.seen > 100 then M = { tick = tick, hp = hp } acu.R22Mend = M end
        M.seen = tick
        if M.rest then
            if tick < M.rest then return end
            M.rest, M.tick, M.hp = nil, tick, hp
        elseif tick - M.tick >= 600 then
            if hp - M.hp < kMendGain then M.rest = tick + 1200 return end
            M.tick, M.hp = tick, hp
        end
    end
    local ax, az = PosOf(acu)
    local all, crew, list, ran = 0, {}, {}, false
    for _, e in st.engineers do
        if not Gone(e) and e:GetFractionComplete() == 1 then
            all = all + 1
            local j, rec = e.ReforgedJob, e.EcoJob
            if e.EcoRunUntil and e.EcoRunUntil > tick and Dist(e.EcoRunX or 0, e.EcoRunZ or 0, ax, az) < 50 then ran = true end
            if rec and rec.acu then
                table.insert(crew, e)
            elseif not ((j and kDefJobs[j.kind]) or e:IsUnitState('Building') or e.EcoScript or (rec and rec.spare == 'mex') or (e.EcoRunUntil and e.EcoRunUntil > tick)) then
                local x, z = PosOf(e)
                local d = Dist(x, z, ax, az)
                local key = rec and not rec.spare and tostring(rec.key) or ''
                -- (only who has no job, reclaims or lends a factory a hand: with the others taken too, two on their way to
                -- begin a new factory were called back in one upgrade, xar_a 9:04 and 9:24)
                local lends = string.find(key, ':fachelp:', 1, true) or string.find(key, ':help:', 1, true)
                if d < 120 and (key == '' or lends or string.sub(key, 1, 7) == 'reclaim') then
                    if lends then d = d + 1000 end
                    table.insert(list, { e = e, d = d, id = tonumber(e:GetEntityId()) or 0 })
                end
            end
        end
    end
    table.sort(list, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.id < b.id
    end)
    local b = st.eco and st.eco.board
    local part = 3
    if (st.energyRatio or 1) < 0.2 or (b and b.r12 and b.r12.short) then part = 6
    elseif all < 12 or MexWanting(b) then part = 4 end
    local most = math.min(n, math.floor(all / part))
    -- (who is too many: the last ones, back to the board; one too many is borne, or he goes to and fro on the edge)
    local have = table.getn(crew)
    local stay = have > most + 1 and most or have
    for i, e in crew do
        if i <= stay then e.EcoJob.untilTick = tick + kCrewTicks else
            IssueClearCommands({ e })
            e.EcoJob, e.ReforgedJob = nil, nil
        end
    end
    -- (nobody new to where one has just run from the enemy, eco/safety.lua: xac_a 9:13, four ran and four others were sent)
    for i = 1, ran and 0 or math.min(most - have, table.getn(list)) do
        local e = list[i].e
        IssueClearCommands({ e })
        if verb == 'repair' then IssueRepair({ e }, acu) else IssueGuard({ e }, acu) end
        e.ReforgedJob = { kind = 'acu', tick = tick, acu = acu }
        e.EcoJob = { key = 'acu:' .. verb, since = tick, acu = true, untilTick = tick + kCrewTicks }
    end
end

local function Engineers(st, n, acu, verb)
    if st.L.r22Mend then return Crew(st, n, acu, verb) end
    local ax, az = PosOf(acu)
    local list = {}
    local spare = st.L.r12Tml or st.L.r13Def
    for _, e in st.engineers do
        local j = e.ReforgedJob
        local busy = spare and not Gone(e) and ((j and kDefJobs[j.kind]) or e:IsUnitState('Building'))
        if not Gone(e) and e:GetFractionComplete() == 1 and not (j and j.kind == 'acu') and not busy then
            local x, z = PosOf(e)
            local d = Dist(x, z, ax, az)
            if d < 120 then table.insert(list, { e = e, d = d, id = tonumber(e:GetEntityId()) or 0 }) end
        end
    end
    table.sort(list, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.id < b.id
    end)
    local have = 0
    for _, e in st.engineers do
        local j = e.ReforgedJob
        if not Gone(e) and j and j.kind == 'acu' and j.acu == acu and st.tick - j.tick < 600 then have = have + 1 end
    end
    for i = 1, math.min(n - have, table.getn(list)) do
        local e = list[i].e
        IssueClearCommands({ e })
        if verb == 'repair' then IssueRepair({ e }, acu) else IssueGuard({ e }, acu) end
        e.ReforgedJob = { kind = 'acu', tick = st.tick, acu = acu }
    end
end

function Mend(st, acu) return Engineers(st, 6, acu, 'repair') end
-- (round 13 A, r13Def: engineers' hands on its tier-2 engineering while it enhances)
function Assist(st, acu, n) return Engineers(st, n or 4, acu, 'guard') end

function Step(st)
    local acu = st.acu
    if Gone(acu) then return end
    Overcharge(st, acu)
    local ax, az = PosOf(acu)
    local hp = acu:GetHealth() / math.max(1, acu:GetMaxHealth())
    local tick = st.tick
    -- an upgrade under way: it stands, its helpers on it; one asked for and not begun within 10 s has failed
    if acu:IsUnitState('Enhancing') or acu:IsUnitState('Upgrading') then
        acu.ReforgedSaw = true
        Engineers(st, 6, acu, 'guard')
        return
    end
    local pend = acu.ReforgedPending
    if pend then
        if acu.ReforgedSaw then
            acu.ReforgedEnh = acu.ReforgedEnh or {}
            acu.ReforgedEnh[pend.name] = true
            st.acuUpgrades = (st.acuUpgrades or '') .. string.format(" %s at %d:%02d", pend.name, math.floor(tick / 600), math.mod(math.floor(tick / 10), 60))
            LOG(string.format("Reforged AI: army %d: the commander's %s done at %d:%02d", st.index, pend.name, math.floor(tick / 600), math.mod(math.floor(tick / 10), 60)))
            acu.ReforgedPending, acu.ReforgedSaw = nil, nil
        elseif tick - pend.tick > 100 then
            LOG(string.format("Reforged AI: army %d: the commander's %s did not begin", st.index, pend.name))
            acu.ReforgedPending = nil
        else
            return
        end
    end
    local hold = st.cmd and st.cmd.hx and { st.cmd.hx, st.cmd.hz } or { st.rx or st.x, st.rz or st.z }
    -- hurt: home, mended (under 40%), or back to the guns (under 60%)
    if hp < 0.4 then
        if Dist(ax, az, st.x, st.z) > 15 and ((not acu.ReforgedGo) or tick - acu.ReforgedGo > 30) then
            acu.ReforgedGo = tick
            IssueClearCommands({ acu })
            IssueMove({ acu }, Ground(st.x, st.z))
        end
        Engineers(st, 6, acu, 'repair')
        return
    end
    -- the next upgrade, at home, with +600 of energy coming in
    local plan = Plan(acu)
    for _, p in plan do
        if not Has(acu, p.name) then
            if st.energyIn >= 600 and not (acu.ReforgedEnhFail and acu.ReforgedEnhFail[p.name] and tick - acu.ReforgedEnhFail[p.name] < 1200) then
                if Dist(ax, az, st.x, st.z) > 40 then
                    if (not acu.ReforgedGo) or tick - acu.ReforgedGo > 30 then
                        acu.ReforgedGo = tick
                        IssueClearCommands({ acu })
                        IssueMove({ acu }, Ground(st.x, st.z))
                    end
                    return
                end
                if st.L.r18Grow and st.eco then
                    local E = import('/moho64ui/reforged/eco/eco.lua')
                    local G = E.Module('grow')
                    if G and not G.MayWork(st, acu, p.name) then break end
                end
                IssueClearCommands({ acu })
                IssueScript({ acu }, { TaskName = 'EnhanceTask', Enhancement = p.name })
                acu.ReforgedPending = { name = p.name, tick = tick }
                acu.ReforgedSaw = nil
                acu.ReforgedEnhFail = acu.ReforgedEnhFail or {}
                acu.ReforgedEnhFail[p.name] = tick
                LOG(string.format("Reforged AI: army %d: the commander begins %s at %d:%02d (energy +%.0f)", st.index, p.name, math.floor(tick / 600), math.mod(math.floor(tick / 10), 60), st.energyIn))
                Engineers(st, 6, acu, 'guard')
                return
            end
            break
        end
    end
    -- its place: the rear of the body, on a leash until the body outweighs them
    local px, pz = hold[1], hold[2]
    local C = st.cmd
    local body = C and C.body
    if hp >= 0.6 and body and body[1] then
        local sx, sz, n, mass = 0, 0, 0, 0
        for _, u in body do
            if not Gone(u) then
                local x, z = PosOf(u)
                sx, sz, n = sx + x, sz + z, n + 1
                local bp = u:GetBlueprint()
                mass = mass + ((bp and bp.Economy and bp.Economy.BuildCostMass) or 0)
            end
        end
        if n > 0 then
            local bx, bz = sx / n, sz / n
            local dx, dz = st.x - bx, st.z - bz
            local d = math.max(1, math.sqrt(dx * dx + dz * dz))
            px, pz = bx + dx / d * math.min(20, d), bz + dz / d * math.min(20, d)
            local theirs = 0
            for _, g in (C.groups or {}) do theirs = theirs + g.mass end
            theirs = math.max(theirs, (C.peakSeen or 0) * 0.5)
            local hd = Dist(px, pz, st.x, st.z)
            if hd > 150 and mass < theirs * 1.3 then
                px, pz = st.x + (px - st.x) / hd * 150, st.z + (pz - st.z) / hd * 150
            end
        end
    end
    -- out of the reach of their launchers, tier-2 guns and ships: towards home, 20 at a time
    for i = 1, 8 do
        if not Unsafe(st, px, pz) then break end
        local dx, dz = st.x - px, st.z - pz
        local d = math.sqrt(dx * dx + dz * dz)
        if d < 20 then px, pz = st.x, st.z break end
        px, pz = px + dx / d * 20, pz + dz / d * 20
    end
    if Dist(ax, az, px, pz) > 15 and ((not acu.ReforgedGo) or tick - acu.ReforgedGo > 30) then
        acu.ReforgedGo = tick
        IssueClearCommands({ acu })
        IssueAggressiveMove({ acu }, Ground(px, pz))
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- The keep (round 4, plan step 1 after Spearhead, 2026-12-02; the levels with `keep`). Our commander's
-- death is the game: in ten games of the build before it, seven ended by a snipe (tactical missiles 4, gunships and
-- strategic bombers 3) with our army still standing, once with 180 land units in the field. From 10:00 the commander
-- sits at the seat, the far side of the base from the enemy, and only helps the work there; the base crew puts up
-- four tactical missile defences, two tier-2 shields, anti-air and a tier-2 radar round the seat by 12:00.

-- the seat: 25 behind home, away from the nearest enemy start
function SeatOf(st)
    -- (round 22, r22Dry, isle.lua: with ships of theirs near his place is dry ground)
    if st.isle and st.isle.on then
        local x, z = import('/moho64ui/reforged/isle.lua').DryPlace(st)
        if x then return x, z end
    end
    if st.seat then return st.seat[1], st.seat[2] end
    local ex, ez, best
    for _, e in st.enemies do
        local d = Dist(e.x, e.z, st.x, st.z)
        if not best or d < best then ex, ez, best = e.x, e.z, d end
    end
    local x, z = st.x, st.z
    if ex then
        local dx, dz = st.x - ex, st.z - ez
        local d = math.max(1, math.sqrt(dx * dx + dz * dz))
        x, z = st.x + dx / d * 25, st.z + dz / d * 25
    end
    x = math.max(16, math.min(st.mapW - 16, x))
    z = math.max(16, math.min(st.mapH - 16, z))
    st.seat = { x, z }
    return x, z
end

function KeepStep(st)
    local acu = st.acu
    if Gone(acu) then return end
    local sx, sz = SeatOf(st)
    local ax, az = PosOf(acu)
    if Dist(ax, az, sx, sz) > 14 then
        if (not acu.ReforgedGo) or st.tick - acu.ReforgedGo > 30 then
            acu.ReforgedGo = st.tick
            IssueClearCommands({ acu })
            IssueMove({ acu }, Ground(sx, sz))
        end
        return
    end
    -- (at the seat: a hand on whatever is being built within 40 of it, else it stands)
    if acu:IsIdleState() then
        for _, e in st.engineers do
            local j = e.ReforgedJob
            if not Gone(e) and j and j.kind == 'keep' and e:IsUnitState('Building') then
                local x, z = PosOf(e)
                if Dist(x, z, sx, sz) < 40 then
                    IssueGuard({ acu }, e)
                    return
                end
            end
        end
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- Round 12, P3 (archive/ai-plans/round-12-plan.md, "Commander", 2026-12-04; the level flag r12Acu, from 8:00, in place
-- of ai.lua's push). The Aeon game of the calculator's opening was lost at 12:35: our commander killed at 12:27 by their
-- mobile artillery 102 from home, nothing of ours in reach; the push had taken it at M28 alone (1 of ours within 60).
--   free damage  it leaves any spot where it takes damage (R12A.hitShare of its health over 3 s) from something nothing
--                of ours can reach: no enemy seen within its own reach, nor within the reach of any armed unit of ours
--                within 40 of it. It goes R12A.away from the nearest remembered enemy that outranges it (else from
--                their start), kept inside the leash, and that spot is shunned for a minute (30 round it)
--   the leash    from 8:00 it stays within R12A.leash (60) of home unless the army's body (its centre) is within 30 of it
--   at home      hurt (under 60%, or 6% lost in 5 s under 85%): to the seat, mended; enemies within 45 of it and 70 of
--                home: it fights them (its overcharge as before); else the keep's place (the seat, a hand on builds near
--                it), or the first point 35 from home round it that is not shunned
-- What it reads: its own health, our units, the enemy units in sight and the threat map's memory (fair).
R12A = { from = 4800, leash = 60, bodyNear = 30, hitShare = 0.015, hitTicks = 30, away = 35, shun = 600, shunR = 30,
    fight = 45, fightHome = 70, hurt = 0.6, bleed = 0.06, bleedUnder = 0.85, round = 35, flee = 80 }

local function R12Shunned(st, x, z)
    for _, b in (st.r12bad or {}) do
        if st.tick < b.untilTick and Dist(b.x, b.z, x, z) < R12A.shunR then return true end
    end
    return false
end

local function R12Leash(st, x, z)
    local d = Dist(x, z, st.x, st.z)
    local most = R12A.leash - 5
    if d > most then return st.x + (x - st.x) / d * most, st.z + (z - st.z) / d * most end
    return x, z
end

-- its ground reach: its blueprint's longest ground gun, raised by the upgrades it holds
local function R12Reach(acu)
    local bp = acu:GetBlueprint() or {}
    local r = 0
    for _, wp in (bp.Weapon or {}) do
        local rc = wp.RangeCategory
        if (rc == 'UWRC_DirectFire' or rc == 'UWRC_IndirectFire') and not wp.EnabledByEnhancement and (wp.MaxRadius or 0) > r then r = wp.MaxRadius end
    end
    for name, e in (bp.Enhancements or {}) do
        if type(e) == 'table' and (e.NewMaxRadius or 0) > r and Has(acu, name) then r = e.NewMaxRadius end
    end
    return math.max(r, 20)
end

-- a unit's ground reach (its blueprint's longest gun that hits the ground), read once per kind
local R12Ranges = {}
local function R12Range(u)
    local id = u:GetUnitId()
    local r = R12Ranges[id]
    if r then return r end
    r = 0
    for _, wp in ((u:GetBlueprint() or {}).Weapon or {}) do
        local rc = wp.RangeCategory
        if (rc == 'UWRC_DirectFire' or rc == 'UWRC_IndirectFire') and not wp.EnabledByEnhancement and (wp.Damage or 0) > 0 and (wp.MaxRadius or 0) > r then r = wp.MaxRadius end
    end
    R12Ranges[id] = r
    return r
end

local function R12Go(st, acu, x, z, attack)
    if st.isle and st.isle.on then x, z = import('/moho64ui/reforged/isle.lua').DryGoal(st, x, z) end   -- (round 22)
    local ax, az = PosOf(acu)
    if Dist(ax, az, x, z) > 8 and ((not acu.ReforgedGo) or st.tick - acu.ReforgedGo > 30) then
        acu.ReforgedGo = st.tick
        IssueClearCommands({ acu })
        if attack then IssueAggressiveMove({ acu }, Ground(x, z)) else IssueMove({ acu }, Ground(x, z)) end
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- Round 12 follow-up, their missiles (2026-12-04; the level flag r12Tml, with r12Acu, from 8:00). In round 12's panels
-- (r12all, r12p23) 5 of the 7 logged deaths of our commander were to their tactical missile buildings (uab2108,
-- ueb2108), "free", 204 to 252 away, the commander standing at its seat 23 to 25 from home: a hit took 50% in a
-- moment; R12Step went 35 (the shooter taken as some unit 65 away) within the leash, then back to the seat, and the
-- second and third missiles killed it (r12all-2-A: 13:05, 14:38, dead 15:44; -4242-A: 13:25, 14:31, dead 14:35).
--   threats     every remembered enemy of a reach of R12T.longRange or more (missile and artillery buildings, missile
--               ships, long guns; buildings until seen gone, units 60 s): out of their reach and R12T.margin
--   a big hit   R12T.missileHit of its health in 3 s, with nothing of ours in reach of a shooter: missile mode for
--               R12T.mode ticks; with no threat known that reaches the spot, a launcher is taken to stand R12T.assumeAt
--               from it towards their start (the panel's were 204 to 252 off, between us and them)
--   its place   the seat if clear of every threat (the assumed one too), else the first clear point on rings round home
--               (45 to 205 by 20, 16 ways each, from the seat's side), the leash giving way to it; none clear: on the
--               move between two points behind home, R12T.orbit apart
--   moving      for R12T.keepMoving ticks after a big hit it walks between its place and a point R12T.orbit beside it
--   covered     a point within R12T.tmdCover of a finished missile defence of ours is clear of missile threats (their
--               missile buildings, the assumed launcher): with one at the seat, the seat again
-- (missile mode R12T.mode: the rest of the game. At 5 min, r12tml-777-B's commander went back to its seat at 18:48 and
-- the same building's next missile took it to 27% at 20:26; a missile building does not leave)
local R12T = { longRange = 100, margin = 20, missileHit = 0.2, mode = 18000, assumeAt = 240, tmlReach = 256, ring0 = 45,
    ringStep = 20, rings = 9, every = 50, orbit = 25, orbitTicks = 60, keepMoving = 600, tmdCover = 18 }

local function R12Threats(st, tick)
    local out = {}
    local T = st.cmd and st.cmd.T
    if T then
        for _, id in T.order do
            local m = T.mem[id]
            local s = m.stats
            if s and s.dps > 0 and s.range >= R12T.longRange and ((not m.mobile) or tick - m.tick <= 600) then
                local missile = false
                for _, c in (((m.uid and __blueprints[m.uid]) or {}).Categories or {}) do
                    if c == 'TACTICALMISSILEPLATFORM' then missile = true end
                end
                table.insert(out, { x = m.x, z = m.z, r = s.range + R12T.margin, uid = m.uid, missile = missile })
            end
        end
    end
    local M = st.r12m
    -- (r22Dead: the launcher was taken to be this enemy's, and he is out and nobody has his units)
    local fell = st.cmd and st.cmd.T and st.cmd.T.fell
    if M and M.foe and st.L.r22Dead and fell and fell[M.foe] == false then M.ax, M.az, M.foe = nil, nil, nil end
    if M and tick < M.untilTick and M.ax then table.insert(out, { x = M.ax, z = M.az, r = R12T.tmlReach + R12T.margin, uid = 'assumed', missile = true }) end
    return out
end

-- our finished missile defences, as places
local function R12Tmds(st)
    local out = {}
    for _, u in (st.brain:GetListOfUnits(categories.STRUCTURE * categories.ANTIMISSILE, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() >= 1 then
            local x, z = PosOf(u)
            table.insert(out, { x = x, z = z })
        end
    end
    return out
end

local function R12Clear(st, threats, x, z, tmds)
    if x < 8 or z < 8 or x > st.mapW - 8 or z > st.mapH - 8 then return false end
    local covered = false
    for _, d in (tmds or {}) do
        if Dist(d.x, d.z, x, z) <= R12T.tmdCover then covered = true end
    end
    for _, t in threats do
        if Dist(t.x, t.z, x, z) <= t.r and not (covered and t.missile) then return false end
    end
    return not R12Shunned(st, x, z)
end

-- its place (cached R12T.every ticks): x, z, and whether it is clear
local function R12Place(st, tick)
    local P = st.r12place
    if P and tick - P.tick < R12T.every then return P.x, P.z, P.clear end
    local threats = R12Threats(st, tick)
    local tmds = threats[1] and R12Tmds(st) or {}
    local sx, sz = SeatOf(st)
    local x, z, clear = sx, sz, true
    if threats[1] and not R12Clear(st, threats, sx, sz, tmds) then
        clear = false
        local a0 = math.atan2(sz - st.z, sx - st.x)
        for i = 0, R12T.rings - 1 do
            local r = R12T.ring0 + i * R12T.ringStep
            for _, k in { 0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5, 6, -6, 7, -7, 8 } do
                local a = a0 + k * math.pi / 8
                local px, pz = st.x + math.cos(a) * r, st.z + math.sin(a) * r
                if R12Clear(st, threats, px, pz, tmds) then
                    x, z, clear = px, pz, true
                    break
                end
            end
            if clear then break end
        end
        if not clear then
            -- (nowhere clear: behind home, on the move)
            local ex, ez, d = sx - st.x, sz - st.z, 1
            d = math.max(1, math.sqrt(ex * ex + ez * ez))
            x, z = st.x + ex / d * (R12T.ring0 + R12T.ringStep), st.z + ez / d * (R12T.ring0 + R12T.ringStep)
        end
    end
    st.r12place = { tick = tick, x = x, z = z, clear = clear, n = table.getn(threats) }
    return x, z, clear
end

function R12Step(st)
    local acu = st.acu
    if Gone(acu) then return end
    Overcharge(st, acu)
    if acu:IsUnitState('Enhancing') or acu:IsUnitState('Upgrading') then return end
    local tick = st.tick
    local ax, az = PosOf(acu)
    -- (round 22, r22Dry, isle.lua: out of the water while ships of theirs are near)
    if st.isle and st.isle.on and st.L.r22Dry and import('/moho64ui/reforged/isle.lua').Dry(st, acu, ax, az) then return end
    local hp = acu:GetHealth() / math.max(1, acu:GetMaxHealth())
    local clock = string.format('%d:%02d', math.floor(tick / 600), math.mod(math.floor(tick / 10), 60))
    -- its health over the last 5 s
    acu.R12Hp = acu.R12Hp or {}
    table.insert(acu.R12Hp, { tick = tick, hp = hp })
    while acu.R12Hp[2] and tick - acu.R12Hp[2].tick >= 50 do table.remove(acu.R12Hp, 1) end
    local old3
    for _, h in acu.R12Hp do
        if tick - h.tick >= R12A.hitTicks then old3 = h end
    end
    local first = acu.R12Hp[1]
    -- fleeing: on until there, or for 8 s
    local F = acu.R12Flee
    if F then
        if tick >= F.untilTick or Dist(ax, az, F.x, F.z) < 6 then acu.R12Flee = nil else return end
    end
    -- free damage
    if old3 and old3.hp - hp >= R12A.hitShare then
        local reach = R12Reach(acu) + 4
        local foes = st.brain:GetUnitsAroundPoint(st.cats.enemyFighting, Ground(ax, az), 80, 'Enemy') or {}
        local reachable = false
        for _, f in foes do
            if not Gone(f) then
                local fx, fz = PosOf(f)
                if Dist(fx, fz, ax, az) <= reach then
                    reachable = true
                    break
                end
            end
        end
        if not reachable and foes[1] then
            for _, u in (st.brain:GetUnitsAroundPoint(categories.MOBILE * categories.LAND - categories.ENGINEER, Ground(ax, az), 40, 'Ally') or {}) do
                if not Gone(u) and u:GetArmy() == st.index and u ~= acu then
                    local r = R12Range(u)
                    if r > 0 then
                        local ux, uz = PosOf(u)
                        for _, f in foes do
                            if not Gone(f) then
                                local fx, fz = PosOf(f)
                                if Dist(fx, fz, ux, uz) <= r then
                                    reachable = true
                                    break
                                end
                            end
                        end
                    end
                end
                if reachable then break end
            end
        end
        if not reachable then
            -- (away from the nearest remembered enemy that outranges it, else from their start)
            local sx, sz, bestD
            if st.cmd then
                local T = st.cmd.T
                for _, id in T.order do
                    local m = T.mem[id]
                    local s = m.stats
                    if s and s.dps > 0 and s.range >= reach - 4 and ((not m.mobile) or tick - m.tick <= 100) then
                        local d = Dist(m.x, m.z, ax, az)
                        if d < 150 and ((not bestD) or d < bestD) then sx, sz, bestD = m.x, m.z, d end
                    end
                end
            end
            if not sx then
                for _, e in st.enemies do
                    local d = Dist(e.x, e.z, ax, az)
                    if (not bestD) or d < bestD then sx, sz, bestD = e.x, e.z, d end
                end
            end
            local x, z = SeatOf(st)
            if sx then
                local dx, dz = ax - sx, az - sz
                local d = math.max(1, math.sqrt(dx * dx + dz * dz))
                x, z = R12Leash(st, ax + dx / d * R12A.away, az + dz / d * R12A.away)
                if Dist(x, z, ax, az) < 10 then x, z = SeatOf(st) end
            end
            -- (r12Tml: a big hit is a missile: missile mode, a launcher assumed if none known reaches here, and to the
            -- first clear place, the leash giving way)
            local big = st.L.r12Tml and old3.hp - hp >= R12T.missileHit
            if big then
                local M = st.r12m or {}
                st.r12m = M
                M.untilTick, M.hit = tick + R12T.mode, tick
                M.hits = (M.hits or 0) + 1
                local known = false
                for _, t in R12Threats(st, tick) do
                    if t.uid ~= 'assumed' and Dist(t.x, t.z, ax, az) <= t.r then known = true end
                end
                if not known then
                    local ex, ez, bd, foe
                    for _, e in st.enemies do
                        local d = Dist(e.x, e.z, ax, az)
                        if (not bd) or d < bd then ex, ez, bd, foe = e.x, e.z, d, e.index end
                    end
                    if ex then M.foe = foe M.ax, M.az = ax + (ex - ax) / math.max(1, bd) * R12T.assumeAt, az + (ez - az) / math.max(1, bd) * R12T.assumeAt end
                end
                st.r12bad = st.r12bad or {}
                table.insert(st.r12bad, { x = ax, z = az, untilTick = tick + R12A.shun })
                st.r12place = nil
                x, z = R12Place(st, tick)
            end
            st.r12bad = st.r12bad or {}
            local keep = {}
            for _, b in st.r12bad do
                if tick < b.untilTick then table.insert(keep, b) end
            end
            table.insert(keep, { x = ax, z = az, untilTick = tick + R12A.shun })
            st.r12bad = keep
            if st.isle and st.isle.on then x, z = import('/moho64ui/reforged/isle.lua').DryGoal(st, x, z) end   -- (round 22)
            acu.R12Flee = { x = x, z = z, untilTick = tick + (big and 3 or 1) * R12A.flee }
            acu.ReforgedGo = tick
            IssueClearCommands({ acu })
            IssueMove({ acu }, Ground(x, z))
            st.r12flee = (st.r12flee or 0) + 1
            LOG(string.format('Reforged r12 army %d: %s the commander leaves %.0f,%.0f (%.0f from home, %.0f%% health, lost %.1f%% in 3 s, nothing of ours in reach) for %.0f,%.0f (%.0f from home); %s%s',
                st.index, clock, ax, az, Dist(ax, az, st.x, st.z), hp * 100, (old3.hp - hp) * 100, x, z, Dist(x, z, st.x, st.z),
                bestD and string.format('the shooter taken as %.0f away', bestD) or 'no shooter known',
                big and string.format('; missile mode (%s, %d threats known)', (st.r12m and st.r12m.ax) and string.format('a launcher assumed at %.0f,%.0f', st.r12m.ax, st.r12m.az) or 'its launcher known',
                    (st.r12place and st.r12place.n) or 0) or ''))
            return
        end
    end
    -- (round 13 A, r13Def: a build of its own is not walked away from (the keep's place took it back to the seat, 14,
    -- and its first missile defence, begun 11:16, never stood: r13defj-777-A); free damage above still moves it
    if st.L.r13Def and hp >= R12A.hurt and (acu:IsUnitState('Building') or acu:IsUnitState('Repairing')) then return end
    -- hurt: to the seat, mended
    local bleeding = first and tick - first.tick >= 30 and first.hp - hp > R12A.bleed
    if hp < R12A.hurt or (bleeding and hp < R12A.bleedUnder) then
        local x, z = SeatOf(st)
        if st.L.r12Tml then x, z = R12Place(st, tick) end
        R12Go(st, acu, x, z, false)
        Mend(st, acu)
        return
    end
    -- the leash: beyond it only with the body's centre within 30
    local C = st.cmd
    local bodyNear = false
    if C and C.body and C.body[1] then
        local sx, sz, n = 0, 0, 0
        for _, u in C.body do
            if not Gone(u) then
                local x, z = PosOf(u)
                sx, sz, n = sx + x, sz + z, n + 1
            end
        end
        if n > 0 and Dist(sx / n, sz / n, ax, az) <= R12A.bodyNear then bodyNear = true end
    end
    local home = Dist(ax, az, st.x, st.z)
    local px, pz, clear
    local leash = R12A.leash
    if st.L.r12Tml then
        px, pz, clear = R12Place(st, tick)
        leash = math.max(leash, Dist(px, pz, st.x, st.z) + 10)
    end
    if home > leash and not bodyNear then
        local x, z = R12Leash(st, ax, az)
        if R12Shunned(st, x, z) then x, z = SeatOf(st) end
        if px then x, z = px, pz end
        R12Go(st, acu, x, z, false)
        st.r12leash = (st.r12leash or 0) + 1
        return
    end
    -- enemies at hand near home (or by the body): it fights them
    local near, nearD
    for _, f in (st.brain:GetUnitsAroundPoint(st.cats.enemyFighting, Ground(ax, az), R12A.fight, 'Enemy') or {}) do
        if not Gone(f) then
            local fx, fz = PosOf(f)
            if Dist(fx, fz, st.x, st.z) <= R12A.fightHome or bodyNear then
                local d = Dist(fx, fz, ax, az)
                if (not nearD) or d < nearD then near, nearD = f, d end
            end
        end
    end
    if near then
        if acu:IsIdleState() or not acu:IsUnitState('Attacking') then
            local fx, fz = PosOf(near)
            R12Go(st, acu, fx, fz, true)
        end
        return
    end
    -- (r12Tml) on the move for a while after a big hit; else its place when that is not the seat
    if st.L.r12Tml then
        local M = st.r12m
        if (M and M.hit and tick - M.hit < R12T.keepMoving) or not clear then
            if tick - (acu.R12OrbitTick or -9999) >= R12T.orbitTicks then
                acu.R12OrbitTick = tick
                acu.R12Orbit = 1 - (acu.R12Orbit or 0)
                local dx, dz = px - st.x, pz - st.z
                local d = math.max(1, math.sqrt(dx * dx + dz * dz))
                local f = R12T.orbit * acu.R12Orbit
                acu.ReforgedGo = nil
                R12Go(st, acu, px - dz / d * f, pz + dx / d * f, false)
            end
            return
        end
        local qx, qz = SeatOf(st)
        if Dist(px, pz, qx, qz) > 1 then
            R12Go(st, acu, px, pz, false)
            return
        end
    end
    -- else the keep's place, or the first point round home that is not shunned
    local sx, sz = SeatOf(st)
    if not R12Shunned(st, sx, sz) then
        KeepStep(st)
        return
    end
    local ex, ez = sx - st.x, sz - st.z
    local a0 = math.atan2(ez, ex)
    for _, k in { 0, 1, -1, 2, -2, 3, -3, 4 } do
        local a = a0 + k * math.pi / 4
        local x, z = st.x + math.cos(a) * R12A.round, st.z + math.sin(a) * R12A.round
        if not R12Shunned(st, x, z) then
            R12Go(st, acu, x, z, false)
            return
        end
    end
end

-- (round 14 addendum, P2; only with st.L.eco_r12board, called from ai.lua's EcoStep before the push) before
-- R14E.untilTick the early threat eco/safety.lua found (an armed enemy unit within its kEarlyHome of our start, seen by
-- our brain) pulls the commander onto it when it is a land unit (the commander cannot hit aircraft: those get mobile
-- AA, safety.lua) and the commander stands within R14E.near of home; true while it does
R14E = { untilTick = 3600, fresh = 20, near = 140, again = 50 }
function EarlyDefend(st)
    if not (st.L and st.L.eco_r12board) or (st.tick or 0) >= R14E.untilTick then return false end
    local acu = st.acu
    if Gone(acu) then return false end
    local S = st.eco and st.eco.safety
    local T = S and S.early
    if not T or T.air or st.tick - T.tick > R14E.fresh or Gone(T.unit) then return false end
    local ax, az = PosOf(acu)
    if Dist(ax, az, st.x, st.z) > R14E.near then return false end
    if acu.R14Target ~= T.unit or st.tick - (acu.R14Tick or 0) >= R14E.again then
        IssueClearCommands({ acu })
        IssueAttack({ acu }, T.unit)
        if acu.R14Target ~= T.unit then
            LOG(string.format('Reforged AI: army %d: %d:%02d the commander goes for an early raider (%s) %.0f from home', st.index,
                math.floor(st.tick / 600), math.mod(math.floor(st.tick / 10), 60), T.unit:GetUnitId(), Dist(T.x, T.z, st.x, st.z)))
        end
        acu.R14Target, acu.R14Tick = T.unit, st.tick
    end
    return true
end
