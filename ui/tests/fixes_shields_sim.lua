-- Checks of the shield fixes (builder bugs2, 2026-12-11; clean-room sim.md group F, "Shields"). TEST ONLY: appended
-- after ui/tests/fixes_kit_sim.lua (run_test.ps1 -SimTest). Armies as -ThreeArmies (the enemy is army 3). Each check
-- logs what the game did; the wanted answers are the fixed game's (a Vanilla run shows the original's).
--   F-sim-500: a Titan's personal shield takes the Titan's damage, splash included, by the Titan's armour counted once;
--              under an allied bubble the bubble takes its share first, then the personal shield, and only what the
--              personal shield cannot hold reaches the Titan (each amount checked to within 1).
--   F-sim-504: a Continental with its shield up keeps its hull and its cargo whole under area damage; with the shield
--              down they take damage again.
FixTests['shields'] = function(T)
    local function alive(u) return u and not u.Dead and not u:BeenDestroyed() end
    local function health(u) return alive(u) and u:GetHealth() or 0 end
    local function near(a, b) return math.abs(a - b) <= 1 end
    local foe = T.spawn('uel0201', 120, 120, 3)
    foe:SetCanTakeDamage(false)
    -- energy for the shields' upkeep (the Continental's alone is 400 a second in Reforged)
    local power = T.spawn('ueb1301', -30, -30)
    local function shieldHealth(u) return u.MyShield and u.MyShield:GetHealth() or -1 end
    local function fullShield(u) u.MyShield:SetHealth(u.MyShield, u.MyShield:GetMaxHealth()) end
    local function at(u, dx, dz)
        local p = u:GetPosition()
        return { p[1] + dx, p[2], p[3] + dz }
    end

    -- F-sim-500 (a): splash landing 3 from a Titan, radius 4
    local titan = T.spawn('uel0303', 30, 30)
    WaitSeconds(2)
    local h0, s0 = titan:GetHealth(), shieldHealth(titan)
    DamageArea(foe, at(titan, 3, 0), 4, 300, 'Normal', false)
    WaitTicks(2)
    local h1, s1 = health(titan), shieldHealth(titan)
    T.note(string.format('500: splash beside the Titan: health %.0f -> %.0f, shield %.0f -> %.0f', h0, h1, s0, s1))
    T.check('500: splash beside a shielded Titan leaves its health whole', h1, h0)
    T.check('500: and its shield takes all 300', near(s1, s0 - 300), true)
    -- (a2) the Titan's armour at 0.5 for Normal damage: the shield takes 150 of 300 (armour counted twice: 75)
    titan:AlterArmor('Normal', 0.5)
    h0, s0 = titan:GetHealth(), shieldHealth(titan)
    DamageArea(foe, at(titan, 3, 0), 4, 300, 'Normal', false)
    WaitTicks(2)
    h1, s1 = health(titan), shieldHealth(titan)
    titan:AlterArmor('Normal', 1)
    T.note(string.format('500: the same splash at armour 0.5: health %.0f -> %.0f, shield %.0f -> %.0f', h0, h1, s0, s1))
    T.check('500: armour 0.5: the health stays whole', h1, h0)
    T.check('500: armour 0.5: the shield takes 150 (the armour counted once)', near(s1, s0 - 150), true)

    -- (b) under an allied tech 2 bubble, 3000 dealt at the Titan itself (inside the bubble, which the original's
    -- engine does not let absorb a blast that starts inside it): the personal shield takes its full health, the rest
    -- reaches the Titan once
    local bubble = T.spawn('ueb4202', 30, 40)
    WaitSeconds(3)
    titan:SetHealth(titan, titan:GetMaxHealth())
    fullShield(titan)
    local b0 = shieldHealth(bubble)
    h0, s0 = titan:GetHealth(), shieldHealth(titan)
    DamageArea(foe, at(titan, 0, 0), 3, 3000, 'Normal', false)
    WaitTicks(2)
    h1, s1 = health(titan), shieldHealth(titan)
    local b1 = shieldHealth(bubble)
    local want = math.max(0, h0 - math.max(0, 3000 - s0))
    T.note(string.format('500: 3000 at the Titan under a bubble: bubble %.0f -> %.0f, personal %.0f -> %.0f, health ' ..
        '%.0f -> %.0f (wanted %.0f)', b0, b1, s0, s1, h0, h1, want))
    T.check('500: the personal shield takes what it holds', s1 <= 0, true)
    T.check('500: and only the rest reaches the Titan, once', near(h1, want), true)

    -- (c) a second Titan 8 inside the bubble's edge (radius 13); 1500 dealt from 2 outside the edge (radius 9) with the
    -- bubble at 1000: the bubble takes 1000, the personal shield the 500 left, the Titan nothing
    local t2 = T.spawn('uel0303', 30, 48)
    WaitSeconds(3)
    bubble.MyShield:SetHealth(bubble.MyShield, 1000)
    b0, h0, s0 = shieldHealth(bubble), t2:GetHealth(), shieldHealth(t2)
    local o = bubble:GetPosition()
    DamageArea(foe, { o[1], GetTerrainHeight(o[1], o[3] + 15), o[3] + 15 }, 9, 1500, 'Normal', false)
    WaitTicks(2)
    b1, h1, s1 = shieldHealth(bubble), health(t2), shieldHealth(t2)
    T.note(string.format('500: 1500 from outside the bubble at 1000: bubble %.0f -> %.0f, personal %.0f -> %.0f, ' ..
        'health %.0f -> %.0f', b0, b1, s0, s1, h0, h1))
    T.check('500: the bubble takes its 1000 first', b1 <= 0, true)
    T.check('500: then the personal shield takes the 500 left', near(s1, s0 - 500), true)
    T.check('500: and the Titan under both takes nothing', h1, h0)
    T.clear({ titan, t2, bubble })

    -- F-sim-504: a Continental with six tanks, its shield up, then down
    local cont = T.spawn('xea0306', -30, 40)
    local tanks = {}
    for i = 1, 6 do table.insert(tanks, T.spawn('uel0201', -42 + i * 4, 30)) end
    WaitTicks(5)
    IssueTransportLoad(tanks, cont)
    T.waitFor(function() return table.getn(cont:GetCargo() or {}) >= 6 end, 60)
    local n = table.getn(cont:GetCargo() or {})
    WaitSeconds(3)
    local function cargoHealth()
        local sum = 0
        for _, t in tanks do if alive(t) then sum = sum + t:GetHealth() end end
        return sum
    end
    local ch0, hh0, sh0 = cargoHealth(), cont:GetHealth(), shieldHealth(cont)
    local up = cont:ShieldIsOn()
    DamageArea(foe, at(cont, 0, 0), 6, 250, 'Normal', false)
    WaitTicks(2)
    local ch1, hh1, sh1 = cargoHealth(), cont:GetHealth(), shieldHealth(cont)
    T.note(string.format('504: %d tanks aboard; 250 over the Continental, shield %s: shield %.0f -> %.0f, hull %.0f -> ' ..
        '%.0f, cargo %.0f -> %.0f', n, up and 'up' or 'DOWN', sh0, sh1, hh0, hh1, ch0, ch1))
    T.check('504: the set-up: the shield is up', up, true)
    T.check('504: shield up, the hull is untouched', hh1, hh0)
    T.check('504: shield up, the cargo is untouched', ch1, ch0)
    T.check('504: shield up, the shield takes the hit', sh1 < sh0, true)
    cont:DisableShield()
    WaitTicks(5)
    DamageArea(foe, at(cont, 0, 0), 6, 250, 'Normal', false)
    WaitTicks(2)
    local ch2, hh2 = cargoHealth(), cont:GetHealth()
    T.note(string.format('504: shield off: hull %.0f -> %.0f, cargo %.0f -> %.0f', hh1, hh2, ch1, ch2))
    T.check('504: shield off, the hull takes damage', hh2 < hh1, true)
    T.check('504: shield off, the cargo takes damage', ch2 < ch1, true)
    T.clear(tanks)
    T.clear({ cont, foe, power })
end
