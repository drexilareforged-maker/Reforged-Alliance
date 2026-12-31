-- Reforged's Survival mode, the units (ours, 2026-12-19): which unit ids the waves use, as roles by faction and tech
-- tier, what each unit's weapons can hit, and how a SQUAD is put together from a budget. Used by
-- /moho64ui/reforged/survival_sim.lua. Sim only; no state of its own beyond caches; nothing here is random except through
-- the sim's own Random.
--
-- A squad is never one unit type. A land squad has a core (tanks or bots of its tier) and, by stage: mobile AA (from wave
-- 2, so from the first wave in which the players could have aircraft), mobile artillery behind the core (from wave 3),
-- mobile shields (tech 2 on), stealth fields (Cybran) and shield disruptors (Aeon), long-range artillery and snipers,
-- tech 3 heavy assault bots. An experimental comes with an escort squad of its own. An air group is bombers or gunships
-- with fighters to escort them. A naval squad is ships of its tier with AA cover. Units of one faction per squad.
--
-- The tech floor: when a tier has been fully unlocked the lower tier's light units stop coming a few waves later
-- (dropT1, dropT2 in Floors): no tier 1 core, raider or scout after dropT1, no tier 2 core after dropT2; support units
-- (AA, shields, artillery) keep their best tier. Wave 30 never has a light tier 1 raider.

-- A tiers table: [1] = tier 1 ids, [2] = tier 2, [3] = tier 3 (a list of ids; ids a game lacks are removed at the start).
local Land = {
    [1] = {  -- UEF
        raider = { { 'uel0106' }, {}, {} },
        core = { { 'uel0201' }, { 'uel0202', 'uel0203' }, { 'uel0303' } },
        heavy = { {}, {}, { 'xel0305' } },
        arty = { { 'uel0103' }, { 'uel0111' }, { 'uel0304' } },
        lrarty = { {}, {}, { 'xel0306' } },
        aa = { { 'uel0104' }, { 'uel0205' }, { 'uel0205' } },
        shield = { {}, { 'uel0307' }, { 'uel0307' } },
        stealth = { {}, {}, {} }, disrupt = { {}, {}, {} },
        ex = { 'uel0401' },
    },
    [2] = {  -- Aeon
        raider = { { 'ual0106' }, {}, {} },
        core = { { 'ual0201' }, { 'ual0202', 'xal0203' }, { 'ual0303' } },
        heavy = { {}, {}, {} },
        arty = { { 'ual0103' }, { 'ual0111' }, { 'ual0304' } },
        lrarty = { {}, {}, { 'xal0305' } },
        aa = { { 'ual0104' }, { 'ual0205' }, { 'ual0205' } },
        shield = { {}, { 'ual0307' }, { 'ual0307' } },
        stealth = { {}, {}, {} }, disrupt = { {}, {}, { 'dal0310' } },
        ex = { 'ual0401' },
    },
    [3] = {  -- Cybran
        raider = { { 'url0106' }, {}, {} },
        core = { { 'url0107' }, { 'url0202', 'url0203' }, { 'url0303' } },
        heavy = { {}, {}, { 'xrl0305' } },
        arty = { { 'url0103' }, { 'url0111' }, { 'url0304' } },
        lrarty = { {}, {}, {} },
        aa = { { 'url0104' }, { 'url0205' }, { 'url0205' } },
        shield = { {}, {}, {} },
        stealth = { {}, { 'url0306' }, { 'url0306' } }, disrupt = { {}, {}, {} },
        ex = { 'url0402', 'xrl0403' },
    },
    [4] = {  -- Seraphim
        raider = { {}, {}, {} },
        core = { { 'xsl0201' }, { 'xsl0202', 'xsl0203' }, { 'xsl0303' } },
        heavy = { {}, {}, {} },
        arty = { { 'xsl0103' }, { 'xsl0111' }, { 'xsl0304' } },
        lrarty = { {}, {}, { 'xsl0305' } },
        aa = { { 'xsl0104' }, { 'xsl0205' }, { 'xsl0205' } },
        shield = { {}, {}, { 'xsl0307' } },
        stealth = { {}, {}, {} }, disrupt = { {}, {}, {} },
        ex = { 'xsl0401' },
    },
}

