-- Checks of the weapons and damage fixes (builder bugs2, 2026-12-11; clean-room sim.md group F, "Weapons, projectiles
-- and damage" and "Units and weapons"). TEST ONLY: appended after ui/tests/fixes_kit_sim.lua (run_test.ps1 -SimTest).
-- Armies as -ThreeArmies. Each check logs what the game did; the wanted answers are the fixed game's.
--   F-sim-522: a Megalith killed short of 99 % built, and a Galactic Colossus or Ythotha short of 50 %, set off no
--              death blast; built far enough, or finished, they do.
FixTests['weapons'] = function(T)
    local brain = ArmyBrains[T.army]
    local function alive(u) return u and not u.Dead and not u:BeenDestroyed() end
    local store = {}
    for i = 0, 5 do
        table.insert(store, T.spawn('ueb1106', -70, -70 + i * 4))
        table.insert(store, T.spawn('ueb1105', -64, -70 + i * 4))
    end
    WaitSeconds(1)
    local function topUp()
        brain:GiveResource('MASS', 1000000)
        brain:GiveResource('ENERGY', 10000000)
    end
    -- an experimental of `id` built by `engId` to `frac` (in about 80 beats to the whole), its builder then sent away
    local function partBuilt(engId, id, frac, dx, dz)
        local eng = T.spawn(engId, dx - 14, dz)
        WaitTicks(3)
        eng:SetBuildRate(__blueprints[id].Economy.BuildTime / 8)
        IssueBuildMobile({ eng }, { T.origin[1] + dx, 0, T.origin[3] + dz }, id, {})
        local u
        T.waitFor(function()
            topUp()
            u = eng:GetFocusUnit()
            return u and u:GetFractionComplete() >= frac
        end, 60)
        IssueClearCommands({ eng })
        eng:Destroy()
        return u
    end
    -- enemy tanks round `u` (inside the death blasts' radius, 4 for the Megalith and the Colossus, 8 for the Ythotha);
    -- then `u` killed: how many of them its death killed (a blast deals 7500 or more; a tank has 300)
    local function blast(u, label)
        local p = u:GetPosition()
        local victims = {}
        for k = 0, 3 do
            local a = k * math.pi / 2
            table.insert(victims, CreateUnitHPR('uel0201', 3, p[1] + 2.5 * math.cos(a), p[2], p[3] + 2.5 * math.sin(a), 0, 0, 0))
        end
        WaitTicks(2)
        for _, v in victims do v:SetCanTakeDamage(true) end
        local frac = u:GetFractionComplete()
        u:Kill()
        -- (measured as the dead unit goes: the Ythotha's energy being, made then, fights on its own)
        T.waitFor(function() return u:BeenDestroyed() end, 20)
        local hurt, killed = 0, 0
        for _, v in victims do
            if not alive(v) then killed = killed + 1 elseif v:GetHealth() < v:GetMaxHealth() then hurt = hurt + 1 end
        end
        T.note(string.format('522: %s killed at %.2f built: of 4 tanks 2.5 from it, %d killed, %d hurt', label, frac,
            killed, hurt))
        T.clear(victims)
        return killed
    end
    local cases = {
        { 'url0309', 'xrl0403', 0.95, 'a Megalith', false },
        { 'ual0309', 'ual0401', 0.40, 'a Galactic Colossus', false },
        { 'ual0309', 'ual0401', 0.60, 'a Galactic Colossus', true },
        { 'xsl0309', 'xsl0401', 0.40, 'an Ythotha', false },
    }
    for i, c in cases do
        local u = partBuilt(c[1], c[2], c[3], 60, -60 + i * 40)
        if u and alive(u) then
            local killed = blast(u, c[4])
            T.check(string.format('522: %s at %.0f %% built %s', c[4], c[3] * 100, c[5] and 'blasts' or 'sets off no blast'),
                killed > 0, c[5])
        else
            T.check('522: ' .. c[4] .. ' part built', false, true)
        end
    end
    -- the finished Megalith still blasts
    local whole = T.spawn('xrl0403', 60, 140)
    WaitTicks(5)
    T.check('522: a finished Megalith blasts', blast(whole, 'a finished Megalith') > 0, true)
    T.clear(store)

    -- F-sim-615: the commander reclaims a prop worth nothing, then is told to attack a tank: it fires
    local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
    local o = cdr:GetPosition()
    local prop
    for _, e in GetReclaimablesInRect(o[1] - 80, o[3] - 80, o[1] + 80, o[3] + 80) or {} do
        if IsProp(e) and not e:BeenDestroyed() then
            prop = e
            break
        end
    end
    if prop then
        local pp = prop:GetPosition()
        Warp(cdr, Vector(pp[1] + 3, GetTerrainHeight(pp[1] + 3, pp[3]), pp[3]))
        WaitTicks(2)
        prop:SetReclaimValues(1, 1, 0, 0)
        IssueClearCommands({ cdr })
        IssueReclaim({ cdr }, prop)
        local gone = T.waitFor(function() return prop:BeenDestroyed() end, 40)
        T.note('615: the worthless prop ' .. (gone and 'is reclaimed' or 'is still there after 40 s'))
        WaitSeconds(1)
        IssueClearCommands({ cdr })
        local c = cdr:GetPosition()
        local target = T.spawnAt('uel0201', c[1] + 14, c[3], 3)   -- (14 from the commander, inside its gun's range)
        local fired = { n = 0 }
        for i = 1, cdr:GetWeaponCount() do
            local w = cdr:GetWeapon(i)
            local before = w.CreateProjectileAtMuzzle
            if before then
                w.CreateProjectileAtMuzzle = function(self, muzzle)
                    fired.n = fired.n + 1
                    return before(self, muzzle)
                end
            end
        end
        WaitTicks(2)
        IssueAttack({ cdr }, target)
        T.waitFor(function() return fired.n > 0 end, 20)
        T.note('615: the commander fired ' .. fired.n .. ' shot(s) at the tank')
        T.check('615: the commander fires after reclaiming a worthless prop', fired.n > 0, true)
        IssueClearCommands({ cdr })
        T.clear({ target })
    else
        T.note('615: no prop near the commander; not run')
    end
end
