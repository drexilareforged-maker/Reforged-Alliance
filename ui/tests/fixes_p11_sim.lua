-- Checks of the shields of a carried unit (builder bugs2, eleventh shift, 2026-12-12; clean-room sim.md F-sim-229 and
-- F-sim-230, reader R-q8). TEST ONLY: appended after ui/tests/fixes_kit_sim.lua (run_test.ps1 -SimTest). Armies as
-- -ThreeArmies (army 3 the enemy). The wanted answers are the fixed game's; a Vanilla run shows the original's.
--   p11a: a unit with a PersonalShield (the Aeon heavy tank ual0202) loaded into a transport keeps its shield up (toggle
--         bit on, the shield takes a hit); switched off it goes off, switched on again it goes off at once (the bit
--         stays on); unloaded the shield is enabled (it had been switched off) and is up after its energy recharge time.
--   p11b: the same unit with its shield collapsed by a hit aboard: it does not come back while carried (the bit stays
--         on); unloaded it is up again after the energy recharge time with its health full.
--   p11c: a personal bubble (the Harbinger ual0303) and a plain bubble (the UEF mobile shield uel0307) loaded go off
--         (the bubble's collision is the unit's own again); a toggle on aboard sends them off again; unloaded they are
--         up after the recharge time, a bubble the player had switched off before the load included.
do
    local function alive(u) return u and not u.Dead and not u:BeenDestroyed() end
    local function at(T, bp, dx, dz, who)
        local x, z = math.floor(T.origin[1]) + dx, math.floor(T.origin[3]) + dz
        return CreateUnitHPR(bp, who or T.army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
    end
    local function topUp(T)
        local brain = ArmyBrains[T.army]
        brain:GiveResource('MASS', 1000000)
        brain:GiveResource('ENERGY', 10000000)
    end
    local function dry(T, list, r)
        local ox, oz = math.floor(T.origin[1]), math.floor(T.origin[3])
        for _, c in list do
            local ok = true
            for x = c[1] - r, c[1] + r, 2 do
                for z = c[2] - r, c[2] + r, 2 do
                    if GetSurfaceHeight(ox + x, oz + z) > GetTerrainHeight(ox + x, oz + z) then ok = false end
                end
            end
            if ok then return c[1], c[2] end
        end
        return list[1][1], list[1][2]
    end
    local spots = { { 40, 40 }, { 40, -40 }, { -40, 40 }, { -40, -40 }, { 60, 0 }, { 0, 60 }, { -60, 0 }, { 0, -60 },
                    { 80, 80 }, { -80, 80 }, { 80, -80 }, { -80, -80 } }
    local function up(u) return u.MyShield and u.MyShield:IsOn() and true or false end
    -- up with its mesh and collision: the on state's charge-up is over (the state reports IsOn from its start)
    local function fullyUp(u) return up(u) and u.MyShield.OffHealth == -1 and true or false end
    local function bit(u) return u:GetScriptBit('RULEUTC_ShieldToggle') and true or false end

    -- the unit made at the spot, up and settled; a carrier beside it; an enemy that cannot be hurt (its hits' source)
    local function setup(T, id, carrier, n)
        local cx, cz = dry(T, spots, 8)
        local foe = at(T, 'uel0201', cx + 100, cz + 100, 3)
        foe:SetCanTakeDamage(false)
        local u = at(T, id, cx, cz)
        local tr = at(T, carrier or 'uea0104', cx + 10, cz)
        topUp(T)
        T.waitFor(function() topUp(T) return up(u) end, 12)
        WaitSeconds(2)
        return u, tr, foe, cx, cz
    end
    local function load(T, u, tr)
        IssueTransportLoad({ u }, tr)
        return T.waitFor(function() topUp(T) return u:IsUnitState('Attached') end, 50)
    end
    local function unload(T, u, tr)
        local p = tr:GetPosition()
        IssueTransportUnload({ tr }, { p[1] + 15, p[2], p[3] })
        return T.waitFor(function() topUp(T) return not u:IsUnitState('Attached') end, 50)
    end
    -- seconds (to a tenth) until the unit's shield is up, within `limit`; nil when it is not
    local function secondsUp(T, u, limit)
        for i = 1, limit * 10 do
            topUp(T)
            if fullyUp(u) then return i / 10 end
            WaitTicks(1)
        end
        return nil
    end
    local function drain(u)
        return (__blueprints[u:GetUnitId()].Defense.Shield.ShieldEnergyDrainRechargeTime or 10)
    end

    FixTests['p11a_personal'] = function(T)
        local u, tr, foe = setup(T, 'ual0202', 'uea0104')
        local sh = __blueprints['ual0202'].Defense.Shield or {}
        T.check('a: the Aeon heavy tank has a PersonalShield', sh.PersonalShield, true)
        T.check('a: the set-up: its shield is up', up(u), true)
        if not u.MyShield then return end
        T.check('a: the set-up: its toggle bit is on', bit(u), true)
        local s = u.MyShield
        T.check('a: it is loaded', load(T, u, tr), true)
        WaitSeconds(3)
        T.check('a: loaded, its shield stays up', up(u), true)
        T.check('a: loaded, its toggle bit stays on', bit(u), true)
        T.check('a: loaded, the shield toggle stays in the order panel', u:TestToggleCaps('RULEUTC_ShieldToggle') and true or false, true)
        local h0, s0 = u:GetHealth(), s:GetHealth()
        Damage(foe, u:GetPosition(), u, 100, 'Normal')
        WaitTicks(2)
        T.note(string.format('a: 100 damage aboard: health %d -> %d, shield %d -> %d', h0, u:GetHealth(), s0, s:GetHealth()))
        T.check('a: the shield takes a hit aboard', s:GetHealth() < s0, true)
        T.check('a: its health is whole', u:GetHealth(), h0)
        -- off works; on goes straight back to off, the bit stays on
        u:OnScriptBitClear(0)
        WaitTicks(5)
        T.check('a: switched off aboard, the shield is off', up(u), false)
        -- (the engine refuses a script-bit toggle of a unit carried by a transport, so the bit does not move aboard)
        u:OnScriptBitSet(0)
        WaitSeconds(drain(u) + 4)
        T.check('a: switched on aboard, the shield is still off', up(u), false)
        T.check('a: switched on aboard, the bit stays on', bit(u), true)
        -- unload: enabled, up after the energy recharge time
        T.check('a: it is unloaded', unload(T, u, tr), true)
        local t = secondsUp(T, u, drain(u) + 12)
        T.note('a: unloaded, the shield was up after ' .. tostring(t) .. ' s (energy recharge time ' .. drain(u) .. ' s)')
        T.check('a: unloaded, its shield is up again', t ~= nil, true)
        T.check('a: unloaded, up only after the energy recharge time', t ~= nil and t >= drain(u) - 0.6, true)
        T.check('a: unloaded, the bit is on', bit(u), true)
        T.clear({ u, tr, foe })
    end

    FixTests['p11b_collapse'] = function(T)
        local u, tr, foe = setup(T, 'ual0202', 'uea0104')
        if not u.MyShield then T.check('b: it has a shield', false, true) return end
        local s = u.MyShield
        T.check('b: it is loaded', load(T, u, tr), true)
        WaitSeconds(2)
        T.check('b: loaded, its shield is up', up(u), true)
        if not up(u) then T.clear({ u, tr, foe }) return end   -- (the original: switched off aboard; the rest needs it)
        local rt = (__blueprints['ual0202'].Defense.Shield.ShieldRechargeTime or 10)
        local h0 = u:GetHealth()
        Damage(foe, u:GetPosition(), u, s:GetHealth() + 200, 'Normal')
        WaitTicks(3)
        T.note(string.format('b: a hit of more than the shield: health %d -> %d, shield up %s', h0, u:GetHealth(), tostring(up(u))))
        T.check('b: the hit collapses the shield', up(u), false)
        T.check('b: the overkill reaches the unit', u:GetHealth() < h0, true)
        WaitSeconds(rt + drain(u) + 5)
        T.check('b: its recharge over, it does not come back aboard', up(u), false)
        T.check('b: the bit stays on', bit(u), true)
        T.check('b: it is unloaded', unload(T, u, tr), true)
        local t = secondsUp(T, u, drain(u) + 12)
        T.note('b: unloaded, the shield was up after ' .. tostring(t) .. ' s')
        T.check('b: unloaded, its shield is up again', t ~= nil, true)
        T.check('b: its shield health is full (a damage collapse)', math.floor(s:GetHealth() + 0.5) >= math.floor(s:GetMaxHealth() - 0.5) - 100, true)
        T.clear({ u, tr, foe })
    end

    FixTests['p11c_bubbles'] = function(T)
        -- the personal bubble
        local u, tr, foe = setup(T, 'ual0303', 'uea0104')
        if not u.MyShield then T.check('c: the Harbinger has a shield', false, true) return end
        T.check('c: the Harbinger is a bubble that is not a PersonalShield', __blueprints['ual0303'].Defense.Shield.PersonalShield == true, false)
        T.check('c: the set-up: its bubble is up', up(u), true)
        T.check('c: it is loaded', load(T, u, tr), true)
        WaitSeconds(2)
        T.check('c: loaded, its bubble is off', up(u), false)
        T.check('c: loaded, its collision is its own again', u.ReforgedBubbleSphere == nil, true)
        u:OnScriptBitSet(0)
        WaitSeconds(drain(u) + 3)
        T.check('c: switched on aboard, it is off again', up(u), false)
        T.check('c: switched on aboard, the bit stays on', bit(u), true)
        T.check('c: it is unloaded', unload(T, u, tr), true)
        local t = secondsUp(T, u, drain(u) + 12)
        T.note('c: the Harbinger unloaded, its bubble was up after ' .. tostring(t) .. ' s')
        T.check('c: unloaded, the bubble is up after the recharge time', t ~= nil and t >= drain(u) - 0.6, true)
        T.check('c: unloaded, its collision is the bubble again', u.ReforgedBubbleSphere, true)
        T.clear({ u, tr, foe })

        -- the plain bubble, switched off by the player before the load
        u, tr, foe = setup(T, 'uel0307', 'uea0104')
        if not u.MyShield then T.check('c: the mobile shield has a shield', false, true) return end
        u:OnScriptBitClear(0)
        WaitTicks(5)
        T.check('c: the set-up: the mobile shield is switched off', up(u), false)
        T.check('c: the mobile shield is loaded', load(T, u, tr), true)
        WaitSeconds(2)
        T.check('c: loaded, it stays off', up(u), false)
        T.check('c: it is unloaded', unload(T, u, tr), true)
        t = secondsUp(T, u, drain(u) + 12)
        T.note('c: the mobile shield, switched off before the load, unloaded: up after ' .. tostring(t) .. ' s')
        T.check('c: unloaded, a bubble the player had switched off is enabled', t ~= nil, true)
        T.check('c: unloaded, its bit is on', bit(u), true)
        T.clear({ u, tr, foe })
    end
end