local Air = {
    [1] = {
        fighter = { { 'uea0102' }, {}, { 'uea0303' } }, bomber = { { 'uea0103' }, {}, { 'uea0304' } },
        gunship = { {}, { 'uea0203' }, { 'uea0305' } }, torp = { {}, { 'uea0204' }, {} }, ex = {},
    },
    [2] = {
        fighter = { { 'uaa0102' }, { 'xaa0202' }, { 'uaa0303' } }, bomber = { { 'uaa0103' }, {}, { 'uaa0304' } },
        gunship = { {}, { 'uaa0203' }, { 'xaa0305' } }, torp = { {}, { 'uaa0204' }, { 'xaa0306' } }, ex = { 'uaa0310' },
    },
    [3] = {
        fighter = { { 'ura0102' }, {}, { 'ura0303' } }, bomber = { { 'ura0103' }, {}, { 'ura0304' } },
        gunship = { { 'xra0105' }, { 'ura0203' }, { 'xra0305' } }, torp = { {}, { 'ura0204' }, {} }, ex = { 'ura0401' },
    },
    [4] = {
        fighter = { { 'xsa0102' }, { 'xsa0202' }, { 'xsa0303' } }, bomber = { { 'xsa0103' }, {}, { 'xsa0304' } },
        gunship = { {}, { 'xsa0203' }, {} }, torp = { {}, { 'xsa0204' }, {} }, ex = { 'xsa0402' },
    },
}

local Navy = {
    [1] = { core = { { 'ues0103' }, { 'ues0201' }, { 'ues0302' } }, sub = { { 'ues0203' }, { 'xes0102' }, {} },
            aa = { {}, { 'ues0202' }, { 'ues0202' } }, support = { {}, { 'xes0205' }, { 'xes0307' } }, ex = { 'ues0401' } },
    [2] = { core = { { 'uas0103' }, { 'uas0201' }, { 'uas0302' } }, sub = { { 'uas0203' }, { 'xas0204' }, {} },
            aa = { { 'uas0102' }, { 'uas0202' }, { 'uas0202' } }, support = { {}, {}, { 'xas0306' } }, ex = { 'uas0401' } },
    [3] = { core = { { 'urs0103' }, { 'urs0201' }, { 'urs0302' } }, sub = { { 'urs0203' }, { 'xrs0204' }, {} },
            aa = { {}, { 'urs0202' }, { 'urs0202' } }, support = { {}, { 'xrs0205' }, {} }, ex = {} },
    [4] = { core = { { 'xss0103' }, { 'xss0201' }, { 'xss0302' } }, sub = { { 'xss0203' }, {}, { 'xss0304' } },
            aa = { {}, { 'xss0202' }, { 'xss0202' } }, support = { {}, {}, {} }, ex = {} },
}

-- The enemy's sites ("pockets"): by faction, the structure ids. [fix-surv2] tmd (tactical missile defence), smd (strategic missile
-- defence), sam (tech 3 anti-air), hshield (heavy shield): the guards a site gets as the waves unlock the higher tiers.
local Sites = {
    [1] = { arty = 'ueb2302', nuke = 'ueb2305', doom = 'ueb2401', pd = 'ueb2301', aa = 'ueb2204', shield = 'ueb4202',
            tmd = 'ueb4201', smd = 'ueb4302', sam = 'ueb2304', hshield = 'ueb4301' },
    [2] = { arty = 'uab2302', nuke = 'uab2305', doom = 'xab2307', pd = 'uab2301', aa = 'uab2204', shield = 'uab4202',
            tmd = 'uab4201', smd = 'uab4302', sam = 'uab2304', hshield = 'uab4301' },
    [3] = { arty = 'urb2302', nuke = 'urb2305', doom = 'ueb2401', pd = 'urb2301', aa = 'urb2204', shield = 'urb4202',
            tmd = 'urb4201', smd = 'urb4302', sam = 'urb2304', hshield = 'urb4207' },
    [4] = { arty = 'xsb2302', nuke = 'xsb2305', doom = 'xsb2401', pd = 'xsb2301', aa = 'xsb2204', shield = 'xsb4202',
            tmd = 'xsb4201', smd = 'xsb4302', sam = 'xsb2304', hshield = 'xsb4301' },
}
-- (a faction with no game-ender of its own uses the UEF Mavor)

Pools = nil     -- the filtered tables, set by Setup

local Costs = {}
local CapsOf = {}

local function Known(id)
    if Costs[id] ~= nil then return Costs[id] > 0 end
    local ok, bp = pcall(GetUnitBlueprintByName, id)
    local c = ok and bp and bp.Economy and bp.Economy.BuildCostMass
    Costs[id] = (c and c > 0) and c or 0
    return Costs[id] > 0
end
KnownId = Known

