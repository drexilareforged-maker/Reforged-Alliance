-- TEST ONLY (builder fix-air, 2026-12-21): sheet 108 "gunships fire at air, but only at other gunships; T2 gunships try to
-- kill T3". What the original game does, and Reforged's target priorities for the four T2 gunships and the Cybran light
-- gunship (balance table F-bal-046 gave them 'ANTIAIR ; GROUNDATTACK ; ALLUNITS', which sent a T2 gunship at a T3 gunship
-- before any nearer tank; now '(ANTIAIR - GROUNDATTACK) ; (GROUNDATTACK - TECH3) ; ALLUNITS').
--   original, both modes: a gunship's gun (Air|Land|Water|Seabed, TargetRestrictDisallow 'HIGHALTAIR, UNTARGETABLE') may
--     shoot any air unit that is not HIGHALTAIR (the gunships, the tech 1 transports) and none of the fighters, bombers,
--     scouts; only the tech 3 gunships (and the Soul Ripper) carry an anti-air gun that shoots every air unit.
--   Reforged only: with a gunship of tech 1 or 2 or a ground anti-air unit in range a gunship takes it before a tank that
--     is nearer (the priority list); a T3 gunship is taken like anything else (the nearest). Vanilla takes the nearest.
-- Run (appended after reforged_q3_kit_sim.lua): fact_tests.ps1 -Test reforged_q3.lua -SimTest reforged_q3_kit_sim.lua,reforged_q3_fixair_gunship_sim.lua
local function Alive(u) return u and not u.Dead and not u:BeenDestroyed() end

-- the unit ids every weapon of the group has aimed at over `seconds`, sampled each tick
local function Watch(group, seconds)
    local seen = {}
    local first
    for _ = 1, seconds * 10 do
        WaitTicks(1)
        for _, g in group do
            if Alive(g) then
                for w = 1, g:GetWeaponCount() do
                    local tg = g:GetWeapon(w):GetCurrentTarget()
                    if tg and tg.GetUnitId then
                        local id = tg:GetUnitId()
                        seen[id] = (seen[id] or 0) + 1
                        first = first or id
                    end
                end
            end
        end
    end
    return seen, first
end

Q3Tests['fixair a T2 gunship shoots an enemy gunship but not a scout'] = function(T)
    local mine = {}
    for i = 1, 3 do mine[i] = T.spawn('uea0203', 90, 90 + i * 2) end
    local gunship = T.spawn('xra0105', 90 + 14, 90, T.enemy)
    local scout = T.spawn('uea0101', 90 + 8, 100, T.enemy)
    local seen = Watch(mine, 6)
    T.check('the T2 gunships aimed at the enemy light gunship', (seen['xra0105'] or 0) > 0, true)
    T.check('the T2 gunships never aimed at the scout (HIGHALTAIR)', seen['uea0101'], nil)
    T.check('the scout was not hurt', Alive(scout) and scout:GetHealth() >= scout:GetMaxHealth() - 1, true)
    T.clear(mine) T.clear({ gunship, scout })
end

Q3Tests['fixair a T3 gunship shoots a scout with its anti-air gun'] = function(T)
    local mine = { T.spawn('uea0305', 150, 90) }
    local scout = T.spawn('uea0101', 150 + 15, 90, T.enemy)
    T.waitFor(function() return not Alive(scout) end, 12)
    -- (the original's AAGun does 2 per shot: the scout is hurt, not dead, in 12 s; Reforged's does 8: dead)
    T.check('the Broadsword hurt or shot down the scout (its AAGun)', (not Alive(scout)) or scout:GetHealth() < scout:GetMaxHealth() - 1, true)
    if T.reforged then T.check('Reforged: the scout is dead', Alive(scout), false) end
    T.clear(mine) T.clear({ scout })
end

-- the five gunships: blueprint, and the enemy light gunship's blueprint used as the "gunship of its own size" target
local Units = { 'uea0203', 'uaa0203', 'ura0203', 'xsa0203', 'xra0105' }

-- a scene: 4 gunships of `bp`, enemy tanks at 15, the `extra` enemy at 18; the first target and the samples
local function Scene(T, bp, extra)
    local mine = {}
    for i = 1, 4 do mine[i] = T.spawn(bp, 210, 90 + i * 2) end
    local foes = { T.spawn('ual0201', 210 + 15, 90, T.enemy), T.spawn('ual0201', 210 + 15, 93, T.enemy),
                   T.spawn('ual0201', 210 + 15, 87, T.enemy), T.spawn(extra, 210 + 18, 90, T.enemy) }
    local seen, first = Watch(mine, 3)
    T.clear(mine) T.clear(foes)
    return seen, first
end

Q3Tests['fixair T2 gunships and the light gunship leave a T3 gunship for last'] = function(T)
    for _, bp in Units do
        local seen, first = Scene(T, bp, 'uea0305')
        T.note(string.format('%s vs tanks at 15 + Broadsword at 18: first target %s; tanks %d, Broadsword %d', bp, tostring(first), seen['ual0201'] or 0, seen['uea0305'] or 0))
        T.check(bp .. ': the first target is a tank, not the T3 gunship (both modes)', first, 'ual0201')
    end
end

Q3Tests['fixair gunships still take a light gunship before a nearer tank in Reforged'] = function(T)
    for _, bp in Units do
        local seen, first = Scene(T, bp, 'xra0105')
        T.note(string.format('%s vs tanks at 15 + light gunship at 18: first target %s', bp, tostring(first)))
        if T.reforged then
            T.check(bp .. ': Reforged takes the enemy light gunship first', first, 'xra0105')
        else
            T.check(bp .. ': Vanilla takes the nearest, a tank', first, 'ual0201')
        end
    end
end

Q3Tests['fixair gunships still take ground anti-air before a nearer tank in Reforged'] = function(T)
    for _, bp in Units do
        local seen, first = Scene(T, bp, 'ual0104')
        T.note(string.format('%s vs tanks at 15 + mobile AA at 18: first target %s', bp, tostring(first)))
        if T.reforged then
            T.check(bp .. ': Reforged takes the mobile AA first', first, 'ual0104')
        else
            T.check(bp .. ': Vanilla takes the nearest, a tank', first, 'ual0201')
        end
    end
end
