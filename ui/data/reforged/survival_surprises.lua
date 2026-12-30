-- Survival on a chosen map, the enemy's surprises (ours, 2026-12-30; players' wishes of 2026-12-21 and -27). Used by
-- /moho64ui/reforged/survival_sim.lua, sim only: the sim's own tick and Random, lists walked in order.
--
-- The lobby's option ReforgedSurvivalSurprises: 'off' (default: this file does nothing, not even a Random) | 'some' | 'many'.
-- Between the waves the enemy now and then does something of its own. Nothing announces it but what the player can see:
--   drop       a transport flies in and lands light artillery outside a base (tech 2 artillery and tanks later in the game)
--   beetle     a few Fire Beetles (tech 2 mobile bombs) come over land, hidden from radar by a stealth field that goes with them
--   tml        a tactical missile launcher somewhere in range of a base, with a small guard; it fires a few single missiles, then falls silent
--   commander  an enemy commander with a better gun is flown in and walks at the base (his death makes no nuclear blast)
-- And the long game goes on growing (OnWave): from minute 40 a battery or a missile launcher near the map's edge, the next one some minutes after
-- the last is destroyed; from minute 60 each break between the waves is 5 % shorter than the one before, down to 60 % (never under 30 seconds);
-- from wave 15 on a wave's wrecks are worth less and less, down to half; and there are more kinds of units (survival_units.lua, More and Late).
-- Each is small, and no early one can end a game: missiles and beetles keep away from the commanders and from factories, landings from buildings,
-- and what has landed does not shoot at a commander.
-- One base at a time: the player who is visited is drawn by chance. More players: a little more of it, not one for each.

local Units = import('/moho64ui/reforged/survival_units.lua')
local Squads = import('/moho64ui/reforged/survival_squads.lua')
local Pockets = import('/moho64ui/reforged/survival_pockets.lua')

-- the first surprise (minutes, at normal difficulty) and the seconds between them (from, and up to so much more)
local Levels = {
    some = { first = 6, gap = 240, more = 120, shots = 5, reload = 80, again = 12, edge = 360 },
    many = { first = 5, gap = 140, more = 80, shots = 8, reload = 60, again = 8, edge = 200 },
}
-- the minute (at normal difficulty) from which each kind may come
local From = { drop = 5, beetle = 7.5, tml = 9, commander = 14 }
local EdgeFrom, BreaksFrom, WrecksFrom = 40, 60, 15   -- (minutes, minutes, wave)
local Order = { 'drop', 'beetle', 'tml', 'commander' }
local Pace = { easy = 1.3, normal = 1, hard = 0.85, brutal = 0.7 }

local Lift = { { 'uea0107', 'uea0104' }, { 'uaa0107', 'uaa0104' }, { 'ura0107', 'ura0104' }, { 'xsa0107', 'xsa0104' } }
local Launcher = { 'ueb2108', 'uab2108', 'urb2108', 'xsb2108' }
local GuardId = { 'ueb2101', 'uab2101', 'urb2101', 'xsb2101' }
local Commander = { { 'uel0001', 'HeavyAntiMatterCannon' }, { 'ual0001', 'HeatSink' }, { 'url0001', 'CoolingUpgrade' }, { 'xsl0001', 'RateOfFire' } }
local BEETLE, VEIL = 'xrl0302', 'url0306'

local function Alive(u)
    return u and not u.Dead and not u:BeenDestroyed()
end

local function Dist2(ax, az, bx, bz)
    local dx, dz = ax - bx, az - bz
    return dx * dx + dz * dz
end

local function Ground(x, z)
    return { x, GetTerrainHeight(x, z), z }
end

-- what the lobby chose; nil: off
function LevelOf()
    local v = ScenarioInfo.Options and ScenarioInfo.Options.ReforgedSurvivalSurprises
    return Levels[v] and v or nil
end

-- the game's age in minutes
function Minutes(S)
    return ((GetGameTick() - S.startTick) / 10 + (S.clockAdd and S.clockAdd() or 0)) / 60
end

function Setup(S)
    local level = LevelOf()
    if not level or S.rs then return end
    S.surprise = { level = level, L = Levels[level], pace = Pace[S.difficulty] or 1, made = 0, launchers = {}, landed = {} }
    S.surprise.next = S.startTick + 10 * math.max(S.first, math.floor(S.surprise.L.first * 60 * S.surprise.pace))
    S.note("surprises: " .. level)
