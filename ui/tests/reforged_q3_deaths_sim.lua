-- Experimental death blasts ahead of the unit, the Monkeylord's new one, the Ythotha's after its wreck (builder fact,
-- 2026-12-11; clean-room F-sim-379, with the "fixes" package's built-enough gates, F-sim-522). TEST ONLY, appended after
-- ui/tests/reforged_q3_kit_sim.lua.
local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end

local function DeathRadius(id, label)
    for _, w in __blueprints[id].Weapon or {} do
        if w.Label == label then return w.DamageRadius end
    end
end

-- the wrecks of blueprint `id` within r of place p
local function WrecksNear(p, r, id)
    local out = {}
    for _, e in GetReclaimablesInRect(p[1] - r, p[3] - r, p[1] + r, p[3] + r) or {} do
        if IsProp(e) and not e:BeenDestroyed() and e.AssociatedBP and string.lower(e.AssociatedBP) == id then
            table.insert(out, e)
        end
    end
    return out
end

-- an experimental `id` facing +z killed at (dx, dz); then an enemy generator 1.5 inside the blast's reach in front of
-- the point `ahead` of it, and one 1.5 outside it behind; which of them its death killed
local function Blast(T, id, ahead, r, dx, dz)
    local u = T.spawn(id, dx, dz, T.army, 0)
    WaitTicks(3)
    local q = u:GetOrientation()
    local fz = 1 - 2 * (q[1] * q[1] + q[2] * q[2])
    u:Kill(nil, 'Normal', 0)
    local front = T.spawn('ueb1101', dx, dz + ahead + r - 1.5, T.enemy)
    local back = T.spawn('ueb1101', dx, dz + ahead - r - 1.5, T.enemy)
    T.waitFor(function() return u:BeenDestroyed() end, 25)
    WaitTicks(2)
    local f, b = not Alive(front), not Alive(back)
    T.note(string.format('%s (forward z %.2f): the generator %.1f in front killed %s, the one %.1f behind killed %s',
        id, fz, ahead + r - 1.5, tostring(f), r + 1.5 - ahead, tostring(b)))
    T.clear({ front, back })
    for _, w in WrecksNear(T.pos(dx, dz), 12, id) do w:Destroy() end
    return f, b
end

Q3Tests['deaths 1 blasts ahead of the Megalith and the Colossus'] = function(T)
    for _, set in { { 'xrl0403', 'MegalithDeath', 2.5 }, { 'ual0401', 'CollossusDeath', 5 } } do
        local id, r, a = set[1], DeathRadius(set[1], set[2]), set[3]
        local f, b = Blast(T, id, a, r, -10, 40)
        if T.reforged then
            T.check(id .. ': the blast, ' .. a .. ' ahead, reaches the one in front', f, true)
            T.check(id .. ': and not the one behind', b, false)
        else
            T.check(id .. ' Vanilla: the blast at its centre misses the one in front', f, false)
            T.check(id .. ' Vanilla: and reaches the one behind', b, true)
        end
    end
end

Q3Tests['deaths 2 the Monkeylord'] = function(T)
    local f, b = Blast(T, 'url0402', 3, 6, -10, 40)
    if T.reforged then
        T.check('url0402: a death blast 3 ahead reaches the one in front', f, true)
        T.check('url0402: and not the one behind', b, false)
    else
        -- (the game's own: its blueprint's death weapon, 4000 in radius 7, at its centre)
        T.check('url0402 Vanilla: the blast at its centre misses the one in front', f, false)
        T.check('url0402 Vanilla: and reaches the one behind', b, true)
    end
    -- built to 95 %: no blast (its own rule; the eggs' and sonar parts are the "fixes" package's)
    local brain = ArmyBrains[T.army]
    local eng = T.spawn('url0309', -24, 40)
    WaitTicks(3)
    eng:SetBuildRate(__blueprints['url0402'].Economy.BuildTime / 8)
    IssueBuildMobile({ eng }, { T.origin[1] - 10, 0, T.origin[3] + 40 }, 'url0402', {})
    local u
    T.waitFor(function()
        brain:GiveResource('MASS', 1000000)
        brain:GiveResource('ENERGY', 10000000)
        u = eng:GetFocusUnit()
        return u and u:GetFractionComplete() >= 0.95
    end, 60)
    IssueClearCommands({ eng })
    eng:Destroy()
    if u then
        local frac = u:GetFractionComplete()
        u:Kill(nil, 'Normal', 0)
        local front = T.spawn('ueb1101', -10, 40 + 3 + 6 - 1.5, T.enemy)
        local near = T.spawn('ueb1101', -10, 43, T.enemy)
        T.waitFor(function() return u:BeenDestroyed() end, 25)
        WaitTicks(2)
        T.check(string.format('a Monkeylord killed at %.2f built: no blast', frac), Alive(front) and Alive(near), true)
        T.clear({ front, near })
    else
        T.check('a part-built Monkeylord to kill', false, true)
    end
end

Q3Tests['deaths 3 the Ythotha blasts after its wreck'] = function(T)
    local r = DeathRadius('xsl0401', 'CollossusDeath')
    local u = T.spawn('xsl0401', -10, 40, T.army, 0)
    WaitTicks(3)
    local at = u:GetPosition()
    at = { at[1], at[2], at[3] }
    u:Kill(nil, 'Normal', 0)
    local g = T.spawn('ueb1101', -10, 40 + r - 1.5, T.enemy)
    local hit, wreck = nil, nil
    for i = 1, 250 do
        WaitTicks(1)
        if not hit and not Alive(g) then hit = i end
        if not wreck and WrecksNear(at, 6, 'xsl0401')[1] then wreck = i end
        if hit and wreck then break end
    end
    T.note(string.format('the Ythotha: its blast %s, its wreck %s ticks after its death', tostring(hit), tostring(wreck)))
    T.check('the blast came', hit ~= nil, true)
    if T.reforged then
        T.check('the blast comes after the wreck is made', hit and wreck and hit >= wreck, true)
    else
        T.check('Vanilla: the blast comes before the wreck', hit and wreck and hit < wreck, true)
    end
    T.clear({ g })
    for _, w in WrecksNear(at, 12, 'xsl0401') do w:Destroy() end
    for _, b in ArmyBrains[T.army]:GetListOfUnits(categories.xsl0402, false) do b:Destroy() end
end