function Cost(id)
    Known(id)
    return Costs[id] > 0 and Costs[id] or 100
end

local function FilterTiers(tiers)
    local out = {}
    for t = 1, 3 do
        out[t] = {}
        for _, id in tiers[t] or {} do
            if Known(id) then table.insert(out[t], id) end
        end
    end
    return out
end

local function FilterList(list)
    local out = {}
    for _, id in list or {} do
        if Known(id) then table.insert(out, id) end
    end
    return out
end

-- Pools without the ids this game lacks: Pools.land[f][role][tier], Pools.land[f].ex, Pools.air[f][role][tier], ...
-- more: the units the waves have only with the enemy's surprises on (AddMore; the lobby's option, survival_surprises.lua)
function Setup(more)
    local P = { land = {}, air = {}, navy = {}, sites = Sites }
    for _, kind in { { 'land', Land }, { 'air', Air }, { 'navy', Navy } } do
        for f = 1, 4 do
            P[kind[1]][f] = {}
            for role, tiers in kind[2][f] do
                if role == 'ex' then P[kind[1]][f].ex = FilterList(tiers)
                else P[kind[1]][f][role] = FilterTiers(tiers) end
            end
        end
    end
    Pools = P
    if more then AddMore(More) end
    return P
end

-- More kinds of units for a longer game: the Gatling and the rocket bot, the two fighter-bombers; from minute 40 on the support commanders.
More = { { 'land', 1, 'core', 2, 'del0204' }, { 'land', 3, 'core', 2, 'drl0204' }, { 'air', 1, 'bomber', 2, 'dea0202' }, { 'air', 3, 'bomber', 2, 'dra0202' } }
Late = { { 'land', 1, 'heavy', 3, 'uel0301' }, { 'land', 2, 'heavy', 3, 'ual0301' }, { 'land', 3, 'heavy', 3, 'url0301' }, { 'land', 4, 'heavy', 3, 'xsl0301' } }
function AddMore(rows)
    for _, r in rows do
        local list = Pools[r[1]][r[2]][r[3]][r[4]]
        if Known(r[5]) then table.insert(list, r[5]) end
    end
end

-- ---- what a unit's weapons can hit -------------------------------------------------------------------------------------

local function LayersOf(caps, into)
    for _, str in caps or {} do
        if type(str) == 'string' then
            for word in string.gfind(str, '%a+') do into[word] = true end
        end
    end
end