end

-- ---- where and at what ---------------------------------------------------------------------------------------------------

local function Commanders(S)
    local list = {}
    for _, brain in S.players do
        for _, c in brain:GetListOfUnits(categories.COMMAND, false) or {} do
            if Alive(c) then table.insert(list, c:GetPosition()) end
        end
    end
    return list
end

local function Clear(list, x, z, r)
    for _, p in list do
        if Dist2(x, z, p[1], p[3]) < r * r then return false end
    end
    return true
end

-- a player who still plays, by chance
local function Victim(S)
    local list = {}
    for _, b in S.players do
        if not b:IsDefeated() then table.insert(list, b) end
    end
    return list[1] and list[Random(1, table.getn(list))]
end

-- A building of `brain` for a single blow, at least `safe` from every commander: what blows up best (energy stores, mass fabricators), else what the
-- economy lives on (extractors, generators), else anything but a factory. `ok(u)` may refuse one; `way(u)` too, but it is dear (it asks for paths) and is
-- asked for five of a kind at most. nil when there is none.
local function Prey(S, brain, safe, ok, way)
    local cdrs = Commanders(S)
    for _, cat in { categories.ENERGYSTORAGE + categories.MASSFABRICATION, categories.MASSEXTRACTION + categories.ENERGYPRODUCTION, categories.STRUCTURE - categories.FACTORY - categories.WALL } do
        local list = {}
        for _, u in brain:GetListOfUnits(cat * categories.STRUCTURE, false) or {} do
            if Alive(u) and u:GetCurrentLayer() == 'Land' then
                local p = u:GetPosition()
                if Clear(cdrs, p[1], p[3], safe) and (not ok or ok(u, p)) then table.insert(list, u) end
            end
        end
        if not way then
            if list[1] then return list[Random(1, table.getn(list))] end
        else
            for i = 1, math.min(5, table.getn(list)) do
                local u = table.remove(list, Random(1, table.getn(list)))
                if way(u, u:GetPosition()) then return u end
            end
        end
    end
    return nil
end

-- a landing place outside the buildings round `at`: 45 to 85 from it, 36 from every building, 42 from every commander, with a way on foot to a base
local function Landing(S, at, gate)
    local cdrs, near = Commanders(S), {}
    for _, t in S.targets do
        if t.u and Dist2(t.pos[1], t.pos[3], at[1], at[3]) < 130 * 130 then table.insert(near, t.pos) end
    end
    local a0 = math.atan2(gate.x - at[1], gate.z - at[3])
    local asked = 0
    for _, r in { 45, 55, 70, 85 } do
        for i = 0, 11 do
            -- (the side the transport comes from first, then to both hands of it)
            local a = a0 + math.floor((i + 1) / 2) * 0.5236 * (math.mod(i, 2) == 0 and 1 or -1)
            local x, z = at[1] + r * math.sin(a), at[3] + r * math.cos(a)
            local cx, cz = S.clamp(x, z)
            if cx == x and cz == z and S.goodGround(x, z) and Clear(near, x, z, 36) and Clear(cdrs, x, z, 42) then
                asked = asked + 1
                if S.canReach(x, z) ~= false then return Ground(x, z) end
                if asked >= 8 then return nil end
            end
        end
    end
    return nil
end

-- ---- making ------------------------------------------------------------------------------------------------------------------

local function ArmyOf(S, f)
    for _, a in S.armies do
        if a:GetFactionIndex() == f then return a end
    end
    return S.armies[1]
end

local function Make(S, f, id, x, z, up)
    if not Units.KnownId(id) then return nil end
    x, z = S.clamp(x, z)
    local ok, u = pcall(CreateUnitHPR, id, ArmyOf(S, f).Name, x, math.max(GetTerrainHeight(x, z), GetSurfaceHeight(x, z)) + (up or 0), z, 0, 0, 0)
    if not ok or not u then return nil end
    u.SvSurprise = true
    u.SvBorn = GetGameTick()
    u.SvPx, u.SvPz, u.SvSpawnX, u.SvSpawnZ = x, z, x, z
    return u
end

