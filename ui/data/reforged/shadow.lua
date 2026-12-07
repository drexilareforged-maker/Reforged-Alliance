-- Reforged AI: the fight simulator's shadow run (ours, 2026-12-03; Fable's review 10, archive/ai-plans/round-6-review-10.md).
-- Written for this project; nothing of it comes from another AI. TEST ONLY and log only: on when the global
-- ReforgedShadow is set (a ladder run's -Tune file); it gives no order and changes nothing in the game.
--
-- For every fight the land army's FightLog follows (command.lua), the engine's fight simulator (ReforgedFast.Battle3)
-- foretells it from two snapshots, and the foretelling is logged beside what happened:
--   A  the first moment the two forces are within the longest reach of either plus 20 (when a gate would decide)
--   B  the first moment a unit of either side has an enemy in its own reach (the first shot)
-- Each snapshot holds, within 60 of the fight's centre (half-way between our body and their fighters): mobile land
-- units but engineers, commanders, and defences that fire at the ground, ours and theirs; theirs twice, as the army
-- has seen them (the units the engine hands the brain: what a live gate may use) and as they truly are (every enemy
-- brain's own units: for the scoring only, never for a choice). Aircraft and ships are left out of the simulation; the
-- aircraft's mass near is logged. Units that join the fight later are logged with when and how much.
-- At the fight's end each snapshot is played for the fight's own length (to 10 s after the last contact), with each
-- kind's measured stop share, and again with ours holding at their full reach (the kiting side); the moving shares and
-- the distances to the nearest enemy (as a share of the unit's reach) are sampled each second. What the snapshot's own
-- units really lost by then ('real': ours, theirs seen, theirs true) is logged beside it, counted as the simulator counts.
-- The simulator's units are built from the blueprints as the game runs; fightdata.lua holds only our own measured
-- corrections (hit shares, stop shares, fire factors).

local Data = import('/moho64ui/reforged/fightdata.lua')

local kRadius = 60
local kNoRange = 0.68

local function Gone(u) return (not u) or u.Dead or u:BeenDestroyed() end
local function PosOf(u)
    local x, _, z = u:GetPositionXYZ()
    return x, z
end

-- ---- a kind from its blueprint, with our measured corrections ----
local Kinds = {}

local function Weapons(bp, id)
    local out, indirectOnly, any = {}, true, false
    local fire = Data.Fire[id]
    for _, w in (bp.Weapon or {}) do
        local rc = w.RangeCategory
        local caps = (w.FireTargetLayerCapsTable or {}).Land or ''
        local label = string.lower(w.Label or '')
        if (w.Damage or 0) > 0 and not w.ManualFire and rc and rc ~= 'UWRC_Undefined' and rc ~= 'UWRC_Countermeasure'
            and rc ~= 'UWRC_AntiAir' and string.find(caps, 'Land') and string.sub(label, 1, 5) ~= 'death' then
            local salvo0 = math.max(1, math.floor(w.MuzzleSalvoSize or 1))
            local salvo = salvo0
            local racks = table.getn(w.RackBones or {})
            if w.RackFireTogether and racks > 1 then salvo = salvo * racks end
            local cool = 1 / math.max(0.01, w.RateOfFire or 1)
            local busy = (w.RackSalvoChargeTime or 0) + (salvo0 - 1) * (w.MuzzleSalvoDelay or 0) + (w.RackSalvoReloadTime or 0)
            if busy > cool then cool = busy end
            local dmg = w.Damage * (w.ProjectilesPerOnFire or 1)
            local hits = 1
            if fire then
                dmg = dmg * fire.mult
                hits = fire.hits
            end
            local indirect = rc == 'UWRC_IndirectFire' or w.BallisticArc == 'RULEUBA_HighArc'
            if not indirect then indirectOnly = false end
            any = true
            table.insert(out, w.MaxRadius or 0)
            table.insert(out, w.MinRadius or 0)
            table.insert(out, dmg)
            table.insert(out, salvo)
            table.insert(out, hits)
            table.insert(out, w.MuzzleSalvoDelay or 0)
            table.insert(out, cool)
            table.insert(out, w.MuzzleVelocity or 0)
            table.insert(out, indirect and 1 or 0)
        end
    end
    return out, any and indirectOnly
end

-- the kind's row for ReforgedFast.Battle3 (stop: nil for the measured share)
local function Kind(id, stop)
    local key = id .. (stop and ('@' .. stop) or '')
    if Kinds[key] then return Kinds[key] end
    local bp = __blueprints[id]
    if not bp then return nil end
    local d, ph = bp.Defense or {}, bp.Physics or {}
    local sh = d.Shield or {}
    local w, indirect = Weapons(bp, id)
    local row = {
        (bp.Economy or {}).BuildCostMass or 0, d.MaxHealth or 1, d.RegenRate or 0, sh.ShieldMaxHealth or 0, sh.ShieldRegenRate or 0,
        ph.MaxSpeed or 0, ph.MaxAcceleration or 10, math.max(bp.SizeX or 1, bp.SizeZ or 1) / 2,
        stop or Data.Stop[id] or Data.Default.stop,
        w = w,
    }
    row.id, row.indirect = id, indirect
    Kinds[key] = row
    return row
end

local function Share(s, t)
    local v = Data.Pair[s.id .. ' ' .. t.id]
    if v then return v end
    v = Data.Shooter[s.id]
    if v then return v end
    return s.indirect and Data.Default.indirect or Data.Default.direct
end

-- ---- who counts ----
local function Cat()
    local c = categories
    return (c.MOBILE * c.LAND - c.ENGINEER) + c.COMMAND + (c.STRUCTURE * (c.DIRECTFIRE + c.INDIRECTFIRE))
end

local function Near(list, x, z)
    local out = {}
    for _, u in (list or {}) do
        if not Gone(u) and not EntityCategoryContains(categories.AIR + categories.NAVAL, u) then
            local ux, uz = PosOf(u)
            if VDist2(ux, uz, x, z) <= kRadius then table.insert(out, u) end
        end
    end
    table.sort(out, function(a, b) return a:GetEntityId() < b:GetEntityId() end)
    return out
end

local function Enemies(st)
    local out = {}
    for _, b in ArmyBrains do
        if b ~= st.brain and IsEnemy(st.brain:GetArmyIndex(), b:GetArmyIndex()) then table.insert(out, b) end
    end
    return out
end

local function Snapshot(st, cx, cz, tick)
    local cat = Cat()
    local S = { tick = tick, x = cx, z = cz }
    S.ours = Near(st.brain:GetListOfUnits(cat, false), cx, cz)
    S.seen = Near(st.brain:GetUnitsAroundPoint(cat, { cx, GetTerrainHeight(cx, cz), cz }, kRadius, 'Enemy'), cx, cz)
    local truth = {}
    for _, b in Enemies(st) do
        for _, u in (b:GetListOfUnits(cat, false) or {}) do table.insert(truth, u) end
    end
    S.truth = Near(truth, cx, cz)
    local air = 0
    for _, b in ArmyBrains do
        for _, u in (b:GetListOfUnits(categories.AIR * categories.MOBILE, false) or {}) do
            if not Gone(u) then
                local ux, uz = PosOf(u)
                if VDist2(ux, uz, cx, cz) <= kRadius then air = air + ((u:GetBlueprint().Economy or {}).BuildCostMass or 0) end
            end
        end
    end
    S.air = air
    -- frozen now: places, health, shields (the units may be gone by the fight's end)
    local function freeze(list)
        local out = {}
        for _, u in list do
            local x, z = PosOf(u)
            local shield = 0
            if u.MyShield and not Gone(u.MyShield) then
                local ok, v = pcall(function() return u.MyShield:GetHealth() end)
                if ok and v then shield = v end
            end
            table.insert(out, { u = u, id = u:GetUnitId(), x = x, z = z, hp = u:GetHealth(), shield = shield, mass = ((u:GetBlueprint().Economy or {}).BuildCostMass or 0) })
        end
        return out
    end
    S.ours, S.seen, S.truth = freeze(S.ours), freeze(S.seen), freeze(S.truth)
    -- (round 14 F1) the same with flyers, shields, missile and air defence, for Battle4 (Fight)
    local cat4 = Cat() + (categories.MOBILE * categories.AIR) + (categories.STRUCTURE * (categories.SHIELD + categories.ANTIMISSILE + categories.ANTIAIR))
    local function near4(list)
        local out = {}
        for _, u in (list or {}) do
            if not Gone(u) and not EntityCategoryContains(categories.NAVAL, u) then
                local ux, uz = PosOf(u)
                if VDist2(ux, uz, cx, cz) <= kRadius then table.insert(out, u) end
            end
        end
        table.sort(out, function(a, b) return a:GetEntityId() < b:GetEntityId() end)
        return out
    end
    local truth4 = {}
    for _, b in Enemies(st) do
        for _, u in (b:GetListOfUnits(cat4, false) or {}) do table.insert(truth4, u) end
    end
    local function freeze4(list)
        local out = freeze(list)
        for _, r in out do
            r.enh = Upgrades(r.u)
            r.army = r.u:GetArmy()
        end
        return out
    end
    S.ours4 = freeze4(near4(st.brain:GetListOfUnits(cat4, false)))
    S.seen4 = freeze4(near4(st.brain:GetUnitsAroundPoint(cat4, { cx, GetTerrainHeight(cx, cz), cz }, kRadius, 'Enemy')))
    S.truth4 = freeze4(near4(truth4))
    return S
end

-- what a snapshot's units really lost by now, counted as the simulator counts: the dead whole, the living by the
-- share of health they lack
local function RealLost(list)
    local m = 0
    for _, r in list do
        if Gone(r.u) then
            m = m + r.mass
        else
            local mx = r.u:GetMaxHealth()
            if mx > 0 then m = m + r.mass * math.max(0, 1 - r.u:GetHealth() / mx) end
        end
    end
    return m
end

local function MassOf(list)
    local m = 0
    for _, r in list do m = m + r.mass end
    return m
end

-- play a snapshot: ours against seen or truth, for `seconds`; oursStop: a stop share for ours (nil: measured)
local function Play(S, theirs, seconds, oursStop)
    local fast = rawget(_G, 'ReforgedFast')
    if not (fast and fast.Battle3) then return nil end
    local kinds, index, units = {}, {}, {}
    local function add(side, r, stop)
        local key = side .. ' ' .. r.id
        if not index[key] then
            local k = Kind(r.id, stop)
            if not k then return end
            table.insert(kinds, k)
            index[key] = table.getn(kinds)
        end
        table.insert(units, side)
        table.insert(units, index[key])
        table.insert(units, r.x)
        table.insert(units, r.z)
        table.insert(units, r.hp)
        table.insert(units, r.shield)
    end
    for _, r in S.ours do add(0, r, oursStop) end
    for _, r in theirs do add(1, r, nil) end
    if table.getn(units) == 0 then return nil end
    local shares = {}
    local K = table.getn(kinds)
    for i = 1, K do
        for j = 1, K do
            local v = Share(kinds[i], kinds[j])
            table.insert(shares, v)
            table.insert(shares, v)
        end
    end
    local lo, lt = fast.Battle3(units, kinds, shares, { seconds = math.min(180, seconds) })
    return lo, lt
end

-- (round 14 F1) a snapshot's wider lists through Fight (Battle4): ours attack-move; theirs kite where they have reach
-- and room when `kite`. Gives { lostOurs, lostTheirs } (-1 -1 without an answer). Fight is defined further down: a
-- module function, looked up when this runs.
-- (round 14 F1) M28 as it fights: its mobile walkers kite where they have reach (at least 0.9 of the longest ground
-- reach among ours) and room (the place more than 60 from their army's start); flyers, buildings and commanders do
-- not. ours, theirs: Fight's records (theirs may carry army = its army index); x, z: the fight's place. Sets kite =
-- true on those of theirs and gives back how many.
function MarkKite(ours, theirs, x, z)
    local function is(id, list)
        local bp = __blueprints[id]
        for _, c in ((bp and bp.Categories) or {}) do
            for _, want in list do
                if c == want then return true end
            end
        end
        return false
    end
    local function reach(id)
        local bp = __blueprints[id]
        local best = 0
        for _, w in ((bp and bp.Weapon) or {}) do
            local caps = (w.FireTargetLayerCapsTable or {}).Land or ''
            if (w.Damage or 0) > 0 and string.find(caps, 'Land') and w.RangeCategory ~= 'UWRC_AntiAir' and w.RangeCategory ~= 'UWRC_Countermeasure'
                and w.RangeCategory ~= 'UWRC_Undefined' and (w.MaxRadius or 0) > best then
                best = w.MaxRadius
            end
        end
        return best
    end
    local longest = 0
    for _, r in ours do
        if not is(r.uid, { 'AIR', 'STRUCTURE' }) then longest = math.max(longest, reach(r.uid)) end
    end
    local n = 0
    for _, r in theirs do
        local brain = r.army and ArmyBrains[r.army]
        local room = true
        if brain then
            local sx, sz = brain:GetArmyStartPos()
            room = VDist2(sx, sz, x, z) > 60
        end
        local rr = reach(r.uid)
        if rr > 0 and rr >= 0.9 * longest and room and not is(r.uid, { 'AIR', 'STRUCTURE', 'COMMAND' }) then
            r.kite = true
            n = n + 1
        end
    end
    return n
end

-- (round 14 F1) a snapshot's wider lists through Fight (Battle4): ours attack-move; theirs kite where they have reach
-- and room when `kite` (MarkKite). Gives { lostOurs, lostTheirs } (-1 -1 without an answer).
function Play4(S, theirs, seconds, kite)
    local ours, recs = {}, {}
    for _, r in S.ours4 do table.insert(ours, { uid = r.id, x = r.x, z = r.z, hp = r.hp, shield = r.shield, enh = r.enh }) end
    for _, r in theirs do table.insert(recs, { uid = r.id, x = r.x, z = r.z, hp = r.hp, shield = r.shield, enh = r.enh, army = r.army }) end
    if kite then MarkKite(ours, recs, S.x, S.z) end
    local lo, lt = Fight(ours, recs, { seconds = math.min(180, seconds), dt = 0.1 })
    if not lo then return { -1, -1 } end
    return { lo, lt }
end

-- ---- the FightLog's hooks (module functions: import hands back the module's table) ----
function On()
    return rawget(_G, 'ReforgedShadow') and true or false
end

-- each FightLog step while a fight is open: the snapshots, the movement samples. reach(u): a unit's reach
function Step(st, F, body, fighters, tick, reach)
    local S = F.shadow
    if not S then
        S = { moveO = 0, moveT = 0, distO = 0, distT = 0, samples = 0, lastSample = 0 }
        F.shadow = S
    end
    if not fighters[1] or not body[1] then return end
    if S.A and S.B and tick - S.lastSample < 10 then return end
    -- nearest enemy for each unit, both ways (the bodies are at most a few hundred units)
    local longest, firstShot = 0, false
    local nearO, nearT = {}, {}
    local pos = {}
    for _, u in body do
        local x, z = PosOf(u)
        pos[u] = { x, z }
        longest = math.max(longest, reach(u))
    end
    for _, f in fighters do
        local x, z = PosOf(f)
        pos[f] = { x, z }
        longest = math.max(longest, reach(f))
    end
    local minD = 1e9
    for i, u in body do
        local p = pos[u]
        local best = 1e9
        for _, f in fighters do
            local q = pos[f]
            local d = VDist2(p[1], p[2], q[1], q[2])
            if d < best then best = d end
            if d < (nearT[f] or 1e9) then nearT[f] = d end
        end
        nearO[i] = best
        if best < minD then minD = best end
        if best <= reach(u) then firstShot = true end
    end
    for _, f in fighters do
        if (nearT[f] or 1e9) <= reach(f) then firstShot = true end
    end
    local function centre()
        local ox, oz, n = 0, 0, 0
        for _, u in body do ox, oz, n = ox + pos[u][1], oz + pos[u][2], n + 1 end
        local tx, tz, m = 0, 0, 0
        for _, f in fighters do tx, tz, m = tx + pos[f][1], tz + pos[f][2], m + 1 end
        return (ox / n + tx / m) / 2, (oz / n + tz / m) / 2
    end
    if not S.A and minD <= longest + 20 then
        local cx, cz = centre()
        S.A = Snapshot(st, cx, cz, tick)
    end
    if not S.B and firstShot then
        local cx, cz = centre()
        S.B = Snapshot(st, cx, cz, tick)
        if not S.A then S.A = S.B end
    end
    -- each second: the share on the move, the distance to the nearest enemy as a share of reach
    if tick - S.lastSample >= 10 and S.B then
        S.lastSample = tick
        local mo, mt, dO, dT, nO, nT = 0, 0, 0, 0, 0, 0
        for i, u in body do
            local vx, _, vz = u:GetVelocity()
            if math.sqrt(vx * vx + vz * vz) * 10 > 0.5 then mo = mo + 1 end
            local r = reach(u)
            if r > 0 then dO, nO = dO + nearO[i] / r, nO + 1 end
        end
        for _, f in fighters do
            local vx, _, vz = f:GetVelocity()
            if math.sqrt(vx * vx + vz * vz) * 10 > 0.5 then mt = mt + 1 end
            local r = reach(f)
            if r > 0 and nearT[f] then dT, nT = dT + nearT[f] / r, nT + 1 end
        end
        S.samples = S.samples + 1
        S.moveO = S.moveO + mo / table.getn(body)
        S.moveT = S.moveT + mt / table.getn(fighters)
        S.distO = S.distO + (nO > 0 and dO / nO or 0)
        S.distT = S.distT + (nT > 0 and dT / nT or 0)
    end
end

-- at the fight's end: play the snapshots, log one line. ol, tl: the mass each side lost (the FightLog's own count)
function Finish(st, F, ol, tl, tick)
    local S = F.shadow
    if not (S and S.A) then return end
    local function joined(list, t0)
        local m = 0
        for _, r in list do
            if (r.t or 0) > t0 then m = m + r.m end
        end
        return m
    end
    local om, tm = 0, 0
    for _, r in F.oursList do om = om + r.m end
    for _, r in F.theirsList do tm = tm + r.m end
    local parts = {}
    local names = { 'A', 'B' }
    for i = 1, 2 do
        local name = names[i]
        local snap = S[name]
        if snap then
            local secs = (F.last - snap.tick) / 10 + 10
            local a1, b1 = Play(snap, snap.seen, secs)
            local a2, b2 = Play(snap, snap.truth, secs)
            local a3, b3 = Play(snap, snap.seen, secs, 1.0)
            table.insert(parts, string.format('%s at %d s: ours %.0f, seen %.0f, true %.0f, air %.0f, joined ours %.0f theirs %.0f; real %.0f %.0f %.0f; seen %.0f %.0f; true %.0f %.0f; kite %.0f %.0f',
                name, math.floor(snap.tick / 10), MassOf(snap.ours), MassOf(snap.seen), MassOf(snap.truth), snap.air,
                joined(F.oursList, snap.tick), joined(F.theirsList, snap.tick), RealLost(snap.ours), RealLost(snap.seen), RealLost(snap.truth),
                a1 or -1, b1 or -1, a2 or -1, b2 or -1, a3 or -1, b3 or -1))
        end
    end
    -- (round 14 F1) Battle4 on the snapshot with flyers and shields: attack-move both; theirs kiting where they have
    -- reach (at least 0.9 of our longest ground reach) and room (the fight more than 60 from their start); on the true
    -- line-up kiting the same
    for i = 1, 2 do
        local snap = S[names[i]]
        if snap and snap.ours4 then
            local secs = (F.last - snap.tick) / 10 + 10
            local a, b, c = Play4(snap, snap.seen4, secs, false), Play4(snap, snap.seen4, secs, true), Play4(snap, snap.truth4, secs, true)
            table.insert(parts, string.format('%s4 at %d s: ours %.0f, seen %.0f, true %.0f; real %.0f %.0f %.0f; b4 %.0f %.0f; b4kite %.0f %.0f; b4true %.0f %.0f',
                names[i], math.floor(snap.tick / 10), MassOf(snap.ours4), MassOf(snap.seen4), MassOf(snap.truth4),
                RealLost(snap.ours4), RealLost(snap.seen4), RealLost(snap.truth4), a[1], a[2], b[1], b[2], c[1], c[2]))
        end
    end
    local n = math.max(1, S.samples)
    LOG(string.format('Reforged shadow army %d: %d to %d s, ours %.0f lost %.0f, theirs %.0f lost %.0f; %s; moving ours %.2f theirs %.2f; nearest/reach ours %.2f theirs %.2f',
        st.index, math.floor(F.start / 10), math.floor(F.last / 10), om, ol, tm, tl, table.concat(parts, '; '),
        S.moveO / n, S.moveT / n, S.distO / n, S.distT / n))
end

-- ---- (round 9, F3) the front's stop rule (command.lua): a live gate, on seen units only ----
-- Not part of the shadow run: called by the land army's front whatever ReforgedShadow says. The kinds are Play's
-- (blueprints and fightdata's corrections), with the mass each unit counts for (massOf: the command's, the commander
-- 2,000) and its own maximum health (a commander's upgrades). ours, theirs: live units, played from where they stand
-- now for `seconds` in steps of `dt`. Gives back lostOurs, lostTheirs, massOurs, massTheirs; nil without the simulator
-- or with a side empty.
local Kinds9 = {}
local function Kind9(id, mass, maxHp)
    local key = id .. '#' .. mass .. '#' .. maxHp
    local row = Kinds9[key]
    if row then return row end
    local k = Kind(id)
    if not k then return nil end
    row = { mass, math.max(k[2], maxHp), k[3], k[4], k[5], k[6], k[7], k[8], k[9], w = k.w }
    row.id, row.indirect = k.id, k.indirect
    Kinds9[key] = row
    return row
end

function Front(ours, theirs, massOf, seconds, dt)
    local fast = rawget(_G, 'ReforgedFast')
    if not (fast and fast.Battle3) then return nil end
    local kinds, index, units, mass = {}, {}, {}, { 0, 0 }
    local function add(side, list)
        for _, u in list do
            if not Gone(u) then
                local id, m, mx = u:GetUnitId(), massOf(u), u:GetMaxHealth()
                local key = id .. '#' .. m .. '#' .. mx
                if not index[key] then
                    local k = Kind9(id, m, mx)
                    if k then
                        table.insert(kinds, k)
                        index[key] = table.getn(kinds)
                    end
                end
                local ki = index[key]
                if ki then
                    local x, z = PosOf(u)
                    local shield = 0
                    if u.MyShield and not Gone(u.MyShield) then
                        local ok, v = pcall(function() return u.MyShield:GetHealth() end)
                        if ok and v then shield = v end
                    end
                    table.insert(units, side)
                    table.insert(units, ki)
                    table.insert(units, x)
                    table.insert(units, z)
                    table.insert(units, u:GetHealth())
                    table.insert(units, shield)
                    mass[side + 1] = mass[side + 1] + m
                end
            end
        end
    end
    add(0, ours)
    add(1, theirs)
    if mass[1] <= 0 or mass[2] <= 0 then return nil end
    local shares = {}
    local K = table.getn(kinds)
    for i = 1, K do
        for j = 1, K do
            local v = Share(kinds[i], kinds[j])
            table.insert(shares, v)
            table.insert(shares, v)
        end
    end
    local lo, lt = fast.Battle3(units, kinds, shares, { seconds = seconds, dt = dt or 0.1 })
    return lo, lt, mass[1], mass[2]
end

-- ---- (round 12, P3, 2026-12-04; archive/ai-plans/round-12-plan.md, P3) the army's gate: a live foretelling with the
-- commander and point defence in it. Called by command.lua's r12Army rule (and the arena's check,
-- tools/fight/r12_arena.lua) whatever ReforgedShadow says; it gives no order itself.
-- The kinds are Play's, from the blueprints with fightdata's corrections, with four changes for what Play left wrong:
--   * a weapon that comes with an upgrade counts only when the unit has that upgrade (the UEF commander's missile, 6,000
--     a shot at 256, had counted in every fight), and none fired by hand or kept in stock (missiles built one by one:
--     the commander's, the missile buildings');
--   * a commander's upgrades it holds change its gun: a new reach (NewMaxRadius), rate (NewRateOfFire), damage
--     (ZephyrDamageMod), and a personal shield (ShieldMaxHealth) on top of its health;
--   * its overcharge (the blueprint's weapon labelled so; the energy shot of 15,000 the blueprint names is not what it
--     does: kGate.ocDamage is the arena's measure) as a weapon of its own at its gun's reach, once in kGate.ocCycle s;
--   * commanders count kGate.acuMass (as the command counts them) and are hit at their own measured share.
-- Point defence and other guns are kinds like any other, with no speed: they stand; a gun building hits at
-- kGate.pdShare.
-- (Fitted 2026-12-04 to 22 arena fights with commanders and point defence, both sides on attack-move, the commander
-- firing its overcharge as soon as it can (tools/fight/r12_lineups.csv, r12_arena.lua, r12_fit.py): the overcharge kills
-- a tier-2 tank (1,500) and 2.7 tier-1 tanks a shot on average, in its blueprint's 2.5 radius, about every 3.3 s.
-- Before (Play's kinds, the overcharge as a 400 shot each 5 s, no splash): sign of the margin right in 59%, margin
-- error 0.205, foretold +0.18 too good for us on average; after: 95%, 0.103, +0.013; every fight foretold at +20% or
-- better was won (7 of 7). The splash needs the engine's Battle3 of round 12 (sim/reforged_b3.h).)
-- Units come as records (Seen gives them for live units; the command builds them from the threat map's memory, so
-- the enemy's are what was seen): { uid, x, z, hp, shield, maxHp, mass, enh = { [name] = true } }.
kGate = { acuMass = 2000, acuShare = 1.0, ocDamage = 1500, ocCycle = 3.3, ocRadius = 2.5, pdShare = 2.0, kite = 0.9 }
-- (kite: a record with kite = true is a mobile unit that keeps its distance, walking away from the nearest enemy
-- nearer than kGate.kite of its reach while it fires (Battle3's kite, round 12). The command marks theirs so: M28
-- stands at 0.6 to 1.2 of its reach and goes back as we come (rounds 8 to 10). Not in the arena's check, whose side
-- two walks on; checked on game B's long fight, seed 777 (11:33 to 14:40, our Auroras against their tier-1 artillery
-- and Mongooses: lost 4,225 for 504): foretold without it +0.16, with it -0.27 (lost 2,646 for 422).)

local function Set(v) return v == true or v == 1 end

local function GateWeapons(bp, id, enh, acu)
    local out, indirectOnly, any = {}, true, false
    local fire = Data.Fire[id]
    local reachUp, rofUp, dmgUp = 0, nil, 0
    if acu then
        for name, e in (bp.Enhancements or {}) do
            if type(e) == 'table' and enh[name] then
                if (e.NewMaxRadius or 0) > reachUp then reachUp = e.NewMaxRadius end
                if e.NewRateOfFire and ((not rofUp) or e.NewRateOfFire > rofUp) then rofUp = e.NewRateOfFire end
                dmgUp = dmgUp + (e.ZephyrDamageMod or 0)
            end
        end
    end
    local gunReach, ocw = 0, nil
    for _, w in (bp.Weapon or {}) do
        local rc = w.RangeCategory
        local caps = (w.FireTargetLayerCapsTable or {}).Land or ''
        local label = string.lower(w.Label or '')
        local isOc = string.find(label, 'overcharge') ~= nil or Set(w.OverChargeWeapon)
        if isOc then
            if not ocw then ocw = w end
        elseif (w.Damage or 0) > 0 and not Set(w.ManualFire) and rc and rc ~= 'UWRC_Undefined' and rc ~= 'UWRC_Countermeasure'
            and rc ~= 'UWRC_AntiAir' and string.find(caps, 'Land') and string.sub(label, 1, 5) ~= 'death'
            and ((not w.EnabledByEnhancement) or enh[w.EnabledByEnhancement])
            and not Set(w.CountedProjectile) then
            local salvo0 = math.max(1, math.floor(w.MuzzleSalvoSize or 1))
            local salvo = salvo0
            local racks = table.getn(w.RackBones or {})
            if w.RackFireTogether and racks > 1 then salvo = salvo * racks end
            local rof = w.RateOfFire or 1
            local maxR = w.MaxRadius or 0
            local dmg = w.Damage * (w.ProjectilesPerOnFire or 1)
            if acu and not w.EnabledByEnhancement then
                if rofUp then rof = rofUp end
                if reachUp > maxR then maxR = reachUp end
                dmg = dmg + dmgUp
            end
            local cool = 1 / math.max(0.01, rof)
            local busy = (w.RackSalvoChargeTime or 0) + (salvo0 - 1) * (w.MuzzleSalvoDelay or 0) + (w.RackSalvoReloadTime or 0)
            if busy > cool then cool = busy end
            local hits = 1
            if fire then
                dmg = dmg * fire.mult
                hits = fire.hits
            end
            local indirect = rc == 'UWRC_IndirectFire' or w.BallisticArc == 'RULEUBA_HighArc'
            if not indirect then indirectOnly = false end
            any = true
            if rc == 'UWRC_DirectFire' and maxR > gunReach then gunReach = maxR end
            table.insert(out, maxR)
            table.insert(out, w.MinRadius or 0)
            table.insert(out, dmg)
            table.insert(out, salvo)
            table.insert(out, hits)
            table.insert(out, w.MuzzleSalvoDelay or 0)
            table.insert(out, cool)
            table.insert(out, w.MuzzleVelocity or 0)
            table.insert(out, indirect and 1 or 0)
        end
    end
    local splash
    if acu and ocw and kGate.ocDamage > 0 then
        table.insert(out, math.max(gunReach, ocw.MaxRadius or 0))
        table.insert(out, 0)
        table.insert(out, kGate.ocDamage)
        table.insert(out, 1)
        table.insert(out, 1)
        table.insert(out, 0)
        table.insert(out, kGate.ocCycle)
        table.insert(out, ocw.MuzzleVelocity or 0)
        table.insert(out, 0)
        if kGate.ocRadius > 0 then splash = { [table.getn(out) / 9] = kGate.ocRadius } end
        indirectOnly = false
        any = true
    end
    return out, any and indirectOnly, splash
end

local GateKinds = {}
local function GateKind(r)
    local acu = false
    local bp = __blueprints[r.uid]
    if not bp then return nil end
    for _, c in (bp.Categories or {}) do
        if c == 'COMMAND' then acu = true end
    end
    local names = {}
    if acu then
        for name in (r.enh or {}) do table.insert(names, name) end
        table.sort(names)
    end
    local kite = (r.kite and not acu) and kGate.kite or 0
    local key = r.uid .. '#' .. table.concat(names, ',') .. '#' .. kite
    local row = GateKinds[key]
    if row then return row end
    local d, ph = bp.Defense or {}, bp.Physics or {}
    local sh = d.Shield or {}
    local shMax, shRegen = sh.ShieldMaxHealth or 0, sh.ShieldRegenRate or 0
    local hpUp = 0
    if acu then
        for name, e in (bp.Enhancements or {}) do
            if type(e) == 'table' and (r.enh or {})[name] then
                if (e.ShieldMaxHealth or 0) > shMax then shMax, shRegen = e.ShieldMaxHealth, e.ShieldRegenRate or 0 end
                if (e.NewHealth or 0) > hpUp then hpUp = e.NewHealth end
            end
        end
    end
    local w, indirect, splash = GateWeapons(bp, r.uid, r.enh or {}, acu)
    row = {
        acu and kGate.acuMass or ((bp.Economy or {}).BuildCostMass or 0), math.max(1, (d.MaxHealth or 1) + hpUp), d.RegenRate or 0,
        shMax, shRegen, ph.MaxSpeed or 0, ph.MaxAcceleration or 10, math.max(bp.SizeX or 1, bp.SizeZ or 1) / 2,
        Data.Stop[r.uid] or Data.Default.stop, kite,
        w = w, splash = splash,
    }
    -- (a structure stands: no speed)
    for _, c in (bp.Categories or {}) do
        if c == 'STRUCTURE' then
            row[6] = 0
            row[10] = 0
            row.structure = true
        end
    end
    row.id, row.indirect, row.acu = r.uid, indirect, acu
    GateKinds[key] = row
    return row
end

-- a commander's upgrades it holds now (its model shows them), by name
function Upgrades(u)
    local out = {}
    if (not u) or Gone(u) or not EntityCategoryContains(categories.COMMAND, u) then return out end
    local bp = u:GetBlueprint() or {}
    for name, e in (bp.Enhancements or {}) do
        if type(e) == 'table' and name ~= 'Slots' and (e.NewMaxRadius or e.NewRateOfFire or e.ZephyrDamageMod or e.ShieldMaxHealth or e.NewHealth) then
            local ok, has = false, false
            if u.HasEnhancement then ok, has = pcall(u.HasEnhancement, u, name) end
            if ok and has then out[name] = true end
        end
    end
    return out
end

-- records for live units (ours, or the arena's): where they stand now
function Seen(units)
    local out = {}
    for _, u in (units or {}) do
        if not Gone(u) and not EntityCategoryContains(categories.AIR + categories.NAVAL, u) then
            local x, z = PosOf(u)
            local shield = 0
            if u.MyShield and not Gone(u.MyShield) then
                local ok, v = pcall(function() return u.MyShield:GetHealth() end)
                if ok and v then shield = v end
            end
            table.insert(out, { uid = u:GetUnitId(), x = x, z = z, hp = u:GetHealth(), shield = shield, id = tonumber(u:GetEntityId()) or 0,
                enh = Upgrades(u) })
        end
    end
    return out
end

-- the simulator's input for ours against theirs (both records): units, kinds, shares, masses
function GateInput(ours, theirs)
    local kinds, index, units, mass = {}, {}, {}, { 0, 0 }
    local function add(side, list)
        for _, r in list do
            local k = GateKind(r)
            if k then
                local names = {}
                if k.acu then
                    for name in (r.enh or {}) do table.insert(names, name) end
                    table.sort(names)
                end
                local key = r.uid .. '#' .. table.concat(names, ',') .. '#' .. k[10]
                if not index[key] then
                    table.insert(kinds, k)
                    index[key] = table.getn(kinds)
                end
                table.insert(units, side)
                table.insert(units, index[key])
                table.insert(units, r.x)
                table.insert(units, r.z)
                table.insert(units, math.min(k[2], r.hp or k[2]))
                table.insert(units, r.shield or (k.acu and k[4]) or 0)
                mass[side + 1] = mass[side + 1] + k[1]
            end
        end
    end
    add(0, ours)
    add(1, theirs)
    local shares = {}
    local K = table.getn(kinds)
    for i = 1, K do
        for j = 1, K do
            local v = (kinds[i].acu and kGate.acuShare) or (kinds[i].structure and kGate.pdShare) or Share(kinds[i], kinds[j])
            table.insert(shares, v)
            table.insert(shares, v)
        end
    end
    return units, kinds, shares, mass
end

-- ours (live units) against theirs (records), from where they stand, for opts.seconds (60) in steps of opts.dt (0.1).
-- Gives back lostOurs, lostTheirs, massOurs, massTheirs, seconds, deadOurs, deadTheirs; nil without the simulator or
-- with a side empty.
function Gate(ours, theirs, opts)
    return GateRecs(Seen(ours), theirs, opts)
end

-- the same with ours as records too (the command moves them up to the fight's place first)
function GateRecs(ours, theirs, opts)
    local fast = rawget(_G, 'ReforgedFast')
    if not (fast and fast.Battle3) then return nil end
    opts = opts or {}
    local units, kinds, shares, mass = GateInput(ours, theirs)
    if mass[1] <= 0 or mass[2] <= 0 then return nil end
    local lo, lt, d0, d1, secs = fast.Battle3(units, kinds, shares, { seconds = opts.seconds or 60, dt = opts.dt or 0.1 })
    return lo, lt, mass[1], mass[2], secs, d0, d1
end

-- ---- (round 14 F1, 2026-12-04, C2) the fight model with layers, bubble shields and missile defence -----------------
-- ReforgedFast.Battle4 (sim/reforged_b3.h b4) on kinds built as round 13's offline table built them
-- (tools/fight/r13_mix.py kind(): checked equal to GateKind on every kind both have), with fightdata.lua's R14
-- corrections (fitted on the arena fights of the unit-mix table, archive/ai-plans/round-13-mix-table.md). Nothing here
-- runs unless called: the shadow run (ReforgedShadow) and the round-14 army code (its own flag) call it; GateRecs and
-- Battle3 are as they were.
--   Fight(ours, theirs, opts): ours, theirs: records { uid, x, z, hp, shield, enh, kite, hold } (SeenAll gives them
--     for live units, flyers included; hp and shield nil = full); opts: { seconds = 60, dt = 0.1,
--     stance = { ours = 'attack'|'hold'|'kite', theirs = ... } } (attack: walk on to the nearest it can hit; hold:
--     mobile units stand where they are; kite: mobile walkers back off from the nearest enemy nearer than R14.kite of
--     their reach, firing; a record's own kite/hold = true does the same for that unit alone).
--   Gives back lostOurs, lostTheirs, massOurs, massTheirs, seconds, deadOurs, deadTheirs, lostByKind, kinds; nil
--   without Battle4 or with a side empty.
local function R14() return Data.R14 or {} end

local function HasCat(bp, c)
    for _, x in (bp.Categories or {}) do
        if x == c then return true end
    end
    return false
end

-- the weapons, twelve numbers each (Battle4's), and the missile defence (reach, seconds a missile)
local function Weapons4(bp, id)
    local C = R14()
    local out, indirectOnly, any, tmd = {}, true, false, nil
    local fire = Data.Fire[id]
    local anti = HasCat(bp, 'ANTIMISSILE')
    for _, w in (bp.Weapon or {}) do
        local rc = w.RangeCategory
        local caps = (w.FireTargetLayerCapsTable or {}).Land or ''
        local label = string.lower(w.Label or '')
        local dmg0 = w.Damage or 0
        local manual, counted = Set(w.ManualFire), Set(w.CountedProjectile)
        local death = string.sub(label, 1, 5) == 'death'
        local ground = dmg0 > 0 and not manual and rc and rc ~= 'UWRC_Undefined' and rc ~= 'UWRC_Countermeasure'
            and rc ~= 'UWRC_AntiAir' and string.find(caps, 'Land') and not death and not counted
        local aa = dmg0 > 0 and not manual and rc == 'UWRC_AntiAir' and not death
        if rc == 'UWRC_Countermeasure' and anti then
            tmd = { w.MaxRadius or 0, 1 / math.max(0.01, w.RateOfFire or 1) }
        end
        if ground or aa then
            local salvo0 = math.max(1, math.floor(w.MuzzleSalvoSize or 1))
            local salvo = salvo0
            local racks = table.getn(w.RackBones or {})
            if w.RackFireTogether and racks > 1 then salvo = salvo * racks end
            local cool = 1 / math.max(0.01, w.RateOfFire or 1)
            local busy = (w.RackSalvoChargeTime or 0) + (salvo0 - 1) * (w.MuzzleSalvoDelay or 0) + (w.RackSalvoReloadTime or 0)
            if busy > cool then cool = busy end
            local dmg = dmg0 * (w.ProjectilesPerOnFire or 1)
            local hits = 1
            if fire then
                dmg = dmg * fire.mult
                hits = fire.hits
            end
            local indirect = rc == 'UWRC_IndirectFire' or w.BallisticArc == 'RULEUBA_HighArc'
            if ground then
                if not indirect then indirectOnly = false end
                any = true
            end
            local missile = indirect and string.find(label, 'missile') ~= nil
            local splash = ((C.splash or 0) > 0) and (w.DamageRadius or 0) or 0
            table.insert(out, w.MaxRadius or 0)
            table.insert(out, w.MinRadius or 0)
            table.insert(out, dmg)
            table.insert(out, salvo)
            table.insert(out, hits)
            table.insert(out, w.MuzzleSalvoDelay or 0)
            table.insert(out, cool)
            table.insert(out, w.MuzzleVelocity or 0)
            table.insert(out, indirect and 1 or 0)
            table.insert(out, splash)
            table.insert(out, aa and 2 or 1)
            table.insert(out, missile and 1 or 0)
        end
    end
    return out, any and indirectOnly, tmd
end

-- a kind for one side (kinds are per side: a stance changes them)
local Kinds4 = {}
local function Kind4(r, side, hold, kite)
    local bp = __blueprints[r.uid]
    if not bp then return nil end
    local acu = HasCat(bp, 'COMMAND')
    local names = {}
    if acu then
        for name in (r.enh or {}) do table.insert(names, name) end
        table.sort(names)
    end
    local key = side .. '#' .. r.uid .. '#' .. table.concat(names, ',') .. '#' .. (hold and 'h' or '') .. (kite and 'k' or '')
    local row = Kinds4[key]
    if row then return row end
    local C = R14()
    if acu then
        -- (a commander as round 12's gate has it: its gun with its upgrades, its overcharge with a splash)
        local g = GateKind({ uid = r.uid, enh = r.enh })
        if not g then return nil end
        row = { g[1], g[2], g[3], g[4], g[5], g[6], g[7], g[8], g[9], 0, w = {} }
        local n = table.getn(g.w) / 9
        for j = 1, n do
            for q = 1, 9 do table.insert(row.w, g.w[(j - 1) * 9 + q]) end
            table.insert(row.w, (g.splash or {})[j] or 0)
            table.insert(row.w, 1)
            table.insert(row.w, 0)
        end
        row.indirect, row.acu = g.indirect, true
    else
        local d, ph = bp.Defense or {}, bp.Physics or {}
        local sh = d.Shield or {}
        local w, indirect, tmd = Weapons4(bp, r.uid)
        local air = HasCat(bp, 'AIR') and HasCat(bp, 'MOBILE')
        local speed, accel = ph.MaxSpeed or 0, ph.MaxAcceleration or 10
        if air then
            speed, accel = (bp.Air or {}).MaxAirspeed or speed, 10
        end
        local rad = math.max(bp.SizeX or 1, bp.SizeZ or 1) / 2
        row = {
            (bp.Economy or {}).BuildCostMass or 0, math.max(1, d.MaxHealth or 1), d.RegenRate or 0, sh.ShieldMaxHealth or 0,
            sh.ShieldRegenRate or 0, speed, accel, rad, Data.Stop[r.uid] or Data.Default.stop, 0,
            w = w,
        }
        row.indirect, row.air = indirect, air
        if air and C.airStop and not Data.Stop[r.uid] then row[9] = C.airStop end
        if HasCat(bp, 'SHIELD') and (sh.ShieldSize or 0) / 2 > 2 * rad then
            row.bubble = (sh.ShieldSize / 2) * (C.bubbleR or 1)
            row.recharge = sh.ShieldRechargeTime or 0
        end
        if tmd then row.tmd = tmd end
    end
    if HasCat(bp, 'STRUCTURE') then
        row[6] = 0
        row.structure = true
    end
    if not row.air and row[6] > 0 then
        if hold then row[6] = 0 end
        if kite and not hold then row[10] = C.kite or 0.9 end
    end
    row.id, row.side = r.uid, side
    row.air = row.air and 1 or 0
    Kinds4[key] = row
    return row
end

-- the hit share of shooter kind s at target kind t, with R14's corrections
local function Share4(s, t)
    local C = R14()
    local pair = (C.pair or {})[s.id .. ' ' .. t.id]
    if pair then return pair end
    if s.acu then return kGate.acuShare end
    local v
    if s.structure then
        v = C.pdShare or kGate.pdShare
    else
        v = Data.Pair[s.id .. ' ' .. t.id] or Data.Shooter[s.id]
        if not v then v = s.indirect and Data.Default.indirect or Data.Default.direct end
    end
    if t.air == 1 then
        v = (C.vsAir or {})[s.id] or C.vsAirDefault or v
    elseif t[6] == 0 then
        -- (at what never moves: buildings, a held unit)
        if s.indirect then v = v * (C.vsStillIndirect or 1) else v = v * (C.vsStillDirect or 1) end
    end
    return v * ((C.mult or {})[s.id] or 1)
end

-- records for live units, flyers included (ships left out): where they stand now
function SeenAll(units)
    local out = {}
    for _, u in (units or {}) do
        if not Gone(u) and not EntityCategoryContains(categories.NAVAL, u) then
            local x, z = PosOf(u)
            local shield = 0
            if u.MyShield and not Gone(u.MyShield) then
                local ok, v = pcall(function() return u.MyShield:GetHealth() end)
                if ok and v then shield = v end
            end
            table.insert(out, { uid = u:GetUnitId(), x = x, z = z, hp = u:GetHealth(), shield = shield, enh = Upgrades(u) })
        end
    end
    return out
end

-- the simulator's input (units, kinds, shares, masses)
function Input4(ours, theirs, opts)
    opts = opts or {}
    local st = opts.stance or {}
    local kinds, index, units, mass = {}, {}, {}, { 0, 0 }
    local function add(side, list, stance)
        for _, r in list do
            local hold = stance == 'hold' or r.hold == true
            local kite = stance == 'kite' or r.kite == true
            local k = Kind4(r, side, hold, kite)
            if k then
                if not index[k] then
                    table.insert(kinds, k)
                    index[k] = table.getn(kinds)
                end
                table.insert(units, side)
                table.insert(units, index[k])
                table.insert(units, r.x)
                table.insert(units, r.z)
                table.insert(units, math.min(k[2], r.hp or k[2]))
                table.insert(units, r.shield or k[4])
                mass[side + 1] = mass[side + 1] + k[1]
            end
        end
    end
    add(0, ours, st.ours)
    add(1, theirs, st.theirs)
    local shares = {}
    local K = table.getn(kinds)
    for i = 1, K do
        for j = 1, K do
            local v = Share4(kinds[i], kinds[j])
            table.insert(shares, v)
            table.insert(shares, v)
        end
    end
    return units, kinds, shares, mass
end

function Fight(ours, theirs, opts)
    local fast = rawget(_G, 'ReforgedFast')
    if not (fast and fast.Battle4) then return nil end
    opts = opts or {}
    local units, kinds, shares, mass = Input4(ours, theirs, opts)
    if mass[1] <= 0 or mass[2] <= 0 then return nil end
    local lo, lt, d0, d1, secs, byKind = fast.Battle4(units, kinds, shares, { seconds = opts.seconds or 60, dt = opts.dt or 0.1 })
    return lo, lt, mass[1], mass[2], secs, d0, d1, byKind, kinds
end
