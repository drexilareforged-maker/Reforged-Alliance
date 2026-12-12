-- The Loyalist's charge rows and the HARMS's sinking (builder fact, 2026-12-12; clean-room F-sim-385, F-sim-393;
-- clarifications.md section 6). TEST ONLY, appended after ui/tests/reforged_q3_kit_sim.lua (see there).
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

-- the Loyalist's four charge fields: in the blueprint in a Reforged game, absent in Vanilla; and, in both, no charge
Q3Tests['sinking 1 loyalist'] = function(T)
    local bp = __blueprints['url0303']
    local phys = bp.Physics or {}
    if T.reforged then
        T.check('Reforged: ChargeSpeedMult 1.75', phys.ChargeSpeedMult, 1.75)
        T.check('Reforged: ChargeAccMult 2', phys.ChargeAccMult, 2)
        T.check('Reforged: SecondsBeforeChargeKicksIn 3', bp.SecondsBeforeChargeKicksIn, 3)
        T.check('Reforged: SecondsBeforeExplosionWhenCharging 6', bp.SecondsBeforeExplosionWhenCharging, 6)
    else
        T.check('Vanilla: no charge speed field', phys.ChargeSpeedMult, nil)
        T.check('Vanilla: no charge acceleration field', phys.ChargeAccMult, nil)
        T.check('Vanilla: no charge delay field', bp.SecondsBeforeChargeKicksIn, nil)
        T.check('Vanilla: no charge explosion field', bp.SecondsBeforeExplosionWhenCharging, nil)
    end
    -- a Loyalist ordered to move for 9 s (past both the 3 s and the 6 s of the fields): it neither speeds up nor explodes
    local l = T.spawn('url0303', 0, -30)
    WaitTicks(5)
    local p0 = l:GetPosition()
    local target = T.pos(45, -30)
    IssueMove({ l }, target)
    -- (the path queue can be busy for some seconds: it starts walking when it starts)
    T.waitFor(function()
        local p = l:GetPosition()
        return (p[1] - p0[1]) ^ 2 + (p[3] - p0[3]) ^ 2 > 1
    end, 25)
    local ps = l:GetPosition()
    WaitTicks(90)
    local p1 = l:GetPosition()
    local dist = math.sqrt((p1[1] - ps[1]) ^ 2 + (p1[3] - ps[3]) ^ 2)
    local speed = phys.MaxSpeed or 2
    T.note(string.format('the Loyalist moved %.1f in the 9 s after it set off, MaxSpeed %s', dist, tostring(phys.MaxSpeed)))
    T.check('the Loyalist is alive after 9 s of moving (no charge explosion)', not T.gone(l) and not l.Dead, true)
    T.check('its health is whole', l:GetHealth() >= l:GetMaxHealth() - 0.5, true)
    T.check(string.format('it moved no faster than its speed (%.1f of at most %.1f)', dist, speed * 9 + 1),
        dist <= speed * 9 + 1, true)
    T.clear({ l })
end

-- F-sim-393
Q3Tests['sinking 2 harms'] = function(T)
    local sea = Water(T, 4)
    if not sea then
        T.note('no deep water near the start: the HARMS is not checked')
        return
    end
    local function OnWater(who, dx, id)
        local x = sea[1] + (dx or 0)
        return CreateUnitHPR(id or 'xrb2308', who or T.army, x, GetSurfaceHeight(x, sea[2]), sea[2], 0, 0, 0)
    end
    local eye = OnWater(T.enemy, 6, 'ues0103')
    local friend = OnWater(T.ally, -6, 'ues0103')
    WaitTicks(5)
    local h = OnWater()
    local y0 = h:GetPosition()[2]
    local ext0 = h:GetCollisionExtents()
    local top0 = ext0 and ext0.Max[2]
    WaitTicks(60)
    if not T.reforged then
        T.check('Vanilla: no sinking of ours', h.ReforgedHarmsDown == nil and h.ReforgedHarmsStarted == nil, true)
        local ext = h:GetCollisionExtents()
        T.check('Vanilla: its box is where it was', ext and top0 and math.abs(ext.Max[2] - top0) < 0.01, true)
        T.clear({ h, eye, friend })
        return
    end
    local bp = __blueprints['xrb2308']
    T.check('the numbers are in the blueprint (acceleration 0.5)', bp.Reforged and bp.Reforged.SinkAcceleration, 0.5)
    local depth = y0 - GetTerrainHeight(sea[1], sea[2])
    local want = math.min(0.5 * 0.5 * 3.4 * 3.4, depth)
    T.check('it has finished sinking within 6 s', h.ReforgedHarmsDone, true)
    T.near('it sank 0.5 x 0.5 x 3.4 x 3.4 (or to the bottom)', h.ReforgedHarmsDown, want, 0.05)
    local ext = h:GetCollisionExtents()
    T.near('its collision box went down by the same', ext and top0 and (top0 - ext.Max[2]) or -1, want, 0.05)
    T.near('its place (the unit itself) did not change height', h:GetPosition()[2], y0, 0.01)
    T.check('its health and army are its own (the same unit)', h:GetArmy() == T.army and h:GetHealth() > 0, true)
    T.check('only the enemy that had seen it got the vision flash (the ally did not)', h.ReforgedHarmsFlashed, 1)
    -- one made and killed during the sinking: it keeps sinking while it dies, no error
    local k = OnWater(T.army, 14)
    WaitTicks(12)
    local before = k.ReforgedHarmsDown or 0
    k:Kill()
    WaitTicks(15)
    T.check('a HARMS that dies while it sinks does not stop sinking (or is already gone)',
        T.gone(k) or (k.ReforgedHarmsDown or 0) >= before, true)
    T.check('it started the sinking when it was made', k.ReforgedHarmsStarted, true)
    T.clear({ h, k, eye, friend })
end
