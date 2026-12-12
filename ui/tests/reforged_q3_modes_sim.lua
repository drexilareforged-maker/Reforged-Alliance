-- The sniper bot's one weapon and the Salem's stay-in-water switch (builder fact, 2026-12-11; clean-room F-sim-387,
-- 388). TEST ONLY, appended after ui/tests/reforged_q3_kit_sim.lua (see there).
local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end

local function At(u)
    local p = u:GetPosition()
    return { p[1], p[2], p[3] }
end

local function Flat(p, q) return VDist2(p[1], p[3], q[1], q[3]) end

local function WeaponBp(id, label)
    for _, w in __blueprints[id].Weapon or {} do
        if w.Label == label then return w end
    end
end

-- the reload of a shot, in ticks (the engine's: 10 / rate of fire, rounded)
local function Reload(bp) return math.floor(10 / bp.RateOfFire + 0.5) end

-- an enemy target that takes the shots and stays (no weapon, a lot of health)
local function Target(T, dx, dz)
    local t = T.spawn('ueb1101', dx, dz, T.enemy)
    t:SetMaxHealth(10000000)
    t:SetHealth(t, 10000000)
    t:SetCanBeKilled(false)
    return t
end

-- the nearest deep water to the player's start (at least `depth` deep), or nil
local function Water(T, depth)
    for r = 20, 240, 10 do
        for a = 0, 35 do
            local x = T.origin[1] + r * math.cos(a * 0.1745)
            local z = T.origin[3] + r * math.sin(a * 0.1745)
            if GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) > depth then return { x, z } end
        end
    end
    return nil
end