-- units of ours that now fight as a squad of the wave army does (not part of a wave: they neither hold one nor count for it)
local function Join(S, f, units, tier)
    local members = {}
    for _, u in units do table.insert(members, { id = u:GetUnitId(), count = 1, role = u.SvRole }) end
    local sq = Squads.NewSquad(S, { kind = 'land', faction = f, tier = tier, members = members }, 0)
    for _, u in units do
        local p = u:GetPosition()
        u.SvPx, u.SvPz, u.SvBorn = p[1], p[3], GetGameTick()
        table.insert(sq.units, u)
        table.insert(S.units, u)
        S.alive = S.alive + 1
        S.hidden = (S.hidden or 0) + 1
        if u.SvRole == 'core' then table.insert(S.surprise.landed, u) end
    end
end

-- A landed fighter that stands and shoots without doing harm (its shots end in the ground before a building higher up: found with a commander on
-- SCMP_016 and SCMP_009, he stood so for the rest of the game) goes up to what it shoots at; its squad's next order follows when it is there.
local function Restless(S)
    local s = S.surprise
    if GetGameTick() < (s.restAt or 0) then return end
    s.restAt = GetGameTick() + 100
    local keep = {}
    for _, u in s.landed do
        if Alive(u) then
            table.insert(keep, u)
            local p, aim = u:GetPosition(), nil
            for i = 1, u:GetWeaponCount() do
                local t = u:GetWeapon(i):GetCurrentTarget()
                if t and t.GetHealth and t.GetPosition and Alive(t) then aim = t; break end
            end
            local hp = aim and aim:GetHealth()
            if aim and aim == u.SvAim and hp >= u.SvAimHp and Dist2(p[1], p[3], u.SvAimX, u.SvAimZ) < 4 then
                u.SvVain = (u.SvVain or 0) + 1
                if u.SvVain >= 2 then
                    u.SvVain = 0
                    s.nudges = (s.nudges or 0) + 1
                    local q = aim:GetPosition()
                    IssueClearCommands({ u })
                    IssueMove({ u }, Ground(q[1], q[3]))
                end
            else
                u.SvVain = 0
            end
            u.SvAim, u.SvAimHp, u.SvAimX, u.SvAimZ = aim, hp, p[1], p[3]
        end
    end
    s.landed = keep
end

-- One transport with its cargo from the gate to `at`: it lands them, goes home and is gone. Shot down on the way, it takes them with it.
local function Fly(S, f, lift, ids, gate, at, tier, dress)
    local x, z = gate.x, gate.z
    local t = Make(S, f, lift, x, z, 20)
    if not t then return false end
    local cargo = {}
    for i, c in ids do
        local u = Make(S, f, c[1], x + math.mod(i, 3) * 2, z + math.floor(i / 3) * 2)
        if u then
            u.SvRole = c[2]
            if dress then dress(u) end
            -- (what lands comes for the base: two mobile missile launchers shelled an idle commander to death from beyond a usual base's guns, and the
            --  flown-in commander walked from one idle player to the next and ended a game of three)
            for k = 1, u:GetWeaponCount() do
                u:GetWeapon(k):SetTargetingPriorities({ categories.STRUCTURE - categories.WALL, categories.MOBILE - categories.AIR - categories.COMMAND })
            end
            table.insert(cargo, u)
        end
    end
    if not cargo[1] then t:Destroy(); return false end
    import('/lua/ScenarioFramework.lua').AttachUnitsToTransports(cargo, { t })
    -- (more than it can carry: the rest stays at home)
    local aboard = {}
    for _, u in cargo do
        if u:IsUnitState('Attached') then table.insert(aboard, u) else u:Destroy() end
    end
    if not aboard[1] then t:Destroy(); return false end
    IssueTransportUnload({ t }, at)
    ForkThread(function()
        local waited = 0
        while Alive(t) and waited < 3000 do
            WaitTicks(10)
            waited = waited + 10
            local held = 0
            for _, u in aboard do if Alive(u) and u:IsUnitState('Attached') then held = held + 1 end end
            if held == 0 then break end
        end
        local landed = {}
        for _, u in aboard do
            if Alive(u) then
                if u:IsUnitState('Attached') then u:Destroy() else table.insert(landed, u) end
            end
        end
        if landed[1] then
            S.note(string.format("surprise: %d units landed at (%d, %d) at tick %d", table.getn(landed), at[1], at[3], GetGameTick()))
            Join(S, f, landed, tier)
        end
        if not Alive(t) then return end
        IssueClearCommands({ t })
        IssueMove({ t }, Ground(x, z))
        waited = 0
        while Alive(t) and waited < 1800 do
            WaitTicks(10)
            waited = waited + 10
            local p = t:GetPosition()
            if Dist2(p[1], p[3], x, z) < 30 * 30 then break end
        end
        if Alive(t) then t:Destroy() end
    end)
    return true
