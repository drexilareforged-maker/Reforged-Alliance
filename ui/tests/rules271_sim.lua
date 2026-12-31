-- (ours, 2026-12-29; TODO 271, 217, 266) test callback Rules271: the Novax satellite's build effects, the Aeon tier 2 gunship's burst,
-- the sight of aircraft that fall, and a builder that is gone while its arm opens. rules271.lua starts it and takes the pictures.
local fails = 0
local function Check(what, ok, got) if not ok then fails = fails + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(got)) end
local function Note(t) LOG('TEST note: ' .. t) end
local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end
local home, sat, ends = nil, nil, {}

-- land (or deep water) with nothing of any army near it, the first of a fixed grid
local taken = {}
local function Spot(water)
    local w, h = GetMapSize()
    for x = 60, w - 60, 12 do for z = 60, h - 60, 12 do
        local t, s = GetTerrainHeight(x, z), GetSurfaceHeight(x, z)
        local ok = water and s - t > 6 or (not water and s == t and math.abs(GetTerrainHeight(x + 6, z) - t) < 0.5 and math.abs(GetTerrainHeight(x, z + 6) - t) < 0.5)
        for _, o in taken do if VDist2(x, z, o[1], o[3]) < 110 then ok = false end end
        if ok then
            for a = 1, 2 do
                local c = GetArmyBrain(a):GetListOfUnits(categories.COMMAND, false)[1]
                if c then local p = c:GetPosition() if VDist2(x, z, p[1], p[3]) < 160 then ok = false end end
            end
        end
        if ok then local at = { x, s, z } table.insert(taken, at) return at end
    end end
end
local function Make(bp, army, x, z, up) return CreateUnitHPR(bp, army, x, GetSurfaceHeight(x, z) + (up or 0), z, 0, 0, 0) end
-- does army 1 see this unit now
local function Seen(u) local b = u:GetBlip(1) return b ~= nil and b:IsSeenNow(1) and true or false end

local function Values(d)
    local ph = __blueprints.xea0002.Physics
    local e = ph.MeshExtentsX .. ' ' .. ph.MeshExtentsY .. ' ' .. ph.MeshExtentsZ
    if d.van then Check('the satellite\'s extents are the original\'s', e == '27 8 27', e)
    else Check('the satellite\'s extents fit it', ph.MeshExtentsX <= 2 and ph.MeshExtentsY <= 2 and ph.MeshExtentsZ <= 2, e) end
    local g for _, w in __blueprints.uaa0203.Weapon do if w.Label == 'Turret' then g = w end end
    local t = string.format('damage %g radius %s delay %g speed %g rate %g range %g', g.Damage, tostring(g.DamageRadius), g.MuzzleSalvoDelay, g.MuzzleVelocity, g.RateOfFire, g.MaxRadius)
    Check('the gunship\'s gun is a burst', (g.Damage == 78 and g.RateOfFire < 0.21) == not d.van, t)
    local dps = g.Damage * g.MuzzleSalvoSize * g.RateOfFire
    Check('its damage per second', math.abs(dps - 65) < 0.1, dps)
    local all, set = 0, 0  -- (not xsc9011: scenery of a mission that nothing can shoot down)
    for id, bp in __blueprints do
        if type(id) == 'string' and id ~= 'xsc9011' and type(bp) == 'table' and bp.Physics and bp.Physics.MotionType == 'RULEUMT_Air' and bp.Intel and (bp.Intel.VisionRadius or 0) > 0 then
            all = all + 1 if bp.Intel.ReforgedFallingVision then set = set + 1 end
        end
    end
    Check('aircraft that keep their sight while they fall', set == (d.van and 0 or all), set .. ' of ' .. all)
end

