-- TEST ONLY (builder units2, 2026-12-19): PR-135, the Scathis (url0401) fires from one barrel and its barrel cylinder does
-- not turn. Appended after reforged_q3_kit_sim.lua by the test runner (-SimTest). A Scathis with plenty of energy attacks a
-- sturdy building 250 away; after every shell the place of a fake barrel's muzzle bone (Turret_Barrel_A_B03) round the
-- cylinder's centre (Turret_Fake) is sampled 0.4 s later. Reforged: the salvo's 20 shells turn the cylinder (at least 5
-- different places, 60 degrees apart); Vanilla (the game's own): one shell a shot, each shot turns it 60 degrees.
local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end

Q3Tests['units2 scathis 1 barrel turns'] = function(T)
    local brain = ArmyBrains[T.army]
    brain:GiveStorage('ENERGY', 1000000)
    brain:GiveStorage('MASS', 100000)
    local feed = true
    ForkThread(function()
        while feed do brain:GiveResource('ENERGY', 5000) brain:GiveResource('MASS', 500) WaitTicks(1) end
    end)
    ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]:SetCanTakeDamage(false)
    local sc = T.spawn('url0401', 0, 60)
    local tgt = T.spawn('ueb2101', 0, 310, T.enemy)
    tgt:SetMaxHealth(10000000) tgt:SetHealth(tgt, 10000000)
    for i = 1, tgt:GetWeaponCount() do tgt:GetWeapon(i):SetWeaponEnabled(false) end
    -- an omni sensor so that it sees the target
    local eye = T.spawn('urb3104', 0, 250)
    WaitSeconds(3)
    local w = sc:GetWeaponByLabel('Gun01') or sc:GetWeapon(1)
    local shells, angles, order = 0, {}, {}
    local Make = w.CreateProjectileAtMuzzle
    w.CreateProjectileAtMuzzle = function(self, muzzle)
        shells = shells + 1
        local n = shells
        ForkThread(function()
            WaitTicks(4)
            if not Alive(sc) then return end
            local a = sc:GetPosition('Turret_Barrel_A_B03')
            local c = sc:GetPosition('Turret_Fake')
            local deg = math.deg(math.atan2(a[1] - c[1], a[3] - c[3]))
            local r = math.floor((deg + 360 + 5) / 10) * 10
            if r >= 360 then r = r - 360 end
            angles[r] = true
            table.insert(order, string.format('%d:%d', n, r))
        end)
        return Make(self, muzzle)
    end
    IssueAttack({ sc }, tgt)
    T.waitFor(function() return shells >= (T.reforged and 24 or 5) end, T.reforged and 80 or 120)
    WaitSeconds(2)
    local n = 0
    for _ in angles do n = n + 1 end
    T.note(string.format('%s Scathis: %d shells, cylinder places (muzzle bone A of the fake barrel, degrees) after each shell: %s', T.reforged and 'Reforged' or 'Vanilla', shells, table.concat(order, ' ')))
    local rot = w.Rotator
    local ang = rot and rot.GetCurrentAngle and rot:GetCurrentAngle()
    T.note(string.format('cylinder rotator at %s degrees after %d shells (goal %s)', ang and string.format('%.0f', ang) or '?', shells, tostring(w.Goal)))
    T.check('the Scathis fired', shells >= 2, true)
    if T.reforged then
        T.check('the salvo turns the cylinder through at least 5 places', n >= 5, true)
        T.check('the cylinder turned 60 degrees for every shell', ang and math.abs(ang - 60 * shells) < 2 or false, true)
    else
        T.check('(Vanilla, the game\'s own) the shots turn the cylinder: at least 2 places in 5 shots', n >= 2, true)
    end
    feed = false
    T.clear({ sc, tgt, eye })
end