end

local function GateBy(S, list)
    if not list[1] then return nil end
    return list[Random(1, table.getn(list))]
end

-- how much more of it for more players: 1, 1.25, 1.5, 1.75 ...
local function Share(S)
    return 1 + 0.25 * (math.max(1, S.playerCount or 1) - 1)
end

local Make_ = {}   -- by kind: function(S, brain): made or not, and a word for the log

function Make_.drop(S, brain)
    local gate = GateBy(S, S.allGates)
    local prey = gate and Prey(S, brain, 0)
    local at = prey and Landing(S, prey:GetPosition(), gate)
    if not at then return false end
    local m = Minutes(S)
    local f = Random(1, 4)
    local T = Units.Pools.land[f]
    -- (two transports of tech 2 at minute 15 killed a commander who stood idle in a usual base: a second one only when bases are bigger)
    local n = math.min(4, math.floor((m < 26 and 1 or (m < 36 and 2 or 3)) * Share(S) + 0.5))
    local ok = false
    for i = 1, n do
        local ids, lift, tier = {}, Lift[f][1], 1
        if m < 14 then
            for k = 1, 4 do ids[k] = { T.arty[1][1], 'arty' } end
        else
            lift, tier = Lift[f][2], 2
            for k = 1, 4 do ids[k] = k <= 2 and { T.arty[2][1], 'arty' } or { T.core[2][1], 'core' } end
        end
        local x, z = at[1] + (i - (n + 1) / 2) * 9, at[3]
        if S.goodGround(x, z) then
            if Fly(S, f, lift, ids, { x = gate.x + (i - 1) * 7, z = gate.z }, Ground(x, z), tier) then ok = true end
        end
    end
    return ok, string.format("%d transports from (%d, %d) to (%d, %d)", n, gate.x, gate.z, at[1], at[3])
end

function Make_.commander(S, brain)
    local s = S.surprise
    if s.commanderAt and GetGameTick() - s.commanderAt < s.L.again * 600 then return false end
    local gate = GateBy(S, S.allGates)
    local prey = gate and Prey(S, brain, 0)
    local at = prey and Landing(S, prey:GetPosition(), gate)
    if not at then return false end
    local f = Random(1, 4)
    local ok = Fly(S, f, Lift[f][2], { { Commander[f][1], 'core' } }, gate, at, 2, function(u)
        -- (his death is no nuclear blast: he comes to fight, not to take the base with him; and his wreck is no gift)
        u:SetDeathWeaponEnabled(false)
        u.CreateWreckage = function() end
        u:CreateEnhancement(Commander[f][2])
        -- (whole he took an idle commander in a usual base at minute 12 down to 30 %: before minute 20 he comes with half his health)
        if Minutes(S) < 20 then
            local hp = u:GetMaxHealth() * 0.5
            u:SetMaxHealth(hp)
            u:SetHealth(u, hp)
        end
    end)
    if ok then s.commanderAt = GetGameTick() end
    return ok, string.format("faction %d from (%d, %d) to (%d, %d)", f, gate.x, gate.z, at[1], at[3])
end

-- a way on foot to one side of a building (the place it stands on is itself no way)
local function WayTo(u, p)
    for _, d in { { 6, 0 }, { -6, 0 }, { 0, 6 }, { 0, -6 } } do
        if u:CanPathTo(Ground(p[1] + d[1], p[3] + d[2])) then return true end
    end
    return false
end

