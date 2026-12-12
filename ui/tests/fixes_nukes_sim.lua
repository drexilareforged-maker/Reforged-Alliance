-- Checks of the strategic nuke fix (builder bugs2, 2026-12-11; clean-room sim.md group F, F-sim-502, and the nuke
-- clause of F-sim-504). TEST ONLY: appended after ui/tests/fixes_kit_sim.lua (run_test.ps1 -SimTest). Armies as
-- -ThreeArmies; every unit here is the player's (nukes hurt friends too), so no AI moves them. Each check logs what
-- the game did; the wanted answers are the fixed game's (a Vanilla run shows the original's).
-- A UEF strategic missile launcher (inner ring 70000 within 30, outer ring 500 within 40) fires at dry land P:
--   - a tank 38 from P stands under the bubble of a tech 2 shield generator 48 from P (its bubble, radius 13, spans
--     35 to 61: in the outer ring only): the bubble does not shield it from a strategic blast, so the tank dies; the
--     generator, outside the blast (and the blast's tree-felling rings, 45), takes nothing;
--   - a Continental with its shield up and two tanks aboard, about 15 from P, dies with its cargo.
-- Then a commander killed 10 from a Continental with its shield up: its death blast kills the Continental.
-- Then a Seraphim strategic missile launcher at P fires at a point 20 from itself: it is caught in its own blast.
-- Then the Seraphim experimental launcher (timed rings: inner 45 over 12 s, outer 60 over 5 s), 20 from P, fires at P:
-- a tank 55 from P under the bubble of a shield generator 64 from P (outside the blast) dies, the bubble neither
-- absorbs nor takes anything, the generator takes nothing, and the launcher is hurt by its own blast.
FixTests['nukes'] = function(T)
    local function alive(u) return u and not u.Dead and not u:BeenDestroyed() end
    local function health(u) return alive(u) and u:GetHealth() or 0 end
    local o = T.origin
    -- dry land for the blast: a point 110 from the commander with no water within 50 of it
    local px, pz
    for k = 0, 15 do
        local a = k * math.pi / 8
        local x, z = o[1] + 110 * math.cos(a), o[3] + 110 * math.sin(a)
        local dry = true
        for r = 0, 50, 10 do
            for j = 0, 7 do
                local b = j * math.pi / 4
                local xx, zz = x + r * math.cos(b), z + r * math.sin(b)
                if GetSurfaceHeight(xx, zz) > GetTerrainHeight(xx, zz) then dry = false end
            end
        end
        if dry then px, pz = x, z break end
    end
    if not px then
        T.check('502: dry land for the blast', false, true)
        return
    end
    local function place(bp, x, z, who) return CreateUnitHPR(bp, who or T.army, x, GetTerrainHeight(x, z), z, 0, 0, 0) end
    -- the ray from the commander through P, and the side of it
    local dx, dz = px - o[1], pz - o[3]
    local len = math.sqrt(dx * dx + dz * dz)
    dx, dz = dx / len, dz / len
    local sx, sz = -dz, dx
    local function nuke(launcher, x, z)
        launcher:GiveNukeSiloAmmo(1)
        WaitTicks(2)
        IssueNuke({ launcher }, { x, GetTerrainHeight(x, z), z })
    end

    -- energy for the shields' upkeep (a Continental's alone is 400 a second in Reforged)
    local power = { place('ueb1301', o[1] - dz * 30, o[3] + dx * 30), place('ueb1301', o[1] - dz * 42, o[3] + dx * 42),
        place('ueb1301', o[1] - dz * 54, o[3] + dx * 54) }
    -- (1) the strategic blast
    local tank = place('uel0201', px + dx * 38, pz + dz * 38)
    local gen = place('ueb4202', px + dx * 48, pz + dz * 48)
    local cont = place('xea0306', px + sx * 15, pz + sz * 15)
    local riders = { place('uel0201', px + sx * 19, pz + sz * 15), place('uel0201', px + sx * 11, pz + sz * 15) }
    local sml = place('ueb2305', o[1] - dx * 30, o[3] - dz * 30)
    WaitTicks(5)
    IssueTransportLoad(riders, cont)
    T.waitFor(function() return table.getn(cont:GetCargo() or {}) >= 2 end, 60)
    T.waitFor(function() return cont:ShieldIsOn() and gen:ShieldIsOn() end, 30)
    WaitSeconds(3)
    local g0, n = gen:GetHealth(), table.getn(cont:GetCargo() or {})
    local cp = cont:GetPosition()
    T.note(string.format('502: the Continental carries %d, its shield %s at %.0f, %.1f from P', n,
        cont:ShieldIsOn() and 'up' or 'DOWN', cont.MyShield and cont.MyShield:GetHealth() or -1,
        VDist2(cp[1], cp[3], px, pz)))
    T.check('504: the set-up: the shield is up before the nuke', cont:ShieldIsOn(), true)
    T.check('502: the set-up: the bubble is up before the nuke', gen:ShieldIsOn(), true)
    nuke(sml, px, pz)
    local hit = T.waitFor(function() return not alive(tank) or not alive(cont) end, 120)
    WaitSeconds(12)
    T.note(string.format('502: the nuke at (%.0f, %.0f): the tank under the bubble %s; the generator 48 out %.0f -> %s; ' ..
        'the bubble %s', px, pz, alive(tank) and string.format('lives at %.0f', tank:GetHealth()) or 'is dead', g0,
        alive(gen) and string.format('%.0f', gen:GetHealth()) or 'dead',
        alive(gen) and gen.MyShield and string.format('%.0f', gen.MyShield:GetHealth()) or '-'))
    T.check('502: the nuke went off', hit, true)
    T.check('502: a tank under a bubble in the outer ring takes the blast', alive(tank), false)
    T.check('502: a shield generator outside the blast takes nothing', alive(gen) and gen:GetHealth() == g0, true)
    local left = 0
    for _, r in riders do if alive(r) then left = left + 1 end end
    T.note(string.format('504: the shielded Continental %s, %d of its cargo alive', alive(cont) and
        string.format('lives at %.0f', cont:GetHealth()) or 'is dead', left))
    T.check('504: a strategic blast kills a shielded Continental', alive(cont), false)
    T.check('504: and its cargo', left, 0)
    T.clear({ tank, gen, cont, sml })
    T.clear(riders)

    -- (2) a commander's death blast beside a shielded Continental
    local cont2 = place('xea0306', px + sx * 10, pz + sz * 10)
    local cdr = place('uel0001', px, pz)
    WaitSeconds(6)
    local c0 = health(cont2)
    T.note(string.format('504: a Continental 10 from a commander, its shield %s at %.0f', cont2:ShieldIsOn() and 'up' or
        'DOWN', cont2.MyShield and cont2.MyShield:GetHealth() or -1))
    T.check('504: the set-up: the shield is up before the death blast', cont2:ShieldIsOn(), true)
    cdr:Kill()
    T.waitFor(function() return not alive(cont2) end, 30)
    T.note(string.format('504: after the commander\'s death blast the Continental %s', alive(cont2) and
        string.format('lives at %.0f of %.0f', cont2:GetHealth(), c0) or 'is dead'))
    T.check("504: a commander's death blast still hurts a shielded Continental", not alive(cont2) or health(cont2) < c0,
        true)
    T.clear({ cont2, cdr })
    WaitSeconds(3)

    -- (3) a Seraphim launcher's own blast (the original's Seraphim blast never hurt its launcher)
    local own = place('xsb2305', px, pz)
    WaitSeconds(2)
    local h0 = own:GetHealth()
    nuke(own, px + dx * 20, pz + dz * 20)
    T.waitFor(function() return not alive(own) or own:GetHealth() < h0 end, 120)
    WaitSeconds(3)
    T.note('502: the Seraphim launcher 20 from its own impact ' .. (alive(own) and string.format('lives at %.0f of %.0f',
        own:GetHealth(), h0) or 'is dead'))
    T.check('502: a Seraphim launcher is caught in its own blast', not alive(own) or own:GetHealth() < h0, true)
    T.clear({ own })
    WaitSeconds(3)

    -- (4) the Seraphim experimental launcher's timed rings
    local yol = place('xsb2401', px + sx * 20, pz + sz * 20)
    local tank4 = place('uel0201', px - dx * 55, pz - dz * 55)
    local gen4 = place('ueb4202', px - dx * 64, pz - dz * 64)
    local function bubble(g) return alive(g) and g.MyShield and g.MyShield:GetHealth() or -1 end
    T.waitFor(function() return gen4:ShieldIsOn() end, 30)
    WaitSeconds(3)
    local y0, b0, g40 = yol:GetHealth(), bubble(gen4), gen4:GetHealth()
    T.check('502: the set-up: the bubble over the tank is up', gen4:ShieldIsOn(), true)
    nuke(yol, px, pz)
    T.waitFor(function()
        return not alive(tank4) or not alive(yol) or yol:GetHealth() < y0 or bubble(gen4) < b0
    end, 150)
    WaitSeconds(14)
    T.note(string.format('502: the experimental blast at P: the tank 55 out under the bubble %s; the bubble %.0f -> %.0f; ' ..
        'the generator 64 out %.0f -> %s; the launcher 20 out %s', alive(tank4) and string.format('lives at %.0f',
        tank4:GetHealth()) or 'is dead', b0, bubble(gen4), g40, alive(gen4) and string.format('%.0f', gen4:GetHealth())
        or 'dead', alive(yol) and string.format('lives at %.0f of %.0f', yol:GetHealth(), y0) or 'is dead'))
    T.check('502: a tank under a bubble in the experimental blast takes it', alive(tank4), false)
    T.check('502: the bubble neither absorbs nor takes the experimental blast', bubble(gen4) >= b0, true)
    T.check('502: the generator outside the experimental blast takes nothing', alive(gen4) and gen4:GetHealth(), g40)
    T.check('502: the experimental launcher is hurt by its own blast', not alive(yol) or yol:GetHealth() < y0, true)
    T.clear({ yol, tank4, gen4 })
    T.clear(power)
end
