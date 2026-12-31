-- Reforged AI: maps where no land way leads to an enemy (ours, round 22, 2026-12-29; the level flags r22Isle, r22IsleAir
-- and r22IsleNuke). Written for this project; nothing of it comes from another AI.
--
-- Why: 15 of the 46 installed maps have starts not joined by land. The army stayed at home there, as it should, but the
-- whole income still went into it: 392, 582 and 347 land units, 347,000 mass, and 38 aircraft at 50 minutes on SCMP_005
-- (yx_ND), 989 land units and no winner on SCMP_032 (yx_NA). Whether there is a way was asked of the commander, who walks
-- on the sea bed, and was true on every one of those maps.
--   r22Isle      the answer from the first unit that walks on land only, for each living enemy (Look). No way to any of
--                them: st.landPath is false, and the income goes into the air: two or three land factories, the others air,
--                their steps (TechWant), fighters and bombers (AirOrder), a land army only for what comes ashore (LandTurn).
--   r22IsleAir   the bombers as one force (Air): it stays at home until what is known of their anti-air says that it kills
--                what it is sent at: a commander first, which ends that enemy's game, else the building worth most for what
--                it costs. The fighters go with it when they outweigh theirs. A scout looks at the place before.
--   r22IsleNuke  a launcher and its missile once the income carries them, onto the commander's place (Nuke).
-- Over a narrow water (the nearest enemy's start, Foes, under K.wide away) only the launcher and its missile come on top of the
-- usual game: with the income in the air as well, SCMP_032 (282 between the starts) from start 1 against LOUD was lost four
-- times of seven, the usual game none of seven (army 6,300 against 29,200 at 35:00 on the same seed). st.isle.on: no way by
-- land; st.isle.air: and the water is wide.
-- One enemy with a way by land is enough for all of it to stay off: the army goes there first. When he is beaten and only
-- enemies over the water are left, it comes on.
-- Fair: only what our side has seen (threat.lua's memory), and the starts, which every player knows.
-- Lists in entity-id order, no dice, no clock: every PC gives the same orders.

K = {
    look = 30, again = 300, sure = 2,     -- (a no counts when it was said twice, `look` apart; a yes at once)
    nearHome = 150,                       -- the one who is asked stands this near home
    wide = 450,
    landFac = 2, landFacRich = 3, rich = 120, landFacMore = 4, landPer = 2500,
    landShare = 0.03, landMost = 4000, landFloor = 500, landOdds = 1.4, landNear = 280,
    fightShare = 0.15, fightMost = 0.65, fightOdds = 1.3, fightFloor = 250, hitShare = 0.35,
    t1Bombers = 5,
    warFrom = 2500, warFor = 1800,
    holdAt = 40, bodyFar = 160,
    shoreAt = 600, shoreShare = 0.5, shoreR = 150, shoreFar = 280, shoreAA = 0.3,
    shipR = 90, shipFor = 200, shipOff = 70, dryNear = 14,
    sky = 0.8, skyMost = 0.65, airEnergy = 25,
    engTop = 8, engOne = 45,
    shareLow = 0.15, shareSome = 0.3,
    air2At = 26, air3At = 55, land3At = 80, upFrom = 45,
    think = 20,
    wingOn = 400, stationFor = 2400,
    hit = 0.6,                            -- of the bombs dropped, those that hit
    aaHit = 0.45,                         -- of what their anti-air could do in the time, what it does
    killBlind = 2.5,
    risk = 0.15,                          -- of the force, lost on a raid with nothing seen on the way; then as the last ones went
    kill = 1.25,                          -- the bombs that arrive over what the target can take
    aaR = 75, foeAge = 900, fighterSecs = 12,
    least = 900,                          -- (mass) no attack with less
    raid = 0.7,                           -- a building is worth going for when the loss foretold is under so much of its worth
    list = 12,
    outMost = 1500,                       -- ticks: an attack that has done nothing for so long goes home
    scoutEvery = 450,
    nukeInc = 130, nukeEnergy = 4000, missileEnergy = 4500, nukeMore = 350, nukeMost = 3, nukeHands = 20, nukePer = 10, nukePrio = 14.4, nukeWalk = 900,
    nukeIncBy = 100, nukeArmy = 8000,     -- over a narrow water: from this income, once so much of an army stands
    nukeLate = 21000,                     -- ... and none begun after 35:00: LOUD's anti-missile silo is begun from 34:00 to 50:00 on
                                          -- SCMP_032. Begun by 32:39 the missile decided 21 of 27 games, after 37:00 none of 5
    nukeArmyLate = 40000,                 -- ... but by who has such an army (four armies each for himself: begun 36:35, all three
                                          -- others beaten by 55:14, xbc_g_ff)
    nukeSoon = 0.7,                       -- the energy for it is built from this part of the income on
    nukeFoes = 0.7,                       -- no launcher is begun with this much of our army's weight of theirs near us
    acuFor = 600, acuFar = 100,
    nukeAside = 20,
    nukeTeam = 900,                       -- a commander an ally has just fired at: another first
    nukeCover = 95,                       -- (an anti-missile silo of theirs seen this near a place: not there)
    nukeR = 32, nukeLeast = 12000,        -- a place without their commander is worth a missile with so much mass round it
}

local Dist = VDist2
local function Ground(x, z) return { x, GetTerrainHeight(x, z), z } end
local function Surface(x, z) return { x, GetSurfaceHeight(x, z), z } end
local function Gone(u) return (not u) or u.Dead or u:BeenDestroyed() end
local function Clock(t) return string.format('%d:%02d', math.floor(t / 600), math.mod(math.floor(t / 10), 60)) end
local function Say(st, text) LOG(string.format('Reforged isle army %d: %s %s', st.index, Clock(st.tick), text)) end

local function State(st)
    local I = st.isle
    if not I then
        I = { on = false, air = false, way = {}, no = {}, tick = -9999, acu = {}, looks = {}, said = 0, n = { out = 0, home = 0, kill = 0 } }
        st.isle = I
    end
    return I
end

-- is there no land way to any enemy left?
function On(st) return (st.isle and st.isle.on) and true or false end

-- ---- the way ----------------------------------------------------------------------------------------------------------
local Walks = {}
local function WalksOnly(u)
    local uid = u:GetUnitId()
    if Walks[uid] == nil then Walks[uid] = (((__blueprints[uid] or {}).Physics or {}).MotionType == 'RULEUMT_Land') end
    return Walks[uid]
end

-- one of ours near home that walks on land only: the first there is
local function Walker(st)
    local cat = categories.MOBILE * categories.LAND - categories.ENGINEER - categories.COMMAND
    for _, u in (st.brain:GetListOfUnits(cat, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() >= 1 and WalksOnly(u) then
            local x, _, z = u:GetPositionXYZ()
            if Dist(x, z, st.x, st.z) <= K.nearHome then return u end
        end
    end
end

-- (campaign.lua's Reach: a place under a building is a no to the engine, so sixteen places round it are asked too)
local function Reach(u, x, z)
    if u:CanPathTo(Ground(x, z)) then return true end
    for _, r in { 15, 30 } do
        for i = 0, 7 do
            local a = i * math.pi / 4
            if u:CanPathTo(Ground(x + math.cos(a) * r, z + math.sin(a) * r)) then return true end
        end
    end
    return false
end

-- the enemies' starts that count: the living ones', and with r22Dead a fallen one's whose units an ally of it has (threat.lua's
-- T.fell): the base still stands there. (r24v_x4, X1MP_004: army 2, 314 away, fell at 41:05 and army 4 got its 176 units; only
-- army 4's own start 530 away was counted, the water was a wide one and the income went into the air.)
local function Foes(st)
    local T = st.L.r22Dead and st.cmd and st.cmd.T
    if not T or not T.forget then return st.enemies end
    local out, fell = {}, T.fell or {}
    for _, e in st.enemies do table.insert(out, e) end
    for i, b in ipairs(ArmyBrains) do
        if i ~= st.index and IsEnemy(st.index, i) and not ArmyIsCivilian(i) and b:IsDefeated() then
            local heir = i
            for n = 1, table.getn(ArmyBrains) do if fell[heir] then heir = fell[heir] end end   -- (the ally may have fallen since)
            -- (nil: he lives, or fell a moment ago and the memory does not know yet; false: nobody has them)
            if fell[heir] == nil then
                local x, z = b:GetArmyStartPos()
                table.insert(out, { index = i, x = x, z = z })
            end
        end
    end
    return out
end

-- once a step of the economy: asked until each enemy has a yes. (Asked of the commander the answer was a yes on SCMP_001,
-- 005, 032 and X1MP_004, and campaign.lua, which asks one of the body, knew better only from 8:00 on)
function Look(st)
    local I = State(st)
    if st.L.r22Look then Tell = true end
    if st.tick - I.tick < K.look then return end
    I.tick = st.tick
    if not st.enemies[1] then return end
    -- (the Survival modes: the wave army has no base and no commander at its start, and its waves land by us: a missile and bombers
    -- would go at an empty place while the land army is kept small)
    if import('/moho64ui/reforged/campaign.lua').NoBase() then return end
    local foes = Foes(st)
    -- (round 43, ways.lua, r43Way: a no from the map itself in the first seconds, believed until a real unit says otherwise)
    if st.L.r43Way then
        I.guess = I.guess or {}
        for _, e in foes do
            if I.guess[e.index] == nil and not I.way[e.index] then
                local ok, j = pcall(import('/moho64ui/reforged/ways.lua').Joined, st.x, st.z, e.x, e.z)
                if not ok then WARN('Reforged isle army ' .. tostring(st.index) .. ': ' .. tostring(j)) j = true end
                if j ~= nil then
                    I.guess[e.index] = j
                    LOG(string.format('Reforged isle army %d: %s the map says: %s by land to army %d', st.index, Clock(st.tick), j and 'a way' or 'no way', e.index))
                    if not j then
                        I.asked = I.asked or {}
                        I.asked[e.index], I.no[e.index] = K.sure, st.tick
                    end
                end
            end
        end
    end
    local ask = false
    for _, e in foes do
        if not I.way[e.index] and st.tick - (I.no[e.index] or -9999) >= (((I.asked or {})[e.index] or 0) >= K.sure and K.again or 0) then ask = true end
    end
    local u = ask and Walker(st)
    if u then
        for _, e in foes do
            if not I.way[e.index] then
                if Reach(u, e.x, e.z) then
                    I.way[e.index] = true
                    LOG(string.format('Reforged isle army %d: %s a way by land to army %d', st.index, Clock(st.tick), e.index))
                else
                    I.asked = I.asked or {}
                    I.asked[e.index] = (I.asked[e.index] or 0) + 1
                    I.no[e.index] = st.tick
                end
            end
        end
    end
    -- (every one of them: beyond doubt none can be walked to)
    local all, any = true, false
    for _, e in foes do
        any = true
        if I.way[e.index] or ((I.asked or {})[e.index] or 0) < K.sure then all = false end
    end
    if not any then return end
    local best
    for _, e in foes do
        local d = Dist(e.x, e.z, st.x, st.z)
        if not best or d < best then best = d end
    end
    -- (r22Types, types.lua: with no army on land allowed there is no way by land either; with no aircraft allowed nothing goes into the air)
    local on = all or (st.r22types and st.r22types.noLand and not st.r22types.noAir) or false
    -- (nor with only tier-1 bombers allowed: AirOrder makes five of them and then nothing, the factories stood idle all game)
    local air = on and best >= K.wide and not (st.r22types and (st.r22types.noAir or st.r22types.noBomb)) or false
    if on == I.on and air == I.air then return end
    I.on = on
    if air ~= I.air then
        I.air = air
        if air then I.was, st.landPath = st.landPath, false elseif I.was ~= nil then st.landPath = I.was end
        -- (over in the middle of an attack: nobody runs it any more, and its fighters are the wing's again, ai.lua R19Wing, which
        -- left them out for the rest of the game)
        if not air then
            I.goal = nil
            for _, u in (st.brain:GetListOfUnits(st.cats.fightAir, false) or {}) do
                if not Gone(u) and u.R22Escort then u.R22Escort, u.ReforgedPatrol, u.R22Goal = nil, nil, nil end
            end
        end
    end
    Say(st, not on and 'there is a way by land again' or string.format((all and 'no way by land to any enemy' or 'no army on land allowed') .. ', the nearest %.0f away: %s', best, air and 'the income goes into the air' or best >= K.wide and 'no aircraft or only tier-1 bombers allowed, the usual game' or 'a narrow water, the usual game and a missile'))
end

-- ---- what an aircraft and an anti-air gun do ----------------------------------------------------------------------------
local Arms = {}
Tell = false   -- (TEST ONLY: ReforgedTuning's r22Look logs them)
local function Has(t, what)
    for _, v in (t or {}) do if type(v) == 'string' and string.find(v, what, 1, true) then return true end end
    return false
end

-- { hp, speed, bomb: what one pass drops on the ground, aa: damage a second at aircraft, aaR: its reach, shield, shieldR }
local function Arm(uid)
    local a = Arms[uid]
    if a then return a end
    local bp = __blueprints[uid] or {}
    local def = bp.Defense or {}
    a = { hp = def.MaxHealth or 1, speed = math.max(5, (bp.Air or {}).MaxAirspeed or 10), bomb = 0, aa = 0, aaR = 0,
        shield = (def.Shield or {}).ShieldMaxHealth or 0, shieldR = ((def.Shield or {}).ShieldSize or 0) / 2 }
    local bomber, hits = false, false
    local mt = (bp.Physics or {}).MotionType
    a.cross = mt ~= 'RULEUMT_Land' and mt ~= 'RULEUMT_None'
    for _, c in (bp.Categories or {}) do if c == 'BOMBER' then bomber, hits = true, true elseif c == 'GROUNDATTACK' then hits = true elseif c == 'MASSEXTRACTION' then a.mex = true elseif c == 'ANTIMISSILE' then a.anti = true elseif c == 'TECH3' then a.t3 = true elseif c == 'NUKE' then a.nuke = true end end
    a.anti = a.anti and a.t3 and mt == 'RULEUMT_None' or false   -- (a strategic missile defence)
    for _, w in (bp.Weapon or {}) do
        local d = (w.Damage or 0) + (w.DoTPulses and w.DoTPulses > 1 and (w.Damage or 0) * (w.DoTPulses - 1) or 0)
        if d > 0 and w.WeaponCategory ~= 'Death' and w.Label ~= 'DeathWeapon' and w.Label ~= 'DeathImpact' and not w.ManualFire then
            local racks = w.RackFireTogether and table.getn(w.RackBones or {}) or 1
            local shots = math.max(1, (w.MuzzleSalvoSize or 1) * math.max(1, racks))
            local rate = w.RateOfFire or 1
            local caps = w.FireTargetLayerCapsTable or {}
            if Has(caps, 'Air') then
                a.aa = a.aa + d * shots * rate
                a.aaR = math.max(a.aaR, w.MaxRadius or 0)
            end
            if Has({ caps.Air }, 'Land') and (hits or not Has(caps, 'Air')) then
                -- (a bomber drops once a pass; a gunship stands over it: ten seconds of its fire)
                a.bomb = a.bomb + (bomber and d * shots or d * shots * rate * 10)
            end
        end
    end
    Arms[uid] = a
    if Tell then LOG(string.format('ISLE arm %s hp %.0f speed %.0f bomb %.0f aa %.0f reach %.0f shield %.0f', uid, a.hp, a.speed, a.bomb, a.aa, a.aaR, a.shield)) end
    return a
end

-- ---- the factories ----------------------------------------------------------------------------------------------------
-- land factories: the engineers, the anti-air and those who meet what comes ashore
-- (one more for each K.landPer that comes ashore: three of them held 2,600 mass against 22,500 of hover tanks, xb_hLX5)
function LandFactories(st)
    local near = st.isle and st.isle.near or 0
    return (((st.massIn or 0) >= K.rich) and K.landFacRich or K.landFac) + math.min(K.landFacMore, math.floor(near / K.landPer))
end

-- (eco/factories.lua Jobs) the factories wanted in all, and the kind of the next: one count for both kinds, `n` by the income,
-- all that stand, are part-built or on their way in it. (Each kind was filled up to the full count of its own: 63 on +95 at
-- 39:00, 36 on +55, the usual game had 16 and 17 there, xbr_L322, xb_wL32b)
function Factories(st, land, air, n)
    local least = LandFactories(st)
    -- (land factories from before the answer came stand idle, LandTurn: they spend nothing and do not count. X1MP_009: six by 5:11)
    -- (round 43, r43Few: no more than the income keeps at work. SCMP_001 to 12:00: 14 factories of ours on 81 of income, M28AI's three on
    -- 112, the rest of its mass in extractors)
    if st.L.r43Few then
        local inc = (st.eco and st.eco.grow and st.eco.grow.b and st.eco.grow.b.prod) or st.massIn or 0
        n = math.min(n, least + math.max(1, math.floor(inc / (st.L.r43_per or 30))) + ((st.massRatio or 0) > 0.7 and st.tick > 3000 and 1 or 0))
    end
    n = n + math.max(0, land - least)
    st.isle.facs = string.format('factories %d land %d air of %d', land, air, n)
    if land < 1 or (land < least and air >= 2) then return math.max(n, land + air + 1), 'landFactory' end
    return n, 'airFactory'
end

-- the factories' next step (eco/grow.lua TechWant asks; C: eco/factories.lua's census): the first of tier 2 by land as
-- everywhere, for its engineers; then the air, to tier 3 at once; then the others after it as the units' share asks
function TechWant(st, C, inc, G)
    local GK = G.K
    local landUp, airUp, up1, up2 = 0, 0, 0, 0
    for i = 1, table.getn(C.upgrading) do
        local r = C.upgrading[i]
        if r.air then
            airUp = airUp + 1
            if r.tech == 1 then up1 = up1 + 1 else up2 = up2 + 1 end
        else landUp = landUp + 1 end
    end
    local a1, a2, a3 = C.airTier[1] - up1, C.airTier[2] - up2, C.airTier[3]
    local land2 = C.landTier[2] + C.landTier[3]
    if land2 == 0 and landUp == 0 and C.landTier[1] >= 1 and (inc >= GK.t2At or st.tick >= GK.t2By) then return 'land2' end
    if a2 + a3 + airUp == 0 and a1 >= 1 and inc >= K.air2At then return 'air2' end
    if a3 == 0 and up2 == 0 and a2 >= 1 and inc >= K.air3At then return 'air3' end
    if C.landTier[3] == 0 and landUp == 0 and C.landTier[2] >= 1 and (a3 > 0 and inc >= GK.t3At or inc >= K.land3At) then return 'land3' end
    if inc < K.upFrom or a2 + a3 == 0 then return nil end
    local need = G.UnitNeed(st)
    local have = (a2 + up1) * GK.oDraw[2] + (a3 + up2) * GK.oDraw[3]
    local at = 1
    for i = 1, table.getn(GK.oUp) do if inc >= GK.oUp[i] then at = at + 1 end end
    if (st.massRatio or 0) >= GK.oUpStore then at = at + 1 end
    if up1 + up2 >= at then return nil end
    -- (with the tier-3 one standing the tier-2 ones follow it: a strategic bomber is what decides)
    if have < need or (st.massRatio or 0) > 0.7 then
        if a3 > 0 and a2 > 0 then return 'airs3' end
        if a1 > 0 then return 'airs2' end
    elseif a3 > 0 and a2 > 0 and up2 == 0 then return 'airs3' end
    return nil
end

local Costs = {}
local function Cost(uid)
    local c = Costs[uid]
    if not c then
        c = (((__blueprints[uid] or {}).Economy) or {}).BuildCostMass or 0
        Costs[uid] = c
    end
    return c
end

local function MassOf(st, cat)
    local m, n = 0, 0
    for _, u in (st.brain:GetListOfUnits(cat, false) or {}) do
        if not Gone(u) then m, n = m + Cost(u:GetUnitId()), n + 1 end
    end
    return m, n
end

-- what of theirs is near home and can come over the water or is ashore already (xb_aN32: 40,000 mass counted that stood on
-- its own shore 280 away)
local function Near(st)
    local I = State(st)
    if not I.nearTick or st.tick - I.nearTick >= 10 then
        I.nearTick = st.tick
        local near = 0
        local T = st.cmd and st.cmd.T
        if T then
            for _, id in T.order do
                local m = T.mem[id]
                if m.land and m.mobile and m.uid and not m.naval and not m.command then
                    local d = Dist(m.x, m.z, st.x, st.z)
                    if d <= K.landNear and (Arm(m.uid).cross or d <= 80) then
                        -- (nearer to us than to their starts: with 284 between the starts their whole army counted, 20,000 to
                        -- 49,000, and no bomber was built, X1MP_005, xb_kLX5)
                        local ours = true
                        for _, e in st.enemies do if Dist(m.x, m.z, e.x, e.z) < d then ours = false break end end
                        if ours then near = near + m.land * (m.hp or 1) end
                    end
                end
            end
        end
        I.near = near
    end
    return I.near
end

-- what of theirs near us can cross the water weighs more than our army: the units' share is the usual one for K.warFor and the
-- land factories make the army in every turn (LandTurn)
function War(st)
    local I = st.isle
    if not (I and I.air) then return false end
    if I.warTick ~= st.tick then
        I.warTick = st.tick
        local near = Near(st)
        if near >= K.warFrom and near > (MassOf(st, st.cats.landArmy)) then
            if not I.warUntil or st.tick > I.warUntil then Say(st, string.format('%.0f of theirs near us can cross the water: the land army first', near)) end
            I.warUntil = st.tick + K.warFor
        end
        I.war = I.warUntil and st.tick <= I.warUntil or false
    end
    return I.war
end

-- (eco/grow.lua Threat, its scale: 0 none to speak of, 1 as strong as we are)
-- and what flies against us: the most seen at once against our fighters and anti-air (8 to 30 aircraft against LOUD's 48 to
-- 76 from 14:00 to 20:00 on SCMP_005, 27,600 mass of extractors away from home lost by 28:00, xb_bL05)
function Threat(st)
    local near = Near(st)
    local land = near >= 200 and math.min(1.5, near / math.max(1, (MassOf(st, st.cats.landArmy)))) or 0
    local I = st.isle
    if I.skyTick ~= st.tick then
        I.skyTick = st.tick
        local peak = st.r19 and st.r19.peak or 0
        -- (only while fighters are short of what is wanted)
        I.sky = peak >= 400 and (I.fMass or 0) < (I.fWant or 1) and math.min(K.skyMost, K.sky * peak / math.max(1, (MassOf(st, st.cats.fighter)) + (MassOf(st, st.cats.antiAir)))) or 0
    end
    return math.max(land, I.sky)
end

-- the units' share of the income (eco/grow.lua ArmyShare): little until a strategic bomber can be built, but for the fighters
-- and the few on land that are short. (Kept at 0.3 to 0.5 while nothing was there to order: the mass store stood 60 to 100%
-- full from 9:00 to 18:00 on SCMP_005 and the upgrades were refused, +114 at 20:00 against +213 in the base game, xb_dN05)
function MissileFirst(st)
    local I = st.isle
    return (st.L.r22IsleNuke and I and I.loading and (st.massRatio or 0) < 0.3) and true or false
end
function Share(st, v)
    local I = State(st)
    if War(st) then return v end
    if MissileFirst(st) and Threat(st) <= 0.3 then return math.min(v, K.shareSome) end
    if (I.top or 1) >= 3 or Threat(st) > 0.3 then return v end
    if (I.fMass or 0) < (I.fWant or 1) or (I.landHas or 0) < (I.landWant or 1) then return math.min(v, K.shareSome) end
    return math.min(v, K.shareLow)
end

-- is it energy that is short, with mass in plenty? Then no extractor goes up. (24 of them at once on X1MP_009, the mass store
-- full from 15:00 and the energy store empty, the air factories paused, 171 tier-1 generators, one tier-3 engineer, 9
-- aircraft at 34:00 with an income of 1,011, xb_fNX9)
function EnergyBound(st)
    return (st.massRatio or 0) >= 0.75 and (st.energyRatio or 1) < 0.5
end

-- which engineer a factory makes now: 0 none, nil the usual rule. The higher tiers up to K.engTop of each whatever the count;
-- tier 1 to K.engOne once a factory of a higher tier stands
function EngTier(st, ftech, E, handNow)
    if ftech >= 2 then
        if E.done[ftech] + E.making[ftech] + handNow[ftech] < K.engTop then return ftech end
        return nil
    end
    if (E.done[2] + E.done[3] > 0) and E.done[1] + E.making[1] + handNow[1] >= K.engOne then return 0 end
    return nil
end

-- may a land factory make a unit of the army? A share of what was made, and as many as meet what is seen near home
function LandTurn(st, A)
    local I = State(st)
    if War(st) then return true end
    if I.landTick ~= st.tick then
        I.landTick = st.tick
        local near = Near(st)
        local S = A.AirSee(st)
        local want = math.min(K.landMost, K.landFloor + K.landShare * (S.made or 0)) + K.landOdds * near
        I.landWant, I.landHas = want, MassOf(st, st.cats.landArmy)
    end
    return I.landHas < I.landWant
end

-- an air factory's turn (ai.lua Factories): the fighters by theirs and by our own bombers, else a bomber
function AirOrder(st, A, f)
    local I = State(st)
    local S = A.AirSee(st)
    if I.airTick ~= st.tick then
        I.airTick = st.tick
        I.fMass, I.fN = MassOf(st, st.cats.fighter)
        I.sMass, I.sN = MassOf(st, st.cats.striker)
        local all = I.fMass + I.sMass
        I.fWant = math.max(K.fightFloor, K.fightShare * all, K.fightOdds * S.fight + K.hitShare * S.hit)
        I.fWant = math.min(I.fWant, K.fightMost * all + 600)
        I.top = 1
        for _, a in st.factories do
            if not Gone(a) and a:GetFractionComplete() >= 1 and EntityCategoryContains(categories.AIR, a) then I.top = math.max(I.top, A.Fact(a:GetUnitId()).tech) end
        end
    end
    if not A.MayUnit(st) then return true end
    local tech = A.Fact(f:GetUnitId()).tech
    local fid, sid = A.Best(st, f, 'fighter'), A.Best(st, f, 'striker')
    -- (a tier-1 interceptor is worth nothing once theirs are of tier 3, ai.lua R19AirOrder: 28 of them against 10)
    local old = fid and A.Fact(fid).tech < 2 and S.asf and st.tick - S.asf <= 3000
    if fid and not old and I.fMass < I.fWant and A.Order(st, f, 'fighter') then
        I.fMass = I.fMass + A.Fact(fid).mass
        return true
    end
    -- (small bombers for what lies off the shore: AtShore)
    if sid and A.Fact(sid).tech < 3 and st.L.r22IsleAir and (I.near or 0) >= K.shoreAt and (I.small or 0) < K.shoreShare * I.near then
        if A.Order(st, f, 'striker') then I.small = (I.small or 0) + A.Fact(sid).mass end
        return true
    end
    -- (the missile has its part of the income by the units' share, MissileFirst: a rule that no aircraft was ordered beside it or
    -- while something was near the shore left the factories idle for minutes, 4 aircraft on +153 to +230 with 18 factories,
    -- xbr_e11n)
    if sid and (A.Fact(sid).tech >= 2 or (I.top < 2 and I.sN < K.t1Bombers)) then
        -- (two tiers under the best: that factory waits for its step)
        if A.Fact(sid).tech >= I.top - 1 and A.Order(st, f, 'striker') then
            I.sMass, I.sN = I.sMass + A.Fact(sid).mass, I.sN + 1
        end
        return true
    end
    return true
end

-- their guns at aircraft and their shields as known now, once a step: 500 units remembered and forty targets were 20,000 passes
local function Guns(st)
    local I = State(st)
    if I.gunTick == st.tick then return I.guns end
    local T, list = st.cmd.T, {}
    for _, id in T.order do
        local m = T.mem[id]
        if m.uid and not m.air and ((not m.mobile) or st.tick - m.tick <= K.foeAge) then
            local a = Arm(m.uid)
            local aa = (a.aa > 0 and m.aa) and a.aa * (m.hp or 1) or 0
            if aa > 0 or a.shield > 0 then table.insert(list, { x = m.x, z = m.z, aa = aa, r = a.aaR + 5, shield = a.shield, shieldR = a.shieldR + 3 }) end
        end
    end
    I.guns, I.gunTick = list, st.tick
    return list
end

-- their anti-air on the way from (fx, fz) to (x, z), as damage done to who flies it at `speed`: before the bombs fall,
-- and on the way out; the shields over the place
local function Meets(st, fx, fz, x, z, speed)
    local dx, dz = x - fx, z - fz
    local len2 = math.max(1, dx * dx + dz * dz)
    local len = math.sqrt(len2)
    local first, all, shield = 0, 0, 0
    for _, m in Guns(st) do
        if m.aa > 0 then
            local r = m.r
            local f = ((m.x - fx) * dx + (m.z - fz) * dz) / len2
            local off = Dist(m.x, m.z, fx + dx * f, fz + dz * f)
            if off < r then
                local half = math.sqrt(r * r - off * off)
                local at = f * len
                local a0, a1 = math.max(0, at - half), math.min(len, at + half)
                local d = m.aa * K.aaHit / speed
                if a1 > a0 then first = first + d * (a1 - a0) end
                if at + half > 0 and at - half < len + r then all = all + d * 2 * half end
            end
        end
        if m.shield > 0 and Dist(m.x, m.z, x, z) <= m.shieldR then shield = shield + m.shield end
    end
    return first, all, shield
end

-- a force: how many, their health, what one pass drops, their speed, their mass and middle
local function Force(units)
    local F = { n = 0, hp = 0, bomb = 0, speed = 0, mass = 0, x = 0, z = 0 }
    for _, u in units do
        local a = Arm(u:GetUnitId())
        local x, _, z = u:GetPositionXYZ()
        F.n, F.hp, F.bomb, F.speed, F.mass = F.n + 1, F.hp + u:GetHealth(), F.bomb + a.bomb, F.speed + a.speed, F.mass + Cost(u:GetUnitId())
        F.x, F.z = F.x + x, F.z + z
    end
    if F.n > 0 then F.speed, F.x, F.z = F.speed / F.n, F.x / F.n, F.z / F.n end
    return F
end

-- what their fighters take of the force: those seen lately, twelve seconds of their fire, less by as much as ours hold them
local function Fighters(st, wing)
    local T = st.cmd.T
    local d, theirs, ours = 0, 0, 0
    for _, id in T.order do
        local m = T.mem[id]
        if m.air and m.mobile and m.uid and st.tick - m.tick <= K.foeAge then
            local a = Arm(m.uid)
            if a.aa > 0 then
                d = d + a.aa * (m.hp or 1)
                theirs = theirs + m.air * (m.hp or 1)
            end
        end
    end
    for _, u in wing do ours = ours + Cost(u:GetUnitId()) * u:GetHealth() / math.max(1, u:GetMaxHealth()) end
    local left = theirs > 0 and math.max(0, 1 - ours / (1.2 * theirs)) or 0
    return d * K.aaHit * K.fighterSecs * left, theirs, ours
end

-- does the force kill what can take `need` there? the share of it that arrives, the bombs over the need, the loss in mass
local function Foretell(st, F, x, z, need, flyers)
    local first, all, shield = Meets(st, F.x, F.z, x, z, F.speed)
    local arrive = math.max(0, 1 - (first + flyers) / math.max(1, F.hp))
    local drop = F.bomb * K.hit * arrive
    -- (never less than what the last attacks cost: foretold 0, 4 of 5 strategic bombers lost over one extractor, 7,251
    -- mass, and three raids like it before the force was large enough for the commander, xb_bN32)
    local part = math.max((all + flyers) / math.max(1, F.hp), State(st).risk or K.risk)
    return arrive, drop / math.max(1, need + shield), F.mass * math.min(1, part), shield
end

-- ---- our commander and their submarines ----------------------------------------------------------------------------------
-- (commander.lua.) A torpedo reaches who stands in the water and nobody on land: with ships of theirs near, his seat and every
-- place he is sent to is dry ground (DryPlace, asked by SeatOf and R12Go), and out of the water he goes at once (Dry). (Seven
-- tier-1 submarines took 14,000 of health off him in two minutes and a half, 36 tanks and a hundred of our units round him, and
-- the game with him at 26:14: SCMP_008, xb_kL08.) All his other rules go on: the flight from damage, the missiles, the leash.
local function Dryness(x, z) return GetTerrainHeight(x, z) - GetSurfaceHeight(x, z) end
local function DryAt(st, x, z)
    if x < 12 or z < 12 or x > st.mapW - 12 or z > st.mapH - 12 then return false end
    for _, c in { { 0, 0 }, { 3, 0 }, { -3, 0 }, { 0, 3 }, { 0, -3 } } do
        if Dryness(x + c[1], z + c[2]) < -0.05 then return false end
    end
    return true
end
-- the dry place while ships are near, else nil
function DryPlace(st)
    local I = st.isle
    if I and I.on and st.L.r22Dry and I.dryX then return I.dryX, I.dryZ end
    return nil
end
-- a place he is sent to: itself when it is dry or no ship is near
function DryGoal(st, x, z)
    local dx, dz = DryPlace(st)
    if not dx or DryAt(st, x, z) then return x, z end
    return dx, dz
end
-- true: he is on his way out of the water
function Dry(st, acu, ax, az)
    local I = State(st)
    if st.tick - (I.shipTick or -9999) >= 10 then
        I.shipTick = st.tick
        local ships, near = {}, nil
        for _, u in (st.brain:GetUnitsAroundPoint(categories.NAVAL * categories.MOBILE, Ground(ax, az), K.shipR, 'Enemy') or {}) do
            if not Gone(u) then
                I.shipSeen = st.tick
                local x, _, z = u:GetPositionXYZ()
                if table.getn(ships) < 12 then table.insert(ships, { x = x, z = z }) end
                if I.dryX and Dist(x, z, I.dryX, I.dryZ) < K.shipOff * 0.7 then near = true end
            end
        end
        if not I.shipSeen or st.tick - I.shipSeen > K.shipFor then
            I.dryX, I.dryNo = nil, nil
            return false
        end
        -- (the nearest dry place K.shipOff from every ship, by him and by home; else the one farthest from them. Looked for again
        -- when a ship comes near it, once in ten seconds)
        if (not I.dryX or near) and st.tick - (I.dryLook or -9999) >= 100 then
            I.dryLook = st.tick
            local best, bestV
            for r = 0, 14 do
                for k = 0, (r == 0) and 0 or 15 do
                    local a = k * math.pi / 8
                    local x, z = ax + math.cos(a) * r * 6, az + math.sin(a) * r * 6
                    if DryAt(st, x, z) then
                        local off = 999
                        for _, s in ships do off = math.min(off, Dist(s.x, s.z, x, z)) end
                        local v = math.min(off, K.shipOff) - 0.25 * r * 6 - 0.25 * Dist(x, z, st.x, st.z)
                        if (not best or v > bestV) and acu:CanPathTo(Ground(x, z)) then best, bestV = { x, z }, v end
                    end
                end
            end
            if best then
                if not I.dryX then Say(st, string.format('ships of theirs by the commander: his place is dry ground at %.0f,%.0f, %.0f away', best[1], best[2], Dist(ax, az, best[1], best[2]))) end
                I.dryX, I.dryZ = best[1], best[2]
            end
        end
    end
    if not I.dryX or DryAt(st, ax, az) then return false end
    -- (a build of his own by the dry place is finished)
    if (acu:IsUnitState('Building') or acu:IsUnitState('Repairing')) and Dist(ax, az, I.dryX, I.dryZ) <= K.dryNear then return false end
    if st.tick - (I.dryTick or -9999) >= 40 or acu:IsIdleState() then
        I.dryTick = st.tick
        acu.ReforgedGo = st.tick
        IssueClearCommands({ acu })
        IssueMove({ acu }, Ground(I.dryX, I.dryZ))
    end
    return true
end

-- ---- where their commanders are -----------------------------------------------------------------------------------------
-- (threat.lua forgets a unit unseen for a minute and a half; a commander at home stays about where it was)
local function Commanders(st, I)
    local T = st.cmd.T
    for _, id in T.order do
        local m = T.mem[id]
        if m.command and m.army then
            local c = I.acu[m.army] or {}
            I.acu[m.army] = c
            c.away = nil
            c.x, c.z, c.tick, c.unit, c.hp = m.x, m.z, m.tick, m.unit, (m.hp or 1) * ((m.stats and m.stats.maxHp) or 12000)
            if not Gone(c.unit) then c.dead = nil end
        end
    end
    -- (a game that goes on without him: seen to die, or gone when his place was looked at since. Missiles and bombers went on at
    -- the place of a commander who was dead)
    for i = 1, table.getn(ArmyBrains) do
        local c = I.acu[i]
        if c and c.unit and not c.dead and Gone(c.unit) and (st.tick - c.tick <= 30 or (I.looks[i] or -9999) > c.tick + 30) then c.dead = true end
    end
end

-- (where he was seen in the last K.acuFor; after that his start: LOUD's stands 6 to 37 from it all game. A missile at a place a
-- minute old missed him by 60, xbc_f1_32_2618, and five went at outlying buildings because a scout had not found him where he
-- had last stood, xb_wL32a. Far from his start: where he was)
local function Look2(st, I, e)
    local c = I.acu[e.index]
    if c and c.x and (st.tick - c.tick <= K.acuFor or not c.away and Dist(c.x, c.z, e.x, e.z) > K.acuFar) then return c.x, c.z, c.hp, c end
    return e.x, e.z, 13000, c
end

-- a scout over the place of each enemy's commander in turn; an attack goes nowhere that was not looked at
local function Scout(st, I)
    for _, e in st.enemies do
        local x, z = Look2(st, I, e)
        if (st.brain:GetNumUnitsAroundPoint(categories.ALLUNITS, Ground(x, z), 45, 'Ally') or 0) > 0 then I.looks[e.index] = st.tick end
        if (st.brain:GetNumUnitsAroundPoint(categories.ALLUNITS, Ground(x, z), 20, 'Ally') or 0) > 0 then
            -- (one of ours over the place and he is not there: nothing to go for until he is seen again)
            local c = I.acu[e.index]
            if c and c.tick < st.tick then c.away = true elseif not c then I.acu[e.index] = { away = true, tick = -9999 } end
        end
    end
    if I.scout and Gone(I.scout) then I.scout = nil end
    if I.scoutTick and st.tick - I.scoutTick < (I.look and 60 or I.scout and K.scoutEvery or 150) then return end
    local e, oldest
    for _, o in st.enemies do
        local t = I.looks[o.index] or -9999
        if not oldest or t < oldest then e, oldest = o, t end
    end
    if I.look then for _, o in st.enemies do if o.index == I.look then e = o end end end
    if not e then return end
    for _, u in (st.brain:GetListOfUnits(st.cats.airScout, false) or {}) do
        -- (a missile waits for the sight of him: one after the other, each once)
        if not Gone(u) and u:GetFractionComplete() >= 1 and not (I.look and u.R22Sent == I.nukeWait) then
            if I.look then u.R22Sent = I.nukeWait end
            local x, z = Look2(st, I, e)
            I.scout, I.scoutTick = u, st.tick
            IssueClearCommands({ u })
            IssueMove({ u }, Surface(x, z))
            if Dist(x, z, e.x, e.z) > 40 then IssueMove({ u }, Surface(e.x, e.z)) end
            -- (he was not there: a round over their base. Five missiles went at buildings and decided nothing, xb_wL32a)
            local c = I.acu[e.index]
            if c and c.away then
                for i = 0, 5 do
                    local a = i * math.pi / 3
                    IssueMove({ u }, Surface(math.max(10, math.min(st.mapW - 10, e.x + math.cos(a) * 75)), math.max(10, math.min(st.mapH - 10, e.z + math.sin(a) * 75))))
                end
            end
            IssueMove({ u }, Surface(st.x, st.z))
            return
        end
    end
end

-- ---- the attack ---------------------------------------------------------------------------------------------------------
-- the best to go for now: { kind, x, z, unit or id, need, ... }, or nil
local function Choose(st, I, F, flyers)
    local T = st.cmd.T
    local best, bestV
    I.why = nil
    for _, e in st.enemies do
        local x, z, hp, c = Look2(st, I, e)
        local seen = math.max(c and c.tick or -9999, I.looks[e.index] or -9999)
        -- (under water no bomb reaches it)
        local deep = GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) > 4
        local arrive, over, loss, shield = Foretell(st, F, x, z, hp, flyers)
        if not I.why or over > I.whyOver then
            I.whyOver = over
            I.why = string.format('army %d commander at %.0f,%.0f (%.0f health, %.0f shields, looked at %.0f s ago%s): %.0f%% arrive, bombs %.2f of the need, loss %.0f', e.index, x, z, hp, shield, (st.tick - seen) / 10, deep and ', under water' or '', arrive * 100, over, loss)
        end
        -- (not looked at for long: only with twice the bombs; he stays at home, but his anti-air grows. xb_aN32: no scout
        -- came back from there after 23:00 and the whole force stood waiting for one)
        if not (c and (c.away or c.dead)) and not deep and over >= (st.tick - seen <= 1200 and K.kill or K.killBlind) and (not bestV or over > bestV) then
            best, bestV = { kind = 'commander', army = e.index, x = x, z = z, need = hp, over = over, loss = loss }, over
        end
    end
    if best then return best end
    -- (else a building: the dearest first, by what the memory holds; `list` of them are looked at)
    local list = {}
    for _, id in T.order do
        local m = T.mem[id]
        if m.eco and not m.mobile and m.uid and m.army and not ArmyBrains[m.army]:IsDefeated() then
            local worth = Cost(m.uid)
            if Arm(m.uid).mex then worth = worth * 2 + 300 end
            table.insert(list, { m = m, v = worth / (Dist(m.x, m.z, F.x, F.z) + 200), worth = worth, i = table.getn(list) })
        end
    end
    table.sort(list, function(a, b)
        if a.v ~= b.v then return a.v > b.v end
        return a.i < b.i
    end)
    for i = 1, math.min(K.list, table.getn(list)) do
        local q = list[i]
        local need = ((q.m.stats and q.m.stats.maxHp) or 2000) * (q.m.hp or 1)
        local arrive, over, loss = Foretell(st, F, q.m.x, q.m.z, need, flyers)
        local gain = q.worth - loss / K.raid
        if over >= 1 and gain > 0 then
            local v = gain / (Dist(q.m.x, q.m.z, F.x, F.z) + 200)
            if not bestV or v > bestV then best, bestV = { kind = 'building', id = q.m.id, army = q.m.army, x = q.m.x, z = q.m.z, need = need, over = over, loss = loss, uid = q.m.uid }, v end
        end
    end
    return best
end

local function Strike(st, I, units, wing, tick)
    local g = I.goal
    -- (seen: the unit itself; else the place)
    local target
    if g.kind == 'commander' then
        local c = I.acu[g.army]
        if c and c.x then
            g.x, g.z = c.x, c.z
            if tick - c.tick <= 10 and not Gone(c.unit) then target = c.unit end
        end
    else
        local m = st.cmd.T.mem[g.id]
        if m and tick - m.tick <= 10 and not Gone(m.unit) then target = m.unit end
    end
    local again = g.given ~= (target and 'unit' or 'place') or Dist(g.gx or -99, g.gz or -99, g.x, g.z) > 8
    local go = {}
    for _, u in units do if again or u:IsIdleState() or u.R22Goal ~= g.n then u.R22Goal = g.n table.insert(go, u) end end
    if go[1] then
        IssueClearCommands(go)
        if target then IssueAttack(go, target) else IssueAttack(go, Ground(g.x, g.z)) end
        if again then g.given, g.gx, g.gz = target and 'unit' or 'place', g.x, g.z end
    end
    local fly = {}
    for _, u in wing do if u.R22Goal ~= g.n or u:IsIdleState() then u.R22Goal = g.n table.insert(fly, u) end end
    if fly[1] then
        IssueClearCommands(fly)
        IssueAggressiveMove(fly, Surface(g.x, g.z))
    end
end

local function Stat(st, name)
    local s = st.brain:GetArmyStat(name, 0)
    return (s and s.Value) or 0
end

local function Home(st, I, units, wing, why)
    I.n.home = I.n.home + 1
    Say(st, string.format('the bombers come home (%s): %d left of %d; killed %.0f, lost %.0f while out', why, table.getn(units), I.sent or 0, Stat(st, 'Enemies_MassValue_Destroyed') - (I.k0 or 0), Stat(st, 'Units_MassValue_Lost') - (I.l0 or 0)))
    if (I.sent or 0) > 0 then I.risk = 0.5 * (I.risk or K.risk) + 0.5 * (1 - table.getn(units) / I.sent) end
    I.goal, I.rest = nil, st.tick + 200
    if units[1] then
        IssueClearCommands(units)
        IssueMove(units, Surface(st.gx, st.gz))
    end
    for _, u in wing do u.R22Escort, u.ReforgedPatrol, u.R22Goal = nil, nil, nil end
    if wing[1] then
        IssueClearCommands(wing)
        IssueMove(wing, Surface(st.gx, st.gz))
    end
end

-- the bombers under tier 3 at what of theirs lies near home on the water or has come ashore: no tank of ours gets at hover
-- artillery on the water. (12 to 28 of it shelled the base from 21:00 to 29:00 with 56 units of ours at home, X1MP_005,
-- xb_oLX5.) `units`: all our bombers; gives back those it did not take
local function AtShore(st, I, units)
    local rest, small, mass = {}, {}, 0
    for _, u in units do
        local uid = u:GetUnitId()
        if Arm(uid).t3 or u.R22Out and I.goal and u.R22Out == I.goal.trip then table.insert(rest, u) else
            table.insert(small, u)
            mass = mass + Cost(uid)
        end
    end
    I.small = mass
    if (Near(st)) < K.shoreAt or not small[1] then
        for _, u in small do u.R22Shore = nil table.insert(rest, u) end
        return rest
    end
    -- (where: the one of theirs with the most round it, the nearer to home the better)
    -- (further out than K.shoreR: raiders at our far extractors, nearer to us than to their starts and with little anti-air
    -- by them. 22 hover tanks took the extractors from 18:00 to 24:00 with 67 units of ours at home, SCMP_032, xb_tK32)
    local T, list, guns = st.cmd.T, {}, {}
    for _, id in T.order do
        local m = T.mem[id]
        if m.aa and table.getn(guns) < 30 and Dist(m.x, m.z, st.x, st.z) <= K.shoreFar + 40 then table.insert(guns, m) end
        if m.land and m.mobile and m.uid and not m.naval and not m.command and st.tick - m.tick <= 200 and table.getn(list) < 30 then
            local d = Dist(m.x, m.z, st.x, st.z)
            local ok = d <= K.shoreR
            if not ok and d <= K.shoreFar and Arm(m.uid).cross then
                ok = true
                for _, e in st.enemies do if Dist(m.x, m.z, e.x, e.z) < d then ok = false break end end
            end
            if ok then table.insert(list, { x = m.x, z = m.z, m = m.land * (m.hp or 1), d = d }) end
        end
    end
    local best, bestV
    for i = 1, table.getn(list) do
        local a, v = list[i], 0
        for k = 1, table.getn(list) do if Dist(a.x, a.z, list[k].x, list[k].z) <= 15 then v = v + list[k].m end end
        v = v / (a.d + 60)
        if a.d > K.shoreR then
            local aa = 0
            for _, w in guns do if Dist(w.x, w.z, a.x, a.z) <= 40 then aa = aa + w.aa end end
            if aa > K.shoreAA * mass then v = 0 end
        end
        if v > 0 and (not bestV or v > bestV) then best, bestV = a, v end
    end
    if not best then
        for _, u in small do u.R22Shore = nil table.insert(rest, u) end
        return rest
    end
    local go = {}
    if not I.shX or Dist(best.x, best.z, I.shX, I.shZ) > 25 then I.shX, I.shZ, I.shN = best.x, best.z, (I.shN or 0) + 1 end
    for _, u in small do
        if u.R22Shore ~= I.shN or u:IsIdleState() then
            u.R22Shore, u.R22Home = I.shN, nil
            table.insert(go, u)
        end
    end
    if go[1] then
        IssueClearCommands(go)
        IssueAggressiveMove(go, Surface(I.shX, I.shZ))
    end
    return rest
end

-- in place of ai.lua's Strike, each step of the army
function Air(st, A)
    if not (st.cmd and st.cmd.T) then return end
    local I = State(st)
    local tick = st.tick
    if tick - (I.airStep or -9999) < K.think then return end
    I.airStep = tick
    Commanders(st, I)
    Scout(st, I)
    local units, wing = {}, {}
    for _, u in (st.brain:GetListOfUnits(st.cats.strikeAir, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() >= 1 then table.insert(units, u) end
    end
    units = AtShore(st, I, units)
    for _, u in (st.brain:GetListOfUnits(st.cats.fightAir, false) or {}) do
        if not Gone(u) and u:GetFractionComplete() >= 1 then table.insert(wing, u) end
    end
    if I.goal then
        -- (who came after it left waits at home for the next)
        local out, esc = {}, {}
        for _, u in units do if u.R22Out == I.goal.trip then table.insert(out, u) end end
        for _, u in wing do if u.R22Escort then table.insert(esc, u) end end
        local g = I.goal
        local F = Force(out)
        if F.n == 0 then return Home(st, I, out, esc, 'all lost') end
        local over = false
        if ArmyBrains[g.army]:IsDefeated() then
            over = 'army ' .. g.army .. ' is beaten'
            I.n.kill = I.n.kill + 1
        elseif g.kind == 'building' and not st.cmd.T.mem[g.id] then over = 'done'
        elseif g.kind == 'commander' and I.acu[g.army] and I.acu[g.army].dead then over = 'done' end
        if not over and tick - g.tick > K.outMost then over = 'too long' end
        -- (their fighters and guns as known now: is it still worth it? A commander hurt already takes less)
        local flyers = Fighters(st, esc)
        if not over and (F.n < 0.35 * g.first) and Dist(F.x, F.z, g.x, g.z) > 60 then over = 'too few' end
        if over then
            local nx = Choose(st, I, F, flyers)
            if over ~= 'too few' and over ~= 'too long' and nx then
                nx.trip, nx.first, nx.tick, nx.n = g.trip, F.n, tick, (g.n or 0) + 1
                I.goal = nx
                Say(st, string.format('%s; on to the next: %s of army %d at %.0f,%.0f, bombs %.2f of the need, loss foretold %.0f', over, nx.kind, nx.army, nx.x, nx.z, nx.over, nx.loss))
            else return Home(st, I, out, esc, over) end
        end
        Strike(st, I, out, esc, tick)
        return
    end
    local F = Force(units)
    local flyers, theirs, ours = Fighters(st, wing)
    I.F, I.theirs, I.ours = F, theirs, ours
    if F.mass >= K.least and tick >= (I.rest or 0) then
        local g = Choose(st, I, F, flyers)
        if g then
            I.n.out = I.n.out + 1
            g.trip, g.first, g.tick, g.n = I.n.out, F.n, tick, tick
            I.goal, I.sent, I.k0, I.l0 = g, F.n, Stat(st, 'Enemies_MassValue_Destroyed'), Stat(st, 'Units_MassValue_Lost')
            for _, u in units do u.R22Out = g.trip end
            -- (the fighters go along when theirs fly and ours are a match)
            local esc = {}
            if theirs > 0 and ours >= 0.8 * theirs then
                for _, u in wing do
                    u.R22Escort = true
                    table.insert(esc, u)
                end
            end
            Say(st, string.format('%d bombers (%.0f mass, %.0f a pass) and %d fighters go for the %s%s of army %d at %.0f,%.0f, %.0f away: bombs %.2f of the need, loss foretold %.0f; their fighters %.0f, ours %.0f',
                F.n, F.mass, F.bomb, table.getn(esc), g.kind, g.uid and (' ' .. g.uid) or '', g.army, g.x, g.z, Dist(F.x, F.z, g.x, g.z), g.over, g.loss, theirs, ours))
            Strike(st, I, units, esc, tick)
            return
        end
    end
    -- at home: over the base, among its anti-air
    local far = {}
    for _, u in units do
        local x, _, z = u:GetPositionXYZ()
        if Dist(x, z, st.gx, st.gz) > 45 and (u:IsIdleState() or not u.R22Home) then
            u.R22Home = true
            table.insert(far, u)
        end
    end
    if far[1] then
        IssueClearCommands(far)
        IssueMove(far, Surface(st.gx, st.gz))
    end
end

-- the minute line
function Status(st, A)
    local I = st.isle
    if not (I and I.on) or st.tick - I.said < 600 then return end
    I.said = st.tick
    local F = I.F or { n = 0, mass = 0, bomb = 0 }
    if not I.air then I.landHas = MassOf(st, st.cats.landArmy) end
    local silo = '-'
    for _, u in (I.silos or {}) do
        if not Gone(u) then silo = string.format('%d ammunition, %.0f%% of the next', u:GetNukeSiloAmmoCount(), 100 * (u:GetWorkProgress() or 0)) end
    end
    if I.siloPart and not Gone(I.siloPart) then silo = string.format('%.0f%% built', 100 * I.siloPart:GetFractionComplete()) end
    Say(st, string.format('missiles: %s, fired %d; risk %.2f; %s; bombers %d (%.0f mass, %.0f a pass), fighters %.0f of %.0f wanted (theirs known %.0f); land army %.0f of %.0f; attacks %d, home %d, beaten %d; %s', silo, I.n.nuke or 0, I.risk or K.risk,
        I.goal and string.format('out for the %s of army %d', I.goal.kind, I.goal.army) or 'at home', F.n, F.mass, F.bomb, I.fMass or 0, I.fWant or 0, I.theirs or 0,
        I.landHas or 0, I.landWant or 0, I.n.out, I.n.home, I.n.kill, I.why or '-') .. (I.facs and '; ' .. I.facs or ''))
end

-- where the fighters wait: by the extractor of ours lost last, when little anti-air is known there; else over the base.
-- x, z, and whether the place is another than before (SCMP_005 against LOUD: 23,000 mass of extractors far from home lost
-- from 16:00 to 24:00 to bombers with 52 fighters over the base, five sorties, xb_eL05)
function Station(st, Guns)
    local I = State(st)
    if I.statTick and st.tick - I.statTick < 50 then return I.stX, I.stZ, false end
    I.statTick = st.tick
    local there, list = {}, {}
    for _, m in st.mexes do
        if not Gone(m) and m:GetFractionComplete() >= 1 then
            local x, _, z = m:GetPositionXYZ()
            local key = math.floor(x) .. ':' .. math.floor(z)
            if not there[key] then
                there[key] = true
                table.insert(list, { key = key, x = x, z = z })
            end
        end
    end
    for _, k in (I.mexWas or {}) do
        if not there[k.key] and Dist(k.x, k.z, st.x, st.z) > 60 then I.lostMex = { x = k.x, z = k.z, tick = st.tick } end
    end
    I.mexWas = list
    local x, z = st.x, st.z
    local l = I.lostMex
    if l and st.tick - l.tick <= K.stationFor and Guns(st, l.x, l.z, 45) <= 100 then x, z = l.x, l.z end
    local moved = Dist(x, z, I.stX or st.x, I.stZ or st.z) > 40
    if moved or not I.stX then I.stX, I.stZ = x, z end
    return I.stX, I.stZ, moved
end

-- ---- the strategic missile ------------------------------------------------------------------------------------------------
-- (their anti-air stops a force of bombers when it is thick enough: 100 flak and anti-air sites round a base of 40:00. A
-- missile it does not stop, only a silo of anti-missiles)
local NukeCat, AntiCat

-- is a silo of theirs known that covers the place?
local function Guarded(st, x, z)
    local T = st.cmd and st.cmd.T
    if not T then return false end
    for _, id in T.order do
        local m = T.mem[id]
        if m.uid and not m.mobile and Arm(m.uid).anti and Dist(m.x, m.z, x, z) <= K.nukeCover then return true end
    end
    -- (or one of our missiles was shot down on its way there: Landed)
    for _, d in (st.isle and st.isle.downed or {}) do if Dist(d.x, d.z, x, z) <= K.nukeCover then return true end end
    return false
end

-- has an ally of ours just fired at this army's commander?
local function Shared(st, army)
    local r = ArmyBrains[army].R22Fired
    return r and r.by ~= st.index and st.tick - r.tick < K.nukeTeam and IsAlly(st.index, r.by) or false
end

-- where a missile goes: a commander no silo is known to cover, the one looked at last; else the most mass within its reach
local function NukeAt(st)
    local I = State(st)
    local best, bestT, wait
    for _, e in st.enemies do
        local x, z, _, c = Look2(st, I, e)
        if not (c and c.dead) and not Guarded(st, x, z) then
            local t = c and c.tick or -9999
            -- (one missile fell on his start unseen and he lives: every second blind one falls K.nukeAside nearer the middle of
            -- the map, where he mostly stood when he was seen: 156,332, 155,338 and 163,319 for a start at 144,340. In
            -- xbc_h1_32_5101 the first took 100,000 mass of his base and left him)
            local blind = x == e.x and z == e.z and I.blind and I.blind[e.index] or 0
            if math.mod(blind, 2) == 1 then
                local w, h = GetMapSize()
                local cx, cz = w / 2 - x, h / 2 - z
                local d = math.max(1, math.sqrt(cx * cx + cz * cz))
                x, z = x + cx / d * K.nukeAside, z + cz / d * K.nukeAside
            end
            if Shared(st, e.index) then wait = true
            elseif not bestT or t > bestT then best, bestT = { kind = 'commander', army = e.index, x = x, z = z }, t end
        end
    end
    if best then return best end
    if wait then return nil end   -- (an ally's missile is on its way there)
    local T = st.cmd.T
    local cell, list = {}, {}
    for _, id in T.order do
        local m = T.mem[id]
        if m.uid and not m.mobile and m.army and not ArmyBrains[m.army]:IsDefeated() then
            local key = math.floor(m.x / K.nukeR) * 1000 + math.floor(m.z / K.nukeR)
            local c = cell[key]
            if not c then
                c = { v = 0, x = 0, z = 0, n = 0, army = m.army }
                cell[key] = c
                table.insert(list, c)
            end
            c.v, c.x, c.z, c.n = c.v + Cost(m.uid), c.x + m.x, c.z + m.z, c.n + 1
        end
    end
    local bestV
    for _, c in list do
        if c.v >= K.nukeLeast and (not bestV or c.v > bestV) and not Guarded(st, c.x / c.n, c.z / c.n) then
            best, bestV = { kind = 'base', army = c.army, x = c.x / c.n, z = c.z / c.n }, c.v
        end
    end
    return best
end

local function Built(st, cat)
    local done, part = {}, nil
    for _, u in (st.brain:GetListOfUnits(cat, false) or {}) do
        if not Gone(u) then
            if u:GetFractionComplete() >= 1 then table.insert(done, u) else part = part or u end
        end
    end
    return done, part
end
local function Launchers(st)
    NukeCat = NukeCat or (categories.STRUCTURE * categories.NUKE - categories.EXPERIMENTAL)
    return Built(st, NukeCat)
end

-- where the launcher (or the anti-missile silo) stands: one place, chosen once, kept until nothing can be begun there or two
-- builders came to nothing on it. (Sought anew at every order: 21 begun from 40:20 to 59:52 at a dozen places, none finished,
-- X1MP_005, xb_wLX5b)
local function Site(st, A, I, key, id, cx, cz, ring)
    I.site = I.site or {}
    local s = I.site[key]
    if s and s.id == id and s.fails < 2 and st.brain:CanBuildStructureAt(id, Ground(s.x, s.z)) then return s end
    if s then st.bad[A.Key(s.x, s.z)] = st.tick + 1200 end
    local x, z = A.FindPlace(st, id, cx, cz, 0, ring)
    if not x then return nil end
    s = { id = id, x = x, z = z, fails = 0 }
    I.site[key] = s
    return s
end

-- why has a builder left its job? For the log
local function Left(st, A, b)
    if Gone(b) then return 'is dead' end
    local j, s = b.EcoJob, b.EcoRunUntil and b.EcoRunUntil > st.tick and 'ran from an enemy' or b:IsIdleState() and 'stands idle' or 'left it'
    return s .. (j and ' for ' .. tostring(j.key) or '')
end

-- (eco/defence.lua Jobs, the home zone's: one T3 engineer begins it, a second goes with him, others help it. The missile
-- its silo builds alone, 22% a minute at most with fourteen engineers at it or none: they do not stand there)
function Jobs(st, A, zone, out)
    if not (st.cmd and st.cmd.T) then return end
    local I = State(st)
    NukeCat = NukeCat or (categories.STRUCTURE * categories.NUKE - categories.EXPERIMENTAL)
    AntiCat = AntiCat or (categories.STRUCTURE * categories.ANTIMISSILE * categories.TECH3)
    if not I.nukeTick or st.tick - I.nukeTick >= 50 then
        I.nukeTick = st.tick
        local was, wasN = I.siloPart, table.getn(I.silos or {})
        I.silos, I.siloPart = Launchers(st)
        if was and Gone(was) and table.getn(I.silos) <= wasN then
            Say(st, string.format('the launcher begun is gone at %.0f%%, %d of theirs near it', 100 * (I.partAt or 0), I.partFoes or 0))
        end
        if I.siloPart then
            local x, _, z = I.siloPart:GetPositionXYZ()
            if was ~= I.siloPart then Say(st, string.format('a launcher (%s) is begun at %.0f,%.0f, %.0f s after the order', I.siloPart:GetUnitId(), x, z, (st.tick - (I.nukeEngTick or st.tick)) / 10)) end
            I.partAt, I.partFoes = I.siloPart:GetFractionComplete(), st.brain:GetNumUnitsAroundPoint(categories.MOBILE, Ground(x, z), 60, 'Enemy') or 0
        end
        -- (a commander to fire at, and no missile ready)
        local at = (I.siloPart or I.silos[1]) and NukeAt(st)
        I.loading = at and at.kind == 'commander' and true or false
        for _, u in I.silos do if u:GetNukeSiloAmmoCount() >= 1 then I.loading = false end end
        local b = I.nukeEng
        if b then
            local j = not Gone(b) and b.ReforgedJob
            if I.siloPart then I.nukeEng = nil
            elseif not j or j.kind ~= 'nuke' or not (b.EcoJob and b.EcoJob.key == 'isle:nuke') and st.tick - I.nukeEngTick > 20 then
                local s = I.site and I.site.nuke
                local d = 0
                if s and not Gone(b) then
                    local x, _, z = b:GetPositionXYZ()
                    d = Dist(x, z, s.x, s.z)
                    if d < 25 then s.fails = s.fails + 1 end
                end
                Say(st, string.format('the launcher\'s builder %s after %.0f s, %.0f from the place', Left(st, A, b), (st.tick - I.nukeEngTick) / 10, d))
                I.nukeEng = nil
            end
        end
        -- (one for each enemy at most; the second and third by the income)
        local n, foes = table.getn(I.silos), table.getn(st.enemies)
        local army, near = MassOf(st, st.cats.landArmy), Near(st)
        local want = 0
        I.nukeSoon = false
        local inc = I.air and K.nukeInc or K.nukeIncBy
        -- (late only against more than one enemy: against one, ordered at 42:27 and 48:25 it decided nothing in xbc_n1_32_5106
        -- and xbc_n1_32_2601, and the army without its mass had 28,000 and 9,000 at 60:00. The ten ordered by 32:21 all won)
        local timely = I.air or st.tick <= K.nukeLate and army >= K.nukeArmy or foes > 1 and army >= K.nukeArmyLate
        if (st.massIn or 0) >= K.nukeSoon * inc and (timely or st.tick <= K.nukeLate and army >= K.nukeSoon * K.nukeArmy) and n < 1 then I.nukeSoon = true end
        if (st.massIn or 0) >= inc and (st.topEngineer or 0) >= 3 and timely
            and (near < K.shoreAt or near < K.nukeFoes * army) then
            if (st.energyIn or 0) >= K.nukeEnergy then want = math.min(K.nukeMost, foes, 1 + math.floor((st.massIn or 0) / K.nukeMore)) end
        end
        -- (launchers forbidden by the game's options: generators for 4,200 energy were wanted for one all game, and its job stood
        -- on the board, refused again and again)
        if st.r22types and st.r22types.noNuke then want, I.nukeSoon = 0, false end
        I.nukeNew = not I.siloPart and n < want and NukeAt(st) and true or false
        -- (the job stays while its builder walks there: the income went up and down round K.nukeInc, the job left the list
        -- with it and its builder was free two seconds later: 11 launchers begun and none built, SCMP_032, xb_tL32a)
        if I.nukeEng and not I.siloPart and st.tick - I.nukeEngTick < K.nukeWalk then I.nukeNew = true end
        -- (a launcher of theirs seen: an anti-missile silo of our own before it is loaded)
        I.antis, I.antiPart = Built(st, AntiCat)
        I.antiNew = false
        if not I.antis[1] and not I.antiPart and (st.topEngineer or 0) >= 3 then
            for _, id in st.cmd.T.order do
                local m = st.cmd.T.mem[id]
                if m.uid and Arm(m.uid).nuke and not Arm(m.uid).anti then I.antiNew = true break end
            end
        end
    end
    st.cats.nuke, st.cats.nukeStop = NukeCat, AntiCat
    -- (hands by the income: with 25 of build power two tier-2 engineers took it, a launcher of 15,000 mass was at 30% after
    -- five minutes, and no missile came before the end of the game, xb_cN32, xb_bN32)
    local hands = math.max(5, math.min(K.nukeHands, math.floor((st.massIn or 0) / K.nukePer)))
    local function Job(key, n, tier, prio, Start)
        table.insert(out, { key = key, priority = prio, zone = zone, bp = 12 * n, minTech = tier, x = st.x, z = st.z, maxEngineers = n,
            Start = function(st2, A2, eng)
                if A2.Gone(eng) then return false end
                local ok, res = pcall(Start, st2, A2, eng)
                if not ok then WARN('Reforged isle army ' .. tostring(st2.index) .. ': ' .. key .. ': ' .. tostring(res)) end
                return ok and res and true or false
            end,
            Done = function(st2, A2, eng)
                if A2.Gone(eng) then return true end
                local j = eng.ReforgedJob
                if not j or j.kind ~= 'nuke' then return true end
                if j.on and (A2.Gone(j.on) or j.on:GetFractionComplete() >= 1) then return true end
                if st2.tick - (j.tick or 0) >= 6000 then return true end
                return st2.tick - (j.tick or 0) >= 50 and eng:IsIdleState()
            end })
    end
    if I.antiNew then
        Job('isle:antinuke', 1, 3, K.nukePrio + 0.6, function(st2, A2, eng)
            local id = A2.Best(st2, eng, 'nukeStop')
            local s = id and Site(st2, A2, I, 'anti', id, st2.x, st2.z, 6)
            if not s or not A2.Build(st2, eng, 'nuke', id, s.x, s.z, 600) then return false end
            Say(st2, string.format('a launcher of theirs is seen: an anti-missile silo (%s) ordered at %.0f,%.0f', id, s.x, s.z))
            return true
        end)
    end
    if I.nukeNew then
        Job('isle:nuke', 2, 3, K.nukePrio, function(st2, A2, eng)
            local b = I.nukeEng
            if b and b ~= eng and not Gone(b) and b.ReforgedJob and b.ReforgedJob.kind == 'nuke' then
                IssueClearCommands({ eng })
                IssueGuard({ eng }, b)
                eng.ReforgedJob = { kind = 'nuke', tick = st2.tick }
                return true
            end
            local id = A2.Best(st2, eng, 'nuke')
            -- (behind the start, away from the middle)
            local s = id and Site(st2, A2, I, 'nuke', id, 2 * st2.x - st2.gx, 2 * st2.z - st2.gz, 8)
            if not s or not A2.Build(st2, eng, 'nuke', id, s.x, s.z, 600) then return false end
            I.nukeEng, I.nukeEngTick = eng, st2.tick
            Say(st2, string.format('a launcher (%s) ordered at %.0f,%.0f, income %.0f and %.0f', id, s.x, s.z, st2.massIn or 0, st2.energyIn or 0))
            return true
        end)
    end
    local part = I.siloPart
    if I.antiPart and not Gone(I.antiPart) then part = I.antiPart end
    if part and not Gone(part) and part:GetFractionComplete() < 1 then
        Job('isle:nukehelp', hands, 2, K.nukePrio + 0.1, function(st2, A2, eng)
            if Gone(part) then return false end
            IssueClearCommands({ eng })
            IssueRepair({ eng }, part)
            eng.ReforgedJob = { kind = 'nuke', tick = st2.tick, on = part }
            return true
        end)
    end
end

-- what the silos ask that the books of eco/grow.lua do not see: mass and energy a second. (A missile being built asks 4,900
-- energy; the books said 3,053 asked of 6,160 while the program said 8,105: no generator was wanted for eight minutes with the
-- mass store full and the energy store empty, X1MP_009, xb_wLX9 29:57 to 36:56)
function SiloAsk(st, m, e)
    local I = st.isle
    if not (I and I.on and st.L.r22IsleNuke) or not ((I.silos or {})[1] or (I.antis or {})[1]) then return 0, 0 end
    return math.max(0, (st.brain:GetEconomyRequested('MASS') or 0) * 10 - m), math.max(0, (st.brain:GetEconomyRequested('ENERGY') or 0) * 10 - e)
end

-- (eco/grow.lua EnergyWant) the least energy wanted, and what will be asked beside the rest: a launcher and its missile ask 4,000
-- to 5,000. (Everything but the energy was there from 35:00 on, the launcher begun at 46:16, xbc_d1_32_2601; the store empty
-- from the minute the silo stood, 14% a minute for 22%, xbc_f1_32_2618)
function LeastEnergy(st)
    if not st.L.r22IsleNuke then return 0, 0 end
    return st.isle.nukeSoon and K.nukeEnergy * 1.05 or 0, st.isle.siloPart and K.missileEnergy or 0
end

-- (eco/grow.lua EnergyWant) the energy for the mass that is not spent: with the store nearly full, aircraft ask 20 to 60 energy
-- for each mass, and what the stall manager holds asks nothing. (Mass 100% from 33:00 to 37:00, 45 builders held for energy and
-- no more generators wanted, 8 to 12 aircraft on +330, X1MP_009, xbc_d1_X9_5101)
function Unspent(st, prod, most)
    if not st.isle.air or (st.massRatio or 0) < 0.75 then return 0 end
    return math.min(most, math.max(0, prod - (st.brain:GetEconomyUsage('MASS') or 0) * 10) * K.airEnergy)
end

-- air scouts wanted (ai.lua Factories): more of them for a missile. Fired at his start, not seen, it passed him by six times: he
-- stood 16 to 33 from it. Fired at the sight of him it killed (xbc_k1_32_5103 with no scout left, xbc_h1_32_5101)
function Eyes(st, n)
    local I = st.isle
    if I and I.on and st.L.r22IsleNuke and ((I.silos or {})[1] or I.siloPart and (I.partAt or 0) > 0.5) then return math.max(n, 4), 100 end
    return n, 300
end

-- did the last missile land? One that lands takes dozens of buildings with it; without one it was shot down by a silo not seen,
-- and no other goes to that place. (Two of 12,000 mass each in xbc_n1_32_5103, over a silo standing since 36:52 that no scout saw,
-- and one each in xbc_f1_32_2618 and xbc_g1_32_2618: not one building lost)
local function Structures(st) return st.brain:GetBlueprintStat('Enemies_Killed', categories.STRUCTURE) or 0 end
local function Landed(st, I)
    local s = I.shot
    if not s or st.tick < s.by then return end
    I.shot = nil
    local n = Structures(st) - s.n
    if n < 3 then
        I.downed = I.downed or {}
        table.insert(I.downed, { x = s.x, z = s.z })
    end
    Say(st, string.format('the missile at %.0f,%.0f %s: %.0f buildings gone since', s.x, s.z, n < 3 and 'was shot down' or 'landed', n))
end

-- each step of the army: the launchers load, and fire at what is worth it
function Nuke(st, A)
    if not (st.cmd and st.cmd.T) then return end
    local I = State(st)
    if st.tick - (I.nukeStep or -9999) < 20 then return end
    I.nukeStep = st.tick
    Landed(st, I)
    if not (I.air and st.L.r22IsleAir) then
        Commanders(st, I)
        if (Launchers(st))[1] then Scout(st, I) end
    end
    for _, u in (I.antis or {}) do
        if not Gone(u) and not u.R22Auto then
            u.R22Auto = true
            u:SetAutoMode(true)
        end
    end
    -- (a silo loads by itself while there is something to fire at. Five missiles of 12,000 mass went at outlying buildings with the
    -- commander under an anti-missile silo and decided nothing, xb_wL32a)
    local silos = Launchers(st)
    -- (the launcher lost while its missile waited for the sight of him: the wait is over, or the scouts were kept from every other
    -- place and the next launcher fired without a look)
    if not silos[1] then I.nukeWait, I.look = nil, nil end
    if silos[1] and st.tick - (I.autoTick or -9999) >= 100 then
        I.autoTick = st.tick
        local at = NukeAt(st)
        if not at then for _, e in st.enemies do if Shared(st, e.index) then at = true end end end
        for _, u in silos do
            local on = at and true or false
            if u.R22Auto ~= on then
                u.R22Auto = on
                u:SetAutoMode(on)
            end
        end
    end
    for _, u in silos do
        if u:GetNukeSiloAmmoCount() >= 1 and st.tick - (u.R22Fired or -9999) >= 300 and not I.shot then
            local g = NukeAt(st)
            -- (a commander not seen for half a minute: scouts first, two minutes at most. Two of four missiles went where he had
            -- been, xb_fS05)
            if g and g.kind == 'commander' then
                local c = I.acu[g.army]
                if not c or st.tick - c.tick > 300 then
                    if not I.nukeWait then I.nukeWait, I.scoutTick = st.tick, nil end
                    I.look = g.army
                    if st.tick - I.nukeWait < 1200 then g = nil end
                end
            end
            if g then
                I.nukeWait, I.look = nil, nil
                u.R22Fired = st.tick
                -- (measured from the order to his end: 30 s over 300, 75 s over 1300)
                I.shot = { x = g.x, z = g.z, n = Structures(st), by = st.tick + 300 + 0.6 * Dist(g.x, g.z, st.x, st.z) }
                if g.kind == 'commander' then ArmyBrains[g.army].R22Fired = { tick = st.tick, by = st.index } end
                I.n.nuke = (I.n.nuke or 0) + 1
                if g.kind == 'commander' then
                    local c = I.acu[g.army]
                    I.blind = I.blind or {}
                    I.blind[g.army] = (not c or st.tick - c.tick > K.acuFor) and (I.blind[g.army] or 0) + 1 or 0
                end
                IssueNuke({ u }, Ground(g.x, g.z))
                Say(st, string.format('a strategic missile at the %s of army %d at %.0f,%.0f (%d so far%s)', g.kind, g.army, g.x, g.z, I.n.nuke,
                    g.kind == 'commander' and (I.acu[g.army] and I.acu[g.army].tick > 0 and string.format(', seen %.0f s ago', (st.tick - I.acu[g.army].tick) / 10) or ', never seen') or ''))
            end
        end
    end
end