function Make_.beetle(S, brain)
    -- (over land: from a gate with a way on foot; none on an island)
    if S.airOnly or not Units.KnownId(BEETLE) then return false end
    local gate = GateBy(S, S.gates)
    if not gate or not Prey(S, brain, 15) then return false end
    local m = Minutes(S)
    local n = math.min(8, math.floor((m < 12 and 2 or (m < 20 and 3 or 4)) * Share(S) + 0.5))
    local bombs = {}
    for i = 1, n do
        local u = Make(S, 3, BEETLE, gate.x + (i - (n + 1) / 2) * 5 * -gate.iz, gate.z + (i - (n + 1) / 2) * 5 * gate.ix)
        if u then table.insert(bombs, u) end
    end
    if not bombs[1] then return false end
    local start = bombs[1]:GetPosition()
    local prey = Prey(S, brain, 15, nil, function(u, p) return WayTo(bombs[1], p) end)
    if not prey then
        for _, u in bombs do u:Destroy() end
        return false
    end
    local veil = Make(S, 3, VEIL, gate.x + gate.ix * 5, gate.z + gate.iz * 5)
    ForkThread(function()
        local given, led, tick0 = nil, nil, GetGameTick()
        while GetGameTick() - tick0 < 4800 do
            local live = {}
            for _, u in bombs do if Alive(u) then table.insert(live, u) end end
            if not live[1] then break end
            if not Alive(prey) then prey = Prey(S, brain, 15, nil, function(u, p) return WayTo(live[1], p) end) end
            if not prey then break end
            if given ~= prey then
                given = prey
                IssueClearCommands(live)
                IssueAttack(live, prey)
            end
            if led ~= live[1] then   -- (the stealth field goes with the first that lives; it stood still when he died)
                led = live[1]
                if Alive(veil) then
                    IssueClearCommands({ veil })
                    IssueGuard({ veil }, led)
                end
            end
            WaitTicks(20)
        end
        for _, u in bombs do if Alive(u) then u:Destroy() end end   -- (nothing left to run at)
        -- the stealth field goes home, or stays on the field when it cannot
        if Alive(veil) then
            IssueClearCommands({ veil })
            IssueMove({ veil }, start)
            local waited = 0
            while Alive(veil) and waited < 2400 do
                WaitTicks(20)
                waited = waited + 20
                local p = veil:GetPosition()
                if Dist2(p[1], p[3], start[1], start[3]) < 400 then break end
            end
            if Alive(veil) then veil:Destroy() end
        end
    end)
    return true, string.format("%d from (%d, %d)", table.getn(bombs), gate.x, gate.z)
end

function Make_.tml(S, brain)
    local s = S.surprise
    for _, u in s.launchers do if Alive(u) then return false end end   -- (one at a time)
    if not Prey(S, brain, 18) then return false end   -- (a player without buildings: nothing to fire at)
    local f = Random(1, 4)
    local range = Units.Caps(Launcher[f]).range
    if range <= 0 then range = 256 end
    local site = Pockets.SiteFor(S, brain, range)
    if not site then return false end
    local gun = Make(S, f, Launcher[f], site.x, site.z)
    if not gun then return false end
    s.launchers = { gun }
    local guards = 1 + math.min(3, math.floor(Minutes(S) / 9))
    for i = 1, guards do
        local a = i * 6.2832 / guards
        Make(S, f, Minutes(S) >= 20 and Units.Pools.sites[f].pd or GuardId[f], site.x + 9 * math.cos(a), site.z + 9 * math.sin(a))
    end
    ForkThread(function()
        -- (nothing in range, or its player is out of the game: it waits for as many turns again, then it is silent too)
        local shots, turns = s.L.shots, 2 * s.L.shots
        WaitTicks(450 + Random(0, 200))
        while shots > 0 and turns > 0 and Alive(gun) and not S.ended do
            turns = turns - 1
            local here = gun:GetPosition()
            local aim = not brain:IsDefeated() and Prey(S, brain, 18, function(u, p) return Dist2(p[1], p[3], here[1], here[3]) < range * range * 0.95 end)
            if aim then
                gun:GiveTacticalSiloAmmo(1)
                IssueTactical({ gun }, aim:GetPosition())
                shots = shots - 1
                S.surprise.missiles = (S.surprise.missiles or 0) + 1
                S.note(string.format("surprise: a tactical missile at a %s at tick %d", tostring(aim:GetUnitId()), GetGameTick()))
            end
            WaitTicks(s.L.reload * 10 + Random(0, 200))
        end
        -- (the silent launcher does not stand in the way of the next one; it stays a thing to find)
        s.launchers = {}
    end)
    return true, string.format("at (%d, %d), %d guards", site.x, site.z, guards)
end

-- ---- when ----------------------------------------------------------------------------------------------------------------------