-- Caps(id) = { ground = { Land, Water, Seabed, Sub: bool }, torpedo = bool (a weapon of the Anti Navy kind), aa = bool,
-- range = longest range of a weapon that fires at the ground, aaRange }
function Caps(id)
    if CapsOf[id] then return CapsOf[id] end
    local c = { ground = {}, torpedo = false, aa = false, range = 0, aaRange = 0, direct = 0 }
    local ok, bp = pcall(GetUnitBlueprintByName, id)
    if ok and bp then
        for _, w in bp.Weapon or {} do
            local cat = w.WeaponCategory
            local only = tostring(w.TargetRestrictOnlyAllow or '')
            local layers = {}
            LayersOf(w.FireTargetLayerCapsTable, layers)
            local range = w.MaxRadius or 0
            if cat == 'Anti Air' or (only == 'AIR' and cat ~= 'Bomb') then
                if cat ~= 'Death' then c.aa = true; if range > c.aaRange then c.aaRange = range end end
            elseif cat == 'Death' or cat == 'Defense' or cat == 'Teleport' or cat == 'Kamikaze' then
                -- (not a weapon against the players' things)
            else
                for l, _ in layers do
                    if l ~= 'Air' then c.ground[l] = true end
                end
                if cat == 'Anti Navy' then c.torpedo = true end
                if range > c.range then c.range = range end
                if cat == 'Direct Fire' or cat == 'Direct Fire Naval' or cat == 'Direct Fire Experimental' then
                    if range > c.direct then c.direct = range end
                end
            end
        end
    end
    CapsOf[id] = c
    return c
end

-- whether a unit of this id can damage something standing in `layer` ('Land', 'Water', 'Seabed', 'Sub'): a structure on
-- the sea floor (or a submarine) takes damage only from torpedoes and the like, whatever the layer table of a bomb says
function CanHit(id, layer)
    local c = Caps(id)
    if layer == 'Seabed' or layer == 'Sub' then return c.torpedo end
    return c.ground[layer] == true
end

-- ---- tiers and the floor ---------------------------------------------------------------------------------------------------

-- the waves at which the tiers unlock, by the difficulty's tier factor
function Unlocks(diff)
    local f = diff.tiers
    local t2 = math.max(2, math.floor(4 * f + 0.5))
    local t3 = math.max(t2 + 3, math.floor(10 * f + 0.5))
    local ex = math.max(t3 + 5, math.floor(20 * f + 0.5))
    return { t1 = 1, t2 = t2, t3 = t3, ex = ex, dropT1 = t3 + 4, dropT2 = ex + 4 }
end

-- the tier of the best core unit a wave may use (1..3; 4 = experimentals too)
function Stage(U, w)
    if w >= U.ex then return 4 elseif w >= U.t3 then return 3 elseif w >= U.t2 then return 2 end
    return 1
end

-- tier weights of a wave's squads, { [1] = .., [2] = .., [3] = .. }, the floor applied
function TierWeights(U, w)
    local t = {
        math.max(1, 8 - w * 0.6),
        w >= U.t2 and math.min(6, (w - U.t2 + 1) * 1.2) or 0,
        w >= U.t3 and math.min(8, (w - U.t3 + 1) * 1.0) or 0,
    }
    if w >= U.dropT1 then t[1] = 0 end
    if w >= U.dropT2 then t[2] = 0 end
    if t[1] + t[2] + t[3] <= 0 then t[3] = 1 end
    return t
end

-- ---- picking ---------------------------------------------------------------------------------------------------------------

local function Pick(list)
    if not list or not list[1] then return nil end
    return list[Random(1, table.getn(list))]
end

-- the best list of ids of `role` at a tier of at most `t` (and not below `lowest`); nil when none
local function Best(T, role, t, lowest)
    local tiers = T[role]
    if not tiers then return nil end
    for k = t, lowest or 1, -1 do
        if tiers[k] and tiers[k][1] then return tiers[k], k end
    end
    return nil
end

-- the factions with a core unit at tier t (or higher)
local function FactionsWith(kind, role, t)
    local list = {}
    for f = 1, 4 do
        local T = Pools[kind][f]
        if T[role] then
            for k = t, 3 do
                if T[role][k] and T[role][k][1] then table.insert(list, f); break end
            end
        end
    end
    return list
end

function RandomFaction(kind, role, t)
    local list = FactionsWith(kind, role, t)
    if not list[1] then return nil end
    return list[Random(1, table.getn(list))]
end

-- ---- squads ----------------------------------------------------------------------------------------------------------------

-- The mass shares of a land squad's roles, by core tier. A role the faction lacks at that tier gives its share to the core.
local LandShares = {
    [1] = { core = 0.60, raider = 0.10, arty = 0.14, aa = 0.16 },
    [2] = { core = 0.46, arty = 0.14, aa = 0.13, shield = 0.10, stealth = 0.07, lrarty = 0.05, heavy = 0.05 },
    [3] = { core = 0.34, heavy = 0.14, arty = 0.12, lrarty = 0.08, aa = 0.10, shield = 0.08, stealth = 0.05, disrupt = 0.09 },
}

-- Fills a squad: { kind = 'land', faction = f, tier = t, members = { { id, count, role } } }. `mass` is what it may
-- spend. w is the wave (AA from wave 2, artillery from wave 3). S.unl are the unlocks.
function LandSquad(S, f, t, mass, w)
    local T = Pools.land[f]
    local U = S.unl
    -- (from the second wave after tech 2: a few fighters fly with the squad and guard it)
    local coverMass = 0
    if t >= 2 and w >= U.t2 + 1 and Pools.air[f] and Pools.air[f].fighter then
        coverMass = mass * 0.08
        mass = mass - coverMass
    end
    local shares = LandShares[t] or LandShares[3]
    if S.rsRoles then   -- (rsurv_waves.lua: a siege wave has more of some roles)
        local more = {}
        for role, share in shares do more[role] = share * (S.rsRoles[role] or 1) end
        shares = more
    end
    -- the roles this squad has, with their lists
    local have = {}
    local floorT1 = w >= U.dropT1
    local lowestCore = 1
    if floorT1 then lowestCore = 2 end
    if w >= U.dropT2 then lowestCore = 3 end
    local function Role(role, share, lowest)
        local list, tier = Best(T, role, t, lowest or 1)
        if list then table.insert(have, { role = role, list = list, tier = tier, share = share }) end
    end
    Role('core', shares.core, math.min(lowestCore, t))
    if shares.raider and not floorT1 and w < U.t2 + 3 then Role('raider', shares.raider, 1) end
    if shares.heavy and w >= U.t3 then Role('heavy', shares.heavy, 3) end
    if shares.arty and w >= (U.artyFrom or 3) then Role('arty', shares.arty, floorT1 and 2 or 1) end
    if shares.lrarty and t >= 3 then Role('lrarty', shares.lrarty, 3) end
    if shares.aa and w >= 2 then Role('aa', shares.aa, floorT1 and 2 or 1) end
    if shares.shield and t >= 2 then Role('shield', shares.shield, 2) end
    if shares.stealth and t >= 2 then Role('stealth', shares.stealth, 2) end
    if shares.disrupt and t >= 3 then Role('disrupt', shares.disrupt, 3) end
    local core = have[1]
    if not core then return nil end
    local sum = 0
    for _, r in have do sum = sum + r.share end
    local members, spent = {}, 0
    for i, r in have do
        local id = Pick(r.list)
        local c = Cost(id)
        local want = mass * r.share / sum
        local n = math.floor(want / c + 0.5)
        if r.role == 'aa' then
            n = math.max(n, mass >= 2000 and 2 or 1)
            -- (not more AA than a third of the core's count)
        elseif r.role == 'shield' or r.role == 'stealth' or r.role == 'disrupt' then
            if mass < 2500 then n = math.min(n, 1) end
            if mass >= 4000 then n = math.max(n, 1) end
        elseif r.role == 'lrarty' or r.role == 'heavy' then
            if mass < 3000 then n = 0 end
        end
        if r.role ~= 'core' and n > 0 then
            table.insert(members, { id = id, count = n, role = r.role, tier = r.tier })
            spent = spent + n * c
        end
    end
    -- the core takes the rest; two kinds of core unit when it is big
    local rest = math.max(mass - spent, mass * 0.25)
    local kinds = rest > 3500 and table.getn(core.list) > 1 and 2 or 1
    local picked = {}
    for k = 1, kinds do
        local id
        for tries = 1, 6 do
            id = Pick(core.list)
            if not picked[id] then break end
        end
        if picked[id] then break end
        picked[id] = true
        local n = math.floor(rest / kinds / Cost(id))
        if n > 0 then table.insert(members, 1, { id = id, count = n, role = 'core', tier = core.tier }) end
    end
    if not members[1] or members[1].role ~= 'core' then
        local id = Pick(core.list)
        table.insert(members, 1, { id = id, count = 1, role = 'core', tier = core.tier })
    end
    -- never more artillery than core, and the AA as a rule at most the core's count
    local coreN = 0
    for _, m in members do if m.role == 'core' or m.role == 'heavy' then coreN = coreN + m.count end end
    for _, m in members do
        if m.role == 'arty' and m.count > coreN then m.count = coreN end
        if m.role == 'aa' and m.count > math.max(2, coreN) then m.count = math.max(2, coreN) end
    end
    if coverMass > 0 then
        local list, tier = Best(Pools.air[f], 'fighter', t, floorT1 and 2 or 1)
        if list then
            local id = Pick(list)
            local n = math.floor(coverMass / Cost(id) + 0.5)
            if n >= 2 then table.insert(members, { id = id, count = math.min(n, 12), role = 'cover', tier = tier, air = true }) end
        end
    end
    return { kind = 'land', faction = f, tier = t, members = members }
end

-- an experimental with its escort: { kind = 'land', faction, ex = id, members = escort members }
function ExSquad(S, f, w, escortMass)
    local T = Pools.land[f]
    if not T.ex or not T.ex[1] then return nil end
    local id = Pick(T.ex)
    local sq = LandSquad(S, f, 3, escortMass, w)
    if not sq then sq = { kind = 'land', faction = f, tier = 3, members = {} } end
    sq.ex = id
    sq.tier = 4
    return sq
end

local AirShares = {
    [1] = { attack = 0.70, fighter = 0.30 },
    [2] = { attack = 0.68, fighter = 0.32 },
    [3] = { attack = 0.62, fighter = 0.38 },
}

-- an air group: bombers / gunships, with fighters to escort them
function AirSquad(S, f, t, mass, w)
    local T = Pools.air[f]
    local U = S.unl
    local floorT1 = w >= U.dropT1
    local lowest = floorT1 and 2 or 1
    local shares = AirShares[t] or AirShares[3]
    local attackRoles = {}
    local function Add(role, share)
        local list, tier = Best(T, role, t, lowest)
        if list then table.insert(attackRoles, { role = role, list = list, tier = tier, share = share }) end
    end
    if t >= 3 then Add('bomber', 0.45); Add('gunship', 0.55)
    elseif t == 2 then Add('gunship', 0.6); Add('bomber', 0.4)
    else Add('bomber', 0.7); Add('gunship', 0.3) end
    -- (a tier 3 bomber group with no tier 3 gunship in this faction: bombers alone, and the other way)
    if S.torpedoTargets and t >= 2 then Add('torp', 0.3) end
    local fighters, ftier = Best(T, 'fighter', t, lowest)
    if not attackRoles[1] then return nil end
    local sum = 0
    for _, r in attackRoles do sum = sum + r.share end
    local members = {}
    local attackMass = fighters and mass * shares.attack or mass
    for _, r in attackRoles do
        local id = Pick(r.list)
        local n = math.floor(attackMass * r.share / sum / Cost(id) + 0.5)
        if n > 0 then table.insert(members, { id = id, count = n, role = r.role, tier = r.tier }) end
    end
    if not members[1] then
        local r = attackRoles[1]
        table.insert(members, { id = Pick(r.list), count = 1, role = r.role, tier = r.tier })
    end
    if fighters then
        local id = Pick(fighters)
        local n = math.max(2, math.floor(mass * shares.fighter / Cost(id) + 0.5))
        table.insert(members, { id = id, count = n, role = 'fighter', tier = ftier })
    end
    return { kind = 'air', faction = f, tier = t, members = members }
end

local NavyShares = {
    [1] = { core = 0.62, sub = 0.20, aa = 0.18 },
    [2] = { core = 0.46, sub = 0.14, aa = 0.28, support = 0.12 },
    [3] = { core = 0.46, sub = 0.08, aa = 0.30, support = 0.16 },
}

function NavySquad(S, f, t, mass, w)
    local T = Pools.navy[f]
    local U = S.unl
    local floorT1 = w >= U.dropT1
    local shares = NavyShares[t] or NavyShares[3]
    local have = {}
    local function Role(role, share, lowest)
        local list, tier = Best(T, role, t, lowest)
        if list then table.insert(have, { role = role, list = list, tier = tier, share = share }) end
    end
    Role('core', shares.core, floorT1 and 2 or 1)
    Role('aa', shares.aa, 1)
    if t >= 2 or not floorT1 then Role('sub', shares.sub, floorT1 and 2 or 1) end
    if t >= 2 then Role('support', shares.support or 0, 2) end
    if not have[1] or have[1].role ~= 'core' then return nil end
    local sum = 0
    for _, r in have do sum = sum + r.share end
    local members = {}
    for _, r in have do
        local id = Pick(r.list)
        local n = math.floor(mass * r.share / sum / Cost(id) + 0.5)
        if r.role == 'aa' then n = math.max(n, mass >= 2500 and 2 or 1) end
        if r.role == 'core' then n = math.max(n, 1) end
        if n > 0 then table.insert(members, { id = id, count = n, role = r.role, tier = r.tier }) end
    end
    return { kind = 'navy', faction = f, tier = t, members = members }
end

function NavyExSquad(S, f, w, escortMass)
    local T = Pools.navy[f]
    if not T.ex or not T.ex[1] then return nil end
    local sq = NavySquad(S, f, 3, escortMass, w) or { kind = 'navy', faction = f, tier = 3, members = {} }
    sq.ex = Pick(T.ex)
    sq.tier = 4
    return sq
end

function HasNavy(f, t)
    local T = Pools.navy[f]
    for k = t, 1, -1 do if T.core[k] and T.core[k][1] then return true end end
    return false
end

-- the air-experimental of a faction, or nil
function AirEx(f)
    local T = Pools.air[f]
    return T.ex and T.ex[1] and Pick(T.ex) or nil
end

-- what a squad costs in mass
function SquadMass(sq)
    local m = sq.ex and Cost(sq.ex) or 0
    for _, mem in sq.members do m = m + mem.count * Cost(mem.id) end
    return m
end

-- the unit's layer: 'air', 'naval' or 'land' (by its blueprint's motion)
local MotionOf = {}
function Motion(id)
    if MotionOf[id] then return MotionOf[id] end
    local ok, bp = pcall(GetUnitBlueprintByName, id)
    local m = ok and bp and bp.Physics and bp.Physics.MotionType or ''
    local r = 'land'
    if m == 'RULEUMT_Air' then r = 'air'
    elseif m == 'RULEUMT_Water' or m == 'RULEUMT_SurfacingSub' then r = 'naval' end
    MotionOf[id] = r
    return r
end