-- (TODO 271) the centre builds its satellite, engineers help
local function Satellite()
    local b = GetArmyBrain(1)
    b:GiveStorage('MASS', 100000) b:GiveStorage('ENERGY', 1000000)
    ForkThread(function() while true do b:GiveResource('MASS', 100000) b:GiveResource('ENERGY', 1000000) WaitTicks(1) end end)
    local c = Make('xeb2402', 1, home[1], home[3])
    local eng = {}
    for i, o in { { -9, 6 }, { 9, 6 }, { -9, -6 }, { 9, -6 } } do table.insert(eng, Make('uel0309', 1, home[1] + o[1], home[3] + o[2])) end
    local n = 0
    if ScenarioInfo.Options.ReforgedMode ~= 'vanilla' then   -- (ui-110: the first one is free and there at once; the engineers' help is seen at the second)
        while not Alive(c.ReforgedSatellite) and n < 400 do WaitTicks(1) n = n + 1 end
        Check('the first satellite is there without being built', Alive(c.ReforgedSatellite) and not Alive(c.UnitBeingBuilt), n .. ' ticks')
        WaitTicks(200) if Alive(c.ReforgedSatellite) then c.ReforgedSatellite:Kill() end WaitTicks(30)
        if not Alive(c.UnitBeingBuilt) then IssueBuildFactory({ c }, 'xea0002', 1) end
        n = 0
    end
    while not Alive(c.UnitBeingBuilt) and n < 400 do WaitTicks(1) n = n + 1 end
    sat = c.UnitBeingBuilt
    if not sat then Check('the centre starts its satellite', false, n) return end
    local own = sat.CreateProjectile
    sat.CreateProjectile = function(self, bp, a1, a2, a3, a4, a5, a6)
        local p = own(self, bp, a1, a2, a3, a4, a5, a6)
        if string.find(string.lower(bp), 'uefbuild01') then table.insert(ends, p) end
        return p
    end
    -- (about 80 s for it alone, also in a mission, where it takes 400 build time)
    for _, u in { c, eng[1], eng[2], eng[3], eng[4] } do u:SetBuildRate(__blueprints.xea0002.Economy.BuildTime / 400) end
    IssueGuard(eng, c)
    local p = sat:GetPosition()
    Sync.Rules271 = { at = { p[1], p[2], p[3] } }
    local far, up = 0, 0
    for i = 1, 150 do
        WaitTicks(1)
        if not Alive(sat) then break end
        local q = sat:GetPosition()
        for _, e in ends do if not e:BeenDestroyed() then
            local r = e:GetPosition()
            far = math.max(far, math.abs(r[1] - q[1]), math.abs(r[3] - q[3])) up = math.max(up, math.abs(r[2] - q[2]))
        end end
    end
    Check('engineers help with the satellite', table.getn(ends) > 0, table.getn(ends) .. ' beam ends')
    Check('the beams end at the satellite', far > 0.3 and far < 2, string.format('%.2f across, %.2f up', far, up))
end

-- the gunship's shots
local function Gunship(d)
    local g = Make('uaa0203', 1, home[1] + 40, home[3], 10)
    local t = Make('ueb1301', 2, home[1] + 52, home[3])
    t:SetMaxHealth(100000) t:SetHealth(nil, 100000)
    local shots, gun = {}, g:GetWeaponByLabel('Turret')
    local own = gun.CreateProjectileAtMuzzle
    gun.CreateProjectileAtMuzzle = function(self, m) table.insert(shots, GetGameTick()) return own(self, m) end
    IssueAttack({ g }, t) WaitTicks(230)
    local gaps, long, s = 0, 0, ''
    for i = 2, table.getn(shots) do local k = shots[i] - shots[i - 1] s = s .. ' ' .. k if k > 20 then long = long + 1 end end
    Check('the gunship fires in bursts', (long >= 3) == not d.van, table.getn(shots) .. ' shots, ticks between them:' .. s)
    if Alive(g) then g:Destroy() end t:Destroy()
end

-- (TODO 266) builders gone while the arm opens (the UEF's: the only ones of this class with both an arm and an animation)
local function Builder(bp, how, x)
    local u = Make(bp, 1, x, home[3] - 25)
    local own, began, ended = u.WaitForBuildAnimation, false, false
    u.WaitForBuildAnimation = function(self, on) began = true own(self, on) ended = true end
    WaitTicks(5) u:OnPrepareArmToBuild() WaitTicks(2)
    local early = ended
    if how == 'destroyed' then u:Destroy() elseif how == 'killed' then u:Kill() WaitTicks(1) if not u:BeenDestroyed() then u:Destroy() end end
    WaitTicks(40)
    Check(bp .. ' ' .. how .. ' while its arm opens: the script ends', began and ended and not early, tostring(began) .. ' ' .. tostring(early) .. ' ' .. tostring(ended))
    if not u:BeenDestroyed() then u:Destroy() end
end
local function Builders()
    local n = 0
    for _, bp in { 'uel0105', 'uel0208', 'uel0309' } do
        for _, how in { 'destroyed', 'killed', 'alive' } do ForkThread(Builder, bp, how, home[1] - 24 + 6 * n) n = n + 1 end
    end
    WaitTicks(50)
end

-- (TODO 217) one aircraft shot down over an enemy building: how long the building is seen
local function Fall(name, bp, at, want)
    local probe = Make(want.water and 'ues0103' or 'ueb1101', 2, at[1], at[3])
    probe:SetCanTakeDamage(false) probe:SetCanBeKilled(false)
    IssueStop({ probe })
    WaitTicks(want.dome and 80 or 15)
    local before = Seen(probe)
    local u = Make(bp, 1, at[1] + 3, at[3], want.dome and 32 or 18)
    IssueMove({ u }, { at[1] + (want.go or 6), 0, at[3] }) WaitTicks(want.wait or 25)
    local over, layer, r = Seen(probe), u:GetCurrentLayer(), u:GetIntelRadius('Vision')
    u:Kill()
    local fell, seen, down, after, gone = 0, 0, nil, nil, nil
    for i = 1, 700 do
        WaitTicks(1)
        local dead = u:BeenDestroyed()
        if not down and (dead or u.ReforgedImpacted) then down = i end
        if dead and not gone then gone = i end
        if Seen(probe) then if not down then seen = seen + 1 end after = i end
        if not down then fell = fell + 1 end
        if down and i > down + 60 then break end
    end
    local text = (want.dome and 'on the shield ' .. tostring(u.ReforgedShieldDone) .. ', ' or '') .. 'seen before ' .. tostring(before) .. ', flying ' .. tostring(over) .. ' (' .. layer .. ', radius ' .. r .. '), fell ' .. fell .. ' ticks, seen for ' .. seen
        .. ' of them, last seen at ' .. tostring(after) .. ', down at ' .. tostring(down) .. ', removed at ' .. tostring(gone)
    if want.note then Note(name .. ': ' .. text)
    else
        Check(name .. ' sees until it is down', not before and over and fell > 5 and seen >= fell - 1, text)
        Check(name .. ' sees nothing once it is down', down ~= nil and (after or 0) <= down + 8, (after or 0) - (down or 0) .. ' ticks later')
    end
    probe:Destroy() if not u:BeenDestroyed() then u:Destroy() end
    return u
end

local function Falling(d)
    local n = d.van and { note = true } or {}
    local jobs = {
        { 'a scout over land', 'uea0101', Spot(false), n }, { 'a gunship over land', 'uaa0203', Spot(false), n },
        { 'a transport over land', 'uea0104', Spot(false), n }, { 'a bomber over water', 'ura0103', Spot(true), { note = n.note, water = true } },
    }
    if not d.van then
        local at = Spot(false) Make('ueb4202', 2, at[1] + 6, at[3])  -- (onto an enemy shield)
        table.insert(jobs, { 'a fighter onto a shield', 'uea0102', at, { dome = true } })
    end
    local open = table.getn(jobs)
    for _, j in jobs do ForkThread(function(j) Fall(j[1], j[2], j[3], j[4]) open = open - 1 end, j) end
    while open > 0 do WaitTicks(2) end
    if d.van then return end
    local land = Spot(false)
    -- over the map's edge
    local e = Make('uea0101', 1, 12, land[3], 18) IssueMove({ e }, { 1, 0, land[3] }) WaitTicks(12)
    local ep = e:GetPosition()[1] e:Kill()
    local t, late = 0, 0
    while not e:BeenDestroyed() and t < 400 do WaitTicks(1) t = t + 1 if e.ReforgedImpacted and not e:BeenDestroyed() and e:GetIntelRadius('Vision') > 0 then late = late + 1 end end
    Check('one shot down at the map\'s edge goes', t < 400 and late == 0, t .. ' ticks, killed at x ' .. ep)
    -- 200 at once; every sight must be gone afterwards
    local many, probes = {}, {}
    for i = 0, 8 do table.insert(probes, Make('ueb1101', 2, land[1] - 12 + 12 * math.mod(i, 3), land[3] - 12 + 12 * math.floor(i / 3))) end
    for _, p in probes do p:SetCanTakeDamage(false) p:SetCanBeKilled(false) end
    WaitTicks(12)
    local function Count() local c = 0 for _, p in probes do if Seen(p) then c = c + 1 end end return c end
    local c0 = Count()
    for i = 0, 199 do table.insert(many, Make('uea0102', 1, land[1] - 24 + 2.5 * math.mod(i, 20), land[3] - 12 + 2.5 * math.floor(i / 20), 18)) end
    WaitTicks(12) local c1 = Count()
    for _, u in many do u:Kill() end WaitTicks(6) local c2 = Count()
    WaitTicks(120) local c3, left = Count(), 0 for _, u in many do if not u:BeenDestroyed() then left = left + 1 end end
    Check('200 shot down at once', c0 == 0 and c1 == 9 and c2 == 9 and c3 == 0 and left == 0, 'enemy buildings seen: before ' .. c0 .. ', flying ' .. c1 .. ', falling ' .. c2 .. ', after ' .. c3 .. '; aircraft left ' .. left)
    -- an army beaten while its aircraft fly (the game's own death of everything it has)
    for i = 0, 9 do Make('uea0102', 1, land[1] - 12 + 2.5 * i, land[3], 18) end WaitTicks(12)
    for _, u in GetArmyBrain(1):GetListOfUnits(categories.ALLUNITS, false) do if not u.Dead then u:Kill() end end
    WaitTicks(6) c1 = Count() WaitTicks(120)
    Check('an army beaten: its falling aircraft\'s sight goes too', c1 > 0 and Count() == 0, 'seen falling ' .. c1 .. ', after ' .. Count())
end

Callbacks.Rules271 = function(d)
    if d.what == 'start' then ForkThread(function()
        local p = GetArmyBrain(1):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local w, h = GetMapSize() local k = 45 / VDist2(p[1], p[3], w / 2, h / 2)
        home = { p[1] + (w / 2 - p[1]) * k, 0, p[3] + (h / 2 - p[3]) * k }
        Values(d) Builders()
        local guns = true ForkThread(function() Gunship(d) guns = false end)
        if not d.van then Satellite() end
        while guns do WaitTicks(1) end Sync.Rules271 = { shot = true }
    end) end
    if d.what == 'fall' then ForkThread(function() Falling(d) LOG('TEST done: ' .. fails .. ' failed') Sync.Rules271 = { ended = true } end) end
end