-- makes one surprise of this kind now; false when the map or the moment has no room for it
function Do(S, kind)
    if kind == 'edge' then   -- (for the tests)
        Edge(S)
        return S.surprise.edge ~= nil
    end
    local brain = Victim(S)
    if not brain or not Make_[kind] then return false end
    local ok, what = Make_[kind](S, brain)
    if ok then
        S.surprise.made = S.surprise.made + 1
        S.surprise.last = kind
        S.note(string.format("surprise %d: %s at minute %.1f, tick %d: %s", S.surprise.made, kind, Minutes(S), GetGameTick(), tostring(what)))
    end
    return ok
end

-- a wave has been made
function OnWave(S, w)
    local s = S.surprise
    local m = Minutes(S)
    if m >= EdgeFrom and not s.late then
        s.late = true
        Units.AddMore(Units.Late)
    end
    if m >= BreaksFrom and S.interval > 30 then
        s.breaks = s.breaks or math.max(30, S.interval * 0.6)
        S.interval = math.max(s.breaks, S.interval * 0.95)
    end
end

-- the wreck of a unit of wave w: 5 % less for each wave from the 15th on, at least half
function LessWreck(unit, w)
    if (w or 0) < WrecksFrom then return end
    local part = math.max(0.5, 1 - 0.05 * (w - WrecksFrom + 1))
    local before = unit.CreateWreckageProp
    unit.CreateWreckageProp = function(self, overkillRatio)
        local prop = before(self, overkillRatio)
        if prop and prop.MassReclaim then
            local tm, te = prop.ReclaimTimeMassMult or 1, prop.ReclaimTimeEnergyMult or 1
            if prop.MaxMassReclaim then prop:SetMaxReclaimValues(tm, te, prop.MaxMassReclaim * part, (prop.MaxEnergyReclaim or 0) * part) end
            prop:SetReclaimValues(tm, te, prop.MassReclaim * part, (prop.EnergyReclaim or 0) * part)
            if prop.ReforgedWreckMass then prop.ReforgedWreckMass = prop.MassReclaim end
            if prop.ReforgedWreckEnergy then prop.ReforgedWreckEnergy = prop.EnergyReclaim end
        end
        return prop
    end
end

-- the steady pressure from the map's edge: one site of it at a time, two batteries and then a missile launcher in turn
function Edge(S)
    local s = S.surprise
    if Minutes(S) < EdgeFrom or S.wave < 1 then return end
    local p = s.edge
    if p and p.state == 'active' then return end
    if p and not s.edgeNext then s.edgeNext = GetGameTick() + s.L.edge * 10 end   -- (destroyed: a rest)
    if s.edgeNext and GetGameTick() < s.edgeNext then return end
    s.edgeMade = (s.edgeMade or 0) + 1
    s.edgeNext = nil
    s.edge = Pockets.AtEdge(S, math.mod(s.edgeMade, 3) == 0 and 'nuke' or 'arty', math.max(1, S.wave))
    if not s.edge then s.edgeNext = GetGameTick() + 600 end
end

-- every beat of the manager
function Tick(S)
    local s = S.surprise
    if not s or S.allSpawned then return end
    Edge(S)
    if s.landed[1] then Restless(S) end
    if GetGameTick() < s.next then return end
    s.next = GetGameTick() + 300
    if S.alive > S.waveCap() - 40 or not S.hasRealTargets then return end
    local m, list = Minutes(S), {}
    for _, kind in Order do
        if m >= From[kind] * s.pace and kind ~= s.last then table.insert(list, kind) end
    end
    if not list[1] then list = { s.last or 'drop' } end
    -- one by chance; when it has no room (an island, no place in range), the next one of the list
    local n = table.getn(list)
    local first = Random(1, n)
    for i = 0, n - 1 do
        if Do(S, list[math.mod(first - 1 + i, n) + 1]) then
            s.next = GetGameTick() + 10 * (s.L.gap + Random(0, s.L.more))
            return
        end
    end
end

-- Tick and OnWave as the manager calls them: an error in a surprise must not end the waves with it (neither of the two ever waits)
function Safely(name, S, w)
    local ok, why
    if name == 'Tick' then ok, why = pcall(Tick, S) else ok, why = pcall(OnWave, S, w) end
    if not ok then WARN("Reforged survival: surprises, " .. name .. ": " .. tostring(why)) end
end
