-- Checks of the balance table's rule rows given to the fixes (builder bugs2, ninth shift, 2026-12-12; clean-room
-- sim.md F-sim-239 and F-sim-229). TEST ONLY: appended after ui/tests/fixes_kit_sim.lua (run_test.ps1 -SimTest).
-- Armies as -ThreeArmies (army 2 the ally, army 3 the enemy). The wanted answers are the fixed game's; a Vanilla run
-- shows the original's.
--   p10a: the ten carriers' small, medium and large seats (Transport.ReforgedSmallSeats / ReforgedMediumSeats /
--         ReforgedLargeSeats), and the "load into transports" callback fitting by them (its load orders counted, not
--         carried out).
--   p10b: the Harbinger's personal bubble: shells stop at the bubble and strike the Harbinger, its shield takes the
--         damage, its health none; direct damage goes to the shield first, the overkill to the unit; once the bubble
--         is down the Harbinger has its own collision back.
do
    local function gone(u) return not u or u.Dead or u:BeenDestroyed() end
    local function at(T, bp, dx, dz, who)
        local x, z = math.floor(T.origin[1]) + dx, math.floor(T.origin[3]) + dz
        return CreateUnitHPR(bp, who or T.army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
    end

    FixTests['p10a_seats'] = function(T)
        local want = {
            uaa0107 = '6/3/1', uea0107 = '6/2/1', ura0107 = '6/2/1', xsa0107 = '8/4/1',
            uaa0104 = '12/6/3', uea0104 = '14/6/3', ura0104 = '10/4/2', xsa0104 = '16/8/4',
            xea0306 = '28/12/6', uea0203 = '1/1/0',
        }
        local ids = {}
        for id in want do table.insert(ids, id) end
        table.sort(ids)
        for _, id in ids do
            local tr = (__blueprints[id] or {}).Transport or {}
            T.check('seats of ' .. id .. ' (small/medium/large)', tostring(tr.ReforgedSmallSeats) .. '/'
                .. tostring(tr.ReforgedMediumSeats) .. '/' .. tostring(tr.ReforgedLargeSeats), want[id])
        end

        -- the callback: its load orders recorded instead of given; the sender may command army 1
        local real, realLoad = OkayToMessWithArmy, IssueTransportLoad
        local loads = {}
        OkayToMessWithArmy = function(army) return army == T.army end
        IssueTransportLoad = function(units, transport)
            local id = transport:GetEntityId()
            loads[id] = (loads[id] or 0) + table.getn(units)
        end
        local function case(label, carrierId, cargoId, n, wanted)
            local carrier = at(T, carrierId, 0, 40)
            local cargo = {}
            for i = 1, n do table.insert(cargo, at(T, cargoId, -14 + math.mod(i - 1, 8) * 4, 30 - math.floor((i - 1) / 8) * 4)) end
            WaitTicks(2)
            loads = {}
            local list = { carrier }
            for _, c in cargo do table.insert(list, c) end
            local ok = pcall(DoCallback, 'ReforgedLoadTransports', { Clear = true }, list)
            local got = loads[carrier:GetEntityId()] or 0
            local tr = __blueprints[carrierId].Transport or {}
            local cls = (__blueprints[cargoId].Transport or {}).TransportClass
            T.note(string.format('%s: %d of %d %s (class %s) given to %s (callback ran: %s; the seats derived from the ' ..
                'small count alone would be %s/%s)', label, got, n, cargoId, tostring(cls), carrierId, tostring(ok),
                tostring(tr.ReforgedSmallSeats and math.floor(tr.ReforgedSmallSeats / (tr.Class2AttachSize or 2))),
                tostring(tr.ReforgedSmallSeats and math.floor(tr.ReforgedSmallSeats / (tr.Class3AttachSize or 4)))))
            T.check(label, got, wanted)
            T.clear(cargo)
            T.clear({ carrier })
            WaitTicks(2)
        end
        case('the UEF gunship takes one tech 2 tank (medium 1)', 'uea0203', 'uel0202', 2, 1)
        case('the UEF tech 2 transport takes six tech 2 tanks (medium 6)', 'uea0104', 'uel0202', 8, 6)
        case('the Seraphim tech 1 transport takes one tech 3 unit (large 1)', 'xsa0107', 'xsl0303', 3, 1)
        case('the Continental takes twelve tech 2 tanks (medium 12)', 'xea0306', 'uel0202', 14, 12)
        case('the Aeon tech 2 transport takes twelve tech 1 tanks (small 12)', 'uaa0104', 'ual0201', 14, 12)
        OkayToMessWithArmy, IssueTransportLoad = real, realLoad
    end

    FixTests['p10b_bubble'] = function(T)
        local sh = (__blueprints['ual0303'].Defense or {}).Shield or {}
        T.check('the Harbinger has the personal bubble', sh.ReforgedPersonalBubble, true)
        local harb = at(T, 'ual0303', 0, 40)
        T.waitFor(function() local s = harb.MyShield return s and s:IsOn() and s:GetHealth() > 0 end, 10)
        WaitTicks(5)
        local s = harb.MyShield
        if not s then
            T.check('the Harbinger has a shield', false, true)
            return
        end
        T.check('its shield routes damage as a personal shield', s.ReforgedPersonal, true)
        T.check('its collision is the bubble while the bubble is up', harb.ReforgedBubbleSphere, true)
        -- shells of an enemy point defence: where they stop and what they strike
        local hits = { unit = 0, shield = 0, other = 0, dmin = 99, dmax = 0, off = 0 }
        local r = (sh.ShieldSize or 0) / 2
        local unitHits = 0
        local before = harb.OnDamage
        harb.OnDamage = function(self, instigator, amount, vector, damageType)
            if amount > 0 then unitHits = unitHits + 1 end
            return before(self, instigator, amount, vector, damageType)
        end
        -- (an enemy point defence: a structure stays where it is made; a mobile unit of the enemy is sent home)
        local tank = at(T, 'ueb2101', 0, 54, 3)
        for i = 1, tank:GetWeaponCount() do
            local w = tank:GetWeapon(i)
            local make = w.CreateProjectileAtMuzzle
            if make then
                w.CreateProjectileAtMuzzle = function(self, muzzle)
                    local p = make(self, muzzle)
                    if p then
                        local impact = p.OnImpact
                        p.OnImpact = function(pr, targetType, targetEntity)
                            local q, h = pr:GetPosition(), harb:GetPosition()
                            local d = math.sqrt((q[1] - h[1]) * (q[1] - h[1]) + (q[3] - h[3]) * (q[3] - h[3]))
                            if targetType == 'Unit' and targetEntity == harb then hits.unit = hits.unit + 1
                            elseif targetType == 'Shield' then hits.shield = hits.shield + 1
                            else
                                hits.other = hits.other + 1
                                if hits.other <= 3 then
                                    T.note(string.format('a shell struck %s at flat %.2f, height %.2f over the ground',
                                        tostring(targetType), d, q[2] - GetTerrainHeight(q[1], q[3])))
                                end
                            end
                            if targetEntity == harb or targetType == 'Shield' then
                                hits.dmin = math.min(hits.dmin, d)
                                hits.dmax = math.max(hits.dmax, d)
                                -- (off the sphere of the bubble's radius round the Harbinger's place)
                                local up = q[2] - h[2]
                                hits.off = math.max(hits.off, math.abs(math.sqrt(d * d + up * up) - r))
                            end
                            return impact(pr, targetType, targetEntity)
                        end
                    end
                    return p
                end
            end
        end
        local h0, s0 = harb:GetHealth(), s:GetHealth()
        IssueAttack({ tank }, harb)
        WaitSeconds(12)
        tank:Destroy()
        WaitTicks(5)
        T.note(string.format('shells: %d struck the Harbinger, %d a shield, %d elsewhere; flat distance from its middle ' ..
            '%.2f..%.2f, off the bubble sphere at most %.2f (radius %.2f); its OnDamage called %d times; health %d -> %d, shield %d -> %d',
            hits.unit, hits.shield, hits.other, hits.dmin, hits.dmax, hits.off, r, unitHits, h0,
            harb:GetHealth(), s0, s:GetHealth()))
        T.check('shells strike the Harbinger itself, not a shield entity', hits.unit > 0 and hits.shield == 0, true)
        T.check('they stop at the bubble: on the sphere of its radius (within 0.15)', hits.off <= 0.15, true)
        T.check('its health is whole while the bubble holds', harb:GetHealth(), h0)
        T.check('the bubble took the shells', s:GetHealth() < s0, true)
        -- direct damage: the shield first
        local foe = at(T, 'uel0201', 30, 60, 3)
        h0, s0 = harb:GetHealth(), s:GetHealth()
        Damage(foe, harb:GetPosition(), harb, 300, 'Normal')
        WaitTicks(1)
        T.note(string.format('300 direct: health %d -> %d, shield %d -> %d', h0, harb:GetHealth(), s0, s:GetHealth()))
        T.check('300 direct damage: health whole', harb:GetHealth(), h0)
        T.check('300 direct damage: the shield takes it', math.floor(s0 - s:GetHealth() + 0.5), 300)
        -- overkill reaches the unit
        h0, s0 = harb:GetHealth(), s:GetHealth()
        Damage(foe, harb:GetPosition(), harb, s0 + 500, 'Normal')
        WaitTicks(2)
        T.note(string.format('%d direct: health %d -> %d, shield %d -> %d, on %s', s0 + 500, h0, harb:GetHealth(), s0,
            s:GetHealth(), tostring(s:IsOn())))
        T.check('the overkill of 500 reaches its health', math.floor(h0 - harb:GetHealth() + 0.5), 500)
        T.check('with the bubble down its own collision is back', harb.ReforgedBubbleSphere == nil, true)
        T.clear({ foe, harb })
    end
end