-- F-sim-387
Q3Tests['modes 1 sniper'] = function(T)
    local main, snipe = WeaponBp('xsl0305', 'MainGun'), WeaponBp('xsl0305', 'SniperGun')
    local s = T.spawn('xsl0305', 0, -30)
    WaitTicks(5)
    if not T.reforged then
        T.check('Vanilla: no one-weapon mode of ours', s.ReforgedMode == nil, true)
        s:SetScriptBit('RULEUTC_WeaponToggle', true)
        WaitTicks(2)
        T.check('Vanilla: the game\'s own mode switch runs', Alive(s), true)
        T.clear({ s })
        return
    end
    local w = s:GetWeaponByLabel('MainGun')
    local shots = {}
    local cls = w.CreateProjectileAtMuzzle
    w.CreateProjectileAtMuzzle = function(self, muzzle)
        local p = cls(self, muzzle)
        table.insert(shots, {
            tick = GetGameTick(), sniper = self.ReforgedSniper ~= nil,
            proj = p and string.lower(p:GetBlueprint().BlueprintId or '') or '',
            dmg = p and p.DamageData and p.DamageData.DamageAmount,
        })
        return p
    end
    local other = s:GetWeaponByLabel('SniperGun')
    local otherShots = 0
    if other then
        local ocls = other.CreateProjectileAtMuzzle
        other.CreateProjectileAtMuzzle = function(self, muzzle)
            otherShots = otherShots + 1
            return ocls(self, muzzle)
        end
    end
    -- a target between the two ranges, seen by a scout of the player's next to it
    local mid = (main.MaxRadius + snipe.MaxRadius) / 2
    local far = Target(T, 0, -30 - mid)
    local eye = T.spawn('uel0101', 6, -30 - mid)
    WaitSeconds(6)
    T.check('normal mode: the target beyond its range is not shot', table.getn(shots), 0)
    s:SetScriptBit('RULEUTC_WeaponToggle', true)
    T.check('sniper mode: shot at the longer range', T.waitFor(function() return shots[1] ~= nil end, 12), true)
    local first = shots[1]
    if first then
        local name = string.gsub(string.lower(snipe.ProjectileId), '.*/', '')
        T.check('the sniper projectile', string.find(first.proj, name, 1, true) ~= nil, true)
        T.check('the sniper damage', first.dmg, snipe.Damage)
        T.check('slowed after the shot', s.ReforgedSlowed == true, true)
        -- moving while slowed, then not: one long straight move, its speed taken once it is up to speed
        IssueMove({ s }, T.pos(150, -30))
        WaitTicks(30)
        local function Speed()
            local vx, vy, vz = s:GetVelocity()
            return math.sqrt(vx * vx + vz * vz)
        end
        local slowSpeed = Speed()
        T.check('still slowed while it moves', s.ReforgedSlowed == true, true)
        s:SetScriptBit('RULEUTC_WeaponToggle', false)
        local ended = T.waitFor(function() return not s.ReforgedSlowed end, 25)
        local took = GetGameTick() - first.tick
        T.check('the slow ends', ended, true)
        T.near('it lasts one sniper reload and a tick', took, Reload(snipe) + 1, 2)
        WaitTicks(20)
        local speed = Speed()
        LOG(string.format('TEST note speed a tick slowed %.4f, not %.4f', slowSpeed, speed))
        -- (the engine's steering takes a speed multiplier below 1 twice, as the original's did: sim/motion.cpp Params)
        local f = __blueprints.xsl0305.Reforged.SniperSpeedMult
        T.near('slowed it moves at the factor (as the engine applies a multiplier)', speed > 0 and slowSpeed / speed or 0, f * f, 0.05)
        IssueStop({ s })
        IssueClearCommands({ s })
        WaitTicks(5)
    end
    T.clear({ far, eye })
    -- both modes in range: toggled again and again while it fires, no shot comes sooner than its last shot's reload
    Warp(s, T.pos(0, -30))
    local near = Target(T, 0, -30 - main.MaxRadius + 15)
    eye = T.spawn('uel0101', 6, -30 - main.MaxRadius + 15)
    s:SetScriptBit('RULEUTC_WeaponToggle', false)
    IssueAttack({ s }, near)
    T.waitFor(function() return table.getn(shots) > 0 and GetGameTick() - shots[table.getn(shots)].tick < 5 end, 30)
    local from = table.getn(shots)
    for i = 1, 60 do
        s:ToggleScriptBit('RULEUTC_WeaponToggle')
        WaitTicks(7)
    end
    local bad, n = 0, 0
    for i = math.max(from, 1) + 1, table.getn(shots) do
        local prev, cur = shots[i - 1], shots[i]
        n = n + 1
        local need = Reload(prev.sniper and snipe or main)
        if cur.tick - prev.tick < need - 1 then
            bad = bad + 1
            LOG('TEST note a shot ' .. (cur.tick - prev.tick) .. ' ticks after the last, which needed ' .. need)
        end
    end
    T.note(n .. ' shots while toggling every 7 ticks')
    T.check('toggling fired', n > 0, true)
    T.check('no shot sooner than the last shot\'s reload', bad, 0)
    T.check('the sniper weapon itself never fired', otherShots, 0)
    T.clear({ s, near, eye })
end

