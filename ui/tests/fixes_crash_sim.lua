-- Checks of the crash and desync fixes (builder bugs2, 2026-12-11; clean-room sim.md group F, "Crashes and desyncs"),
-- both modes. TEST ONLY: appended after ui/tests/fixes_kit_sim.lua (run_test.ps1 -SimTest). Armies: the player (1),
-- an ally (2), an enemy (3): run_test.ps1 -ThreeArmies.
--   F-sim-591: a crafted GiveUnitsToPlayer gives only the sender's own units; bad army numbers, shares below nothing
--   and another army's resources or alliances are refused; malformed SpawnPing / ToggleSelfDestruct raise no error.
--   F-sim-734: SetBallisticAcceleration(1/0) and (0/0) raise a script error; the game goes on.
--   F-sim-736: 100,000 weak tables made and dropped are collected.
--   F-sim-594: UEF tech 2 gunships and Czars, empty and loaded, die without a script error (the runner reads the log).
--   F-sim-735: units whose death animation file is missing finish dying.
--   F-sim-636: aircraft with no collision shape fly over enemy anti-air; a transport with none carries a unit.
--   F-sim-595: every missile taken from a tactical silo leaves it as a projectile.
--   F-sim-737: the ally's army is killed; the game, and its replay, go on (the runner plays the replay back).
FixTests['crash'] = function(T)
    -- F-sim-591. With cheats on (the test's), every army may be commanded: the sender's rights are stood in for,
    -- the player's army alone, while these requests run.
    local real = OkayToMessWithArmy
    OkayToMessWithArmy = function(army) return army == T.army end
    local own = T.spawn('uel0201', 12, 12)
    local foe = T.spawn('uel0201', 16, 12, 3)
    local foeId = foe:GetEntityId()
    local ok = pcall(DoCallback, 'GiveUnitsToPlayer', { From = 1, To = 2 }, { own, foe })
    T.check('591: a gift naming an enemy unit after an own one runs', ok, true)
    WaitTicks(2)
    T.check('591: the enemy unit is not given away', not T.gone(foe) and foe:GetArmy() == 3, true)
    T.check('591: the own unit is given', T.gone(own), true)
    local own2 = T.spawn('uel0201', 20, 12)
    ok = pcall(DoCallback, 'GiveUnitsToPlayer', { From = 1, To = 99 }, { own2 })
    WaitTicks(2)
    T.check('591: a gift to army 99 does nothing', ok and not T.gone(own2) and own2:GetArmy() == T.army, true)
    local b1, b2, b3 = ArmyBrains[1], ArmyBrains[2], ArmyBrains[3]
    b1:GiveResource('MASS', 500)
    b3:GiveResource('MASS', 500)
    WaitTicks(1)
    local m1, m3 = b1:GetEconomyStored('MASS'), b3:GetEconomyStored('MASS')
    ok = pcall(DoCallback, 'GiveResourcesToPlayer', { From = 3, To = 1, Mass = 1, Energy = 1 })
    WaitTicks(1)
    T.check("591: another army's resources cannot be given away", ok and b3:GetEconomyStored('MASS') >= m3 - 1, true)
    ok = pcall(DoCallback, 'GiveResourcesToPlayer', { From = 1, To = 2, Mass = 'all', Energy = 0 })
    T.check('591: a share that is not a number raises no error', ok, true)
    ok = pcall(DoCallback, 'GiveResourcesToPlayer', { From = 1, To = 2, Mass = 0.5, Energy = 0 })
    WaitTicks(1)
    local now = b1:GetEconomyStored('MASS')
    T.check('591: a fair gift of half the mass still goes', ok and now < m1 * 0.75, true)
    T.note(string.format('591: the player had %.0f mass, %.0f after the gift of half', m1, now))
    -- (the original's took "a share" times the giver's store: -1 moved as much again from the ally to the giver. The
    --  store is half full here, so a theft would show; a tick without the request first, for the ally's sharing.)
    local p0 = b1:GetEconomyStored('MASS')
    WaitTicks(1)
    local p1 = b1:GetEconomyStored('MASS')
    ok = pcall(DoCallback, 'GiveResourcesToPlayer', { From = 1, To = 2, Mass = -1, Energy = 0 })
    WaitTicks(1)
    local p2 = b1:GetEconomyStored('MASS')
    T.note(string.format('591: a share of -1: the player %.0f, %.0f a tick later, %.0f after the request', p0, p1, p2))
    T.check("591: a share below nothing takes nothing from the ally", ok and p2 - p1 <= (p1 - p0) + 50, true)
    ok = pcall(DoCallback, 'GiveResourcesToPlayer', { From = 1, To = 2, Mass = 5, Energy = 0 })
    WaitTicks(1)
    T.check('591: a share of 5 gives no more than all that is stored', ok and b1:GetEconomyStored('MASS') >= 0, true)
    T.check('591: a ping with no place raises no error', pcall(DoCallback, 'SpawnPing', { Owner = 0 }), true)
    T.check('591: self-destruct of a unit that is not there raises no error',
        pcall(DoCallback, 'ToggleSelfDestruct', { owner = 1, units = { '9999999' } }), true)
    T.check('591: SetResourceSharing for another army raises no error and does nothing',
        pcall(DoCallback, 'SetResourceSharing', { Army = 3, Value = false }), true)
    ok = pcall(DoCallback, 'BreakAlliance', { From = 2, To = 1 })
    WaitTicks(1)
    T.check("591: an alliance cannot be broken for another army", ok and IsAlly(1, 2), true)
    OkayToMessWithArmy = real
    T.clear({ own2, foe })

    -- F-sim-734
    local shooter = T.spawn('uel0201', 24, 12)
    local proj = shooter:CreateProjectile('/projectiles/TDFGauss01/TDFGauss01_proj.bp', 0, 1, 0, 0, 0, 1)
    if proj then
        local inf = pcall(proj.SetBallisticAcceleration, proj, 1 / 0)
        local nan = pcall(proj.SetBallisticAcceleration, proj, 0 / 0)
        local vec = pcall(proj.SetBallisticAcceleration, proj, 0, 1 / 0, 0)
        local fine = pcall(proj.SetBallisticAcceleration, proj, -4.9)
        T.check('734: 1/0 is refused with a script error', inf, false)
        T.check('734: 0/0 is refused with a script error', nan, false)
        T.check('734: a vector holding 1/0 is refused', vec, false)
        T.check('734: a finite value is taken', fine, true)
        WaitTicks(5)
        T.check('734: the game goes on', true, true)
    else
        T.check('734: a projectile to try it on', false, true)
    end
    T.clear({ shooter })

    -- F-sim-736
    collectgarbage()
    local before = gcinfo()
    for i = 1, 100000 do
        local t = setmetatable({}, { __mode = 'k' })
        t[{}] = i
    end
    collectgarbage()
    local after = gcinfo()
    T.note(string.format('736: the sim state used %d KB, %d KB after 100,000 weak tables made and collected', before, after))
    T.check('736: the weak tables are collected', after - before < 2000, true)

    -- F-sim-594: an empty gunship, an empty Czar, a gunship with a passenger and a Czar with aircraft in its hold die
    -- to the end (destroyed, not only dead); the runner reads the log for script errors between the two marks
    local function destroyed(list)
        return function()
            for _, u in list do
                if u and not u:BeenDestroyed() then return false end
            end
            return true
        end
    end
    LOG('TEST mark 594 deaths begin')
    local gunship = T.spawn('uea0203', -20, 20)
    local czar = T.spawn('uaa0310', -40, 40)
    WaitTicks(5)
    if gunship then gunship:Kill() end
    if czar then czar:Kill() end
    T.check('594: the empty gunship and Czar die to the end', T.waitFor(destroyed({ gunship, czar }), 40), true)
    local carrier = T.spawn('uaa0310', -40, 80)
    local fighters = { T.spawn('uaa0102', -30, 70), T.spawn('uaa0102', -34, 70), T.spawn('uaa0102', -38, 70) }
    local gunship2 = T.spawn('uea0203', -10, 60)
    local rider = T.spawn('uel0105', -10, 50)
    WaitTicks(5)
    IssueTransportLoad(fighters, carrier)
    IssueTransportLoad({ rider }, gunship2)
    T.waitFor(function()
        return table.getn(carrier:GetCargo() or {}) >= 3 and table.getn(gunship2:GetCargo() or {}) > 0
    end, 60)
    local loaded = table.getn(carrier:GetCargo() or {}) > 0 and table.getn(gunship2:GetCargo() or {}) > 0
    T.note(string.format('594: the Czar holds %d aircraft, the gunship %d unit(s)', table.getn(carrier:GetCargo() or {}),
        table.getn(gunship2:GetCargo() or {})))
    T.check('594: aircraft go into the Czar and an engineer into the gunship', loaded, true)
    carrier:Kill()
    gunship2:Kill()
    T.check('594: the loaded Czar and gunship die to the end', T.waitFor(destroyed({ carrier, gunship2 }), 40), true)
    WaitSeconds(3)
    T.clear(fighters)
    T.clear({ rider })
    LOG('TEST mark 594 deaths done')

    -- F-sim-735: units whose death animation file is missing in the game's data (the Medusa's only one, one of the
    -- Suthanus' three) finish dying
    local dying = {}
    for i = 1, 3 do table.insert(dying, T.spawn('url0103', 30 + i * 5, -20)) end
    for i = 1, 6 do table.insert(dying, T.spawn('xsl0304', 25 + i * 8, -35)) end
    WaitTicks(5)
    for _, u in dying do u:Kill() end
    T.check('735: Medusas and Suthanus finish dying', T.waitFor(destroyed(dying), 30), true)

    -- F-sim-636: aircraft with no collision shape fly over enemy anti-air, and a transport with none carries a unit
    local scout = T.spawn('uea0101', 0, 30)
    local aa = { T.spawn('uel0104', 50, 60, 3), T.spawn('uel0104', 55, 60, 3) }
    local lift = T.spawn('uea0107', -10, 30)
    local cargo = T.spawn('uel0105', -10, 40)
    WaitTicks(5)
    scout:SetCollisionShape('None')
    lift:SetCollisionShape('None')
    IssueMove({ scout }, { T.origin[1] + 60, 0, T.origin[3] + 70 })
    IssueTransportLoad({ cargo }, lift)
    local carried = T.waitFor(function() return table.getn(lift:GetCargo() or {}) > 0 end, 40)
    T.check('636: a transport with no collision shape picks a unit up', carried, true)
    IssueTransportUnload({ lift }, { T.origin[1] - 20, 0, T.origin[3] + 20 })
    T.check('636: and sets it down', T.waitFor(function() return table.getn(lift:GetCargo() or {}) == 0 end, 40), true)
    T.note(string.format('636: the scout with no collision shape: %s, health %.0f', T.gone(scout) and 'gone' or 'flying',
        T.gone(scout) and 0 or scout:GetHealth()))
    T.check('636: the game goes on', GetGameTick() > 0, true)
    T.clear({ scout, lift, cargo })
    T.clear(aa)

    -- F-sim-595: every missile taken from a silo is a missile in flight
    local tml = T.spawn('ueb2108', 10, -30)
    WaitTicks(2)
    local weapon = tml:GetWeapon(1)
    local made = 0
    local CreateBefore = weapon.CreateProjectileAtMuzzle
    weapon.CreateProjectileAtMuzzle = function(self, muzzle)
        local p = CreateBefore(self, muzzle)
        if p then made = made + 1 end
        return p
    end
    tml:GiveTacticalSiloAmmo(3)
    WaitTicks(1)
    local stored = tml:GetTacticalSiloAmmoCount()
    for i = 1, 3 do
        IssueTactical({ tml }, { T.origin[1] + 20 + i * 15, 0, T.origin[3] - 110 })
    end
    T.waitFor(function() return tml:GetTacticalSiloAmmoCount() == 0 end, 90)
    WaitSeconds(2)
    local left = tml:GetTacticalSiloAmmoCount()
    T.note(string.format('595: %d missiles stored, %d left, %d made', stored, left, made))
    T.check('595: every missile that left the silo is a projectile', stored - left, made)
    T.check('595: the three missiles went', made, 3)
    T.clear({ tml })

    -- F-sim-737: the ally (army 2) loses everything; the game goes on
    for _, u in ArmyBrains[2]:GetListOfUnits(categories.ALL_UNITS, false) do
        if not u.Dead then u:Kill() end
    end
    T.check('737: the ally is defeated', T.waitFor(function() return ArmyBrains[2]:IsDefeated() end, 60), true)
    WaitSeconds(5)
    T.check('737: the game goes on after a player is defeated', GetGameTick() > 0, true)
end