-- F-sim-388
Q3Tests['modes 2 salem'] = function(T)
    local sea = Water(T, 4)
    if not sea then
        T.note('no deep water near the start: the Salem is not checked')
        return
    end
    local function OnWater(who, dx)
        local x = sea[1] + (dx or 0)
        return CreateUnitHPR('urs0201', who or T.army, x, GetSurfaceHeight(x, sea[2]), sea[2], 0, 0, 0)
    end
    local s = OnWater()
    WaitTicks(5)
    if not T.reforged then
        T.check('Vanilla: no stay-in-water switch', s:TestToggleCaps('RULEUTC_WeaponToggle') and true or false, false)
        T.clear({ s })
        return
    end
    local fp = s:GetBlueprint().AltFootprint
    LOG(string.format('TEST note the alternate footprint %s x %s, caps %s, min water depth %s', tostring(fp.SizeX),
        tostring(fp.SizeZ), tostring(fp.OccupancyCaps), tostring(fp.MinWaterDepth)))
    T.check('its alternate footprint is water only', fp.OccupancyCaps, 8)
    T.check('at least 1.5 deep', fp.MinWaterDepth, 1.5)
    T.check('it has the switch', s:TestToggleCaps('RULEUTC_WeaponToggle') and true or false, true)
    T.check('a player\'s Salem finished on the water starts with it on', s:GetScriptBit('RULEUTC_WeaponToggle') and true or false, true)
    T.check('on the water its sonar works', s:IsIntelEnabled('Sonar') and true or false, true)
    local ai = OnWater(T.ally, -6)
    WaitTicks(5)
    T.check('an AI\'s starts with it off', ai:GetScriptBit('RULEUTC_WeaponToggle') and true or false, false)
    -- the land: the start's plateau (an amphibious Salem's path reaches it from the water)
    local land = T.pos(0, 12)
    LOG(string.format('TEST note water at %.1f, %.1f; the land point %.1f, %.1f', sea[1], sea[2], land[1], land[3]))
    -- on: its paths keep to the water
    T.check('with it on, the land is out of its paths', s:CanPathTo(land) and true or false, false)
    T.check('the AI\'s (off) has the land in its paths', ai:CanPathTo(land) and true or false, true)
    local landed = false
    IssueMove({ s }, land)
    for i = 1, 300 do
        if s:GetCurrentLayer() ~= 'Water' then landed = true end
        WaitTicks(1)
    end
    LOG(string.format('TEST note with it on it stands %.1f from the land point asked, layer %s', Flat(At(s), land), s:GetCurrentLayer()))
    T.check('with it on, a move onto land keeps it on the water', landed, false)
    -- off: it paths as a Salem whose switch was never touched (the AI's, sent the same way at the same time)
    s:SetScriptBit('RULEUTC_WeaponToggle', false)
    T.check('with it off, the land is in its paths', s:CanPathTo(land) and true or false, true)
    Warp(s, { sea[1], GetSurfaceHeight(sea[1], sea[2]), sea[2] })
    IssueClearCommands({ s })
    WaitTicks(2)
    IssueMove({ s, ai }, land)
    local tS, tA = nil, nil
    for i = 1, 600 do
        if not tS and s:GetCurrentLayer() == 'Land' then tS = i end
        if not tA and ai:GetCurrentLayer() == 'Land' then tA = i end
        if tS and tA then break end
        WaitTicks(1)
    end
    LOG(string.format('TEST note with it off, on land after %s ticks; the untouched one after %s ticks (of 600)', tostring(tS), tostring(tA)))
    T.check('with it off it goes onto land when an untouched Salem does', tS ~= nil, tA ~= nil)
    T.clear({ s, ai })
    -- on land: a player's Salem finished there starts with it off, its sonar off; turned on there it is cleared at once
    local l = T.spawn('urs0201', 0, 12)
    WaitTicks(5)
    T.check('a player\'s Salem finished on land starts with it off', l:GetScriptBit('RULEUTC_WeaponToggle') and true or false, false)
    T.check('on land its sonar is off', l:IsIntelEnabled('Sonar') and true or false, false)
    l:SetScriptBit('RULEUTC_WeaponToggle', true)
    WaitTicks(1)
    T.check('turned on while on land, it is cleared at once', l:GetScriptBit('RULEUTC_WeaponToggle') and true or false, false)
    -- put on the water: its sonar works again; turned on there it stays on; put back on land, its sonar is off again
    Warp(l, { sea[1], GetSurfaceHeight(sea[1], sea[2]), sea[2] })
    T.check('put on the water, it is in the water layer', T.waitFor(function() return l:GetCurrentLayer() == 'Water' end, 10), true)
    T.check('its sonar works again', T.waitFor(function() return l:IsIntelEnabled('Sonar') end, 10), true)
    l:SetScriptBit('RULEUTC_WeaponToggle', true)
    WaitTicks(1)
    T.check('turned on on the water, it stays on', l:GetScriptBit('RULEUTC_WeaponToggle') and true or false, true)
    l:SetScriptBit('RULEUTC_WeaponToggle', false)
    Warp(l, land)
    T.check('put back on land', T.waitFor(function() return l:GetCurrentLayer() == 'Land' end, 10), true)
    T.check('on land again its sonar is off', T.waitFor(function() return not l:IsIntelEnabled('Sonar') end, 10), true)
    T.clear({ l })
end
