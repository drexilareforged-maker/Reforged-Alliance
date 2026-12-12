-- The sim's half of ui/tests/reforged_redirect.lua (the missile redirector: clean-room sim.md F-sim-362, F-sim-539;
-- builder bal 2026-12-11). TEST ONLY: the test's runner adds this file to the end of a scratch copy of
-- data/fixes-stock/hook/lua/SimCallbacks.lua (no build has it). The callback TestRedirect (cheats only) plays the
-- checks in the sim and LOGs "TEST ok" / "TEST FAIL" / "TEST note" lines; Sync.TestRedirect = 'done' at the end.
--   Reforged game: the Loyalist (url0303), the Cybran cruiser (urs0202) and carrier (urs0303) have the weapon
--   MissileRedirect (the blueprint's values), the ships their Zapper marked removed. An enemy mobile missile launcher
--   (uel0111) attacks each: the redirector redirects its missiles (its aim reaches them on the bones it has), the copy
--   is the redirector's army's, launched by it, marked to hit friends, aimed at the launcher, and the launcher is hurt
--   by its own missile (for the ships, a launcher beyond their reach, and one inside it where the tactical missile
--   flight (its glide back) is in; without that flight a missile redirected at the launch is too close to turn back, and
--   it is only noted); with the launcher gone the copy is destroyed in the air;
--   an enemy redirector beside the launcher never redirects a redirected missile again. Each duel notes where its first
--   copies were redirected and last seen.
--   Vanilla game: no MissileRedirect anywhere, the ships keep their Zapper, nothing is redirected by our weapon.
do
    local DoCallbackBeforeRedirect = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'TestRedirect' or not CheatsEnabled() then
            return DoCallbackBeforeRedirect(name, data, units)
        end
        ForkThread(function()
            local function check(what, got, want)
                if got == want then
                    LOG('TEST ok   ' .. what)
                else
                    LOG('TEST FAIL ' .. what .. ': got ' .. tostring(got) .. ', want ' .. tostring(want))
                end
            end
            local function note(t) LOG('TEST note ' .. t) end
            local army, enemy = 1, 3
            local reforged = rawget(_G, '__reforged_rules') ~= nil
            local cdr = ArmyBrains[army]:GetListOfUnits(categories.COMMAND, false)[1]
            local cp = cdr:GetPosition()
            local mx, mz = GetMapSize()
            local function gone(u) return not u or u.Dead or u:BeenDestroyed() end
            local function at(bp, x, z, who)
                return CreateUnitHPR(bp, who, x, GetSurfaceHeight(x, z), z, 0, 0, 0)
            end
            local function clear(list)
                for _, u in list do
                    if not gone(u) then u:Destroy() end
                end
            end
            local function land(x, z)
                return x > 20 and z > 20 and x < mx - 20 and z < mz - 20 and GetTerrainHeight(x, z) >= GetSurfaceHeight(x, z) - 0.01
            end
            local function sea(x, z)
                return x > 20 and z > 20 and x < mx - 20 and z < mz - 20 and GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) > 4
            end
            -- a spot (land or sea) and a land spot `dist` from it, near the player's commander, both clear of it
            local function FindPair(wantSea, dist)
                for r = 40, 400, 15 do
                    for k = 0, 23 do
                        local a = k * math.pi / 12
                        local x, z = cp[1] + r * math.cos(a), cp[3] + r * math.sin(a)
                        if (wantSea and sea(x, z)) or (not wantSea and land(x, z)) then
                            for j = 0, 15 do
                                local b = j * math.pi / 8
                                local lx, lz = x + dist * math.cos(b), z + dist * math.sin(b)
                                if land(lx, lz) and VDist2(lx, lz, cp[1], cp[3]) > 30 then return x, z, lx, lz end
                            end
                        end
                    end
                end
            end
            local function weaponBp(id, label)
                for _, w in (__blueprints[id] and __blueprints[id].Weapon) or {} do
                    if w.Label == label then return w end
                end
            end

            -- the blueprints
            for _, id in { 'url0303', 'urs0202', 'urs0303' } do
                local w = weaponBp(id, 'MissileRedirect')
                check((reforged and '' or 'Vanilla: ') .. id .. ' has the weapon MissileRedirect: ' .. tostring(reforged),
                    w ~= nil, reforged)
                if reforged and w then
                    check(id .. "'s redirector targets shells", w.TargetType, 'RULEWTT_Projectile')
                    check(id .. "'s redirector is a defense", w.WeaponCategory, 'Defense')
                end
            end
            local lw = weaponBp('url0303', 'MissileRedirect')
            if reforged and lw then
                check("the Loyalist's redirector range", lw.MaxRadius, 14)
                check("the Loyalist's redirector height limit", lw.MaxHeightDiff, 5)
                check("the Loyalist's redirector rate", lw.RateOfFire, 0.2)
                check("the Loyalist's redirector is off while reloading", lw.ReforgedOffWhileReloading, true)
                check("the Loyalist's redirector bone", lw.TurretBoneMuzzle, 'Turret_Muzzle')
                check("the Loyalist's redirector targets tactical missiles", lw.TargetRestrictOnlyAllow, 'TACTICAL MISSILE')
            end
            local cw = weaponBp('urs0202', 'MissileRedirect')
            if reforged and cw then
                check("the cruiser's redirector range", cw.MaxRadius, 44)
                check("the cruiser's redirector is off while reloading", cw.ReforgedOffWhileReloading, true)
                check("the cruiser's redirector skips strategic missiles", cw.TargetRestrictDisallow, 'UNTARGETABLE,STRATEGIC')
                check("the cruiser's redirector bone", cw.TurretBoneMuzzle, 'Zapper_Muzzle')
            end
            -- (a weapon the balance takes away stays in the list, marked Reforged.Removed and kept off)
            for _, id in { 'urs0202', 'urs0303' } do
                local z = weaponBp(id, 'Zapper')
                check((reforged and '' or 'Vanilla: ') .. id .. "'s Zapper is in use: " .. tostring(not reforged),
                    z ~= nil and not (z.Reforged and z.Reforged.Removed), not reforged)
            end

            -- `id` at (x, z) for the player, an enemy uel0111 at (lx, lz) told to fire where it stands; up to `seconds` s, or until
            -- the redirector has redirected a missile and the launcher is hurt. onRedirect(facts, copy) at each redirect.
            local function Duel(id, x, z, lx, lz, seconds, onRedirect, extra)
                local r = at(id, x, z, army)
                local l = at('uel0111', lx, lz, enemy)
                WaitTicks(5)
                r:SetMaxHealth(50000)
                r:SetHealth(r, 50000)
                for i = 1, r:GetWeaponCount() do
                    local w = r:GetWeapon(i)
                    if w:GetBlueprint().Label ~= 'MissileRedirect' then w:SetWeaponEnabled(false) end
                end
                l:SetMaxHealth(5000)
                l:SetHealth(l, 5000)
                local lhp = l:GetHealth()
                -- (f.trash: what the duel leaves, its missiles and copies too, cleared at its end: with the tactical missile
                --  flight in, a missile flies long enough to reach the next duel)
                local f = { r = r, l = l, redirects = 0, shots = 0, trash = { r, l } }
                local lw = l:GetWeapon(1)
                local made = lw.CreateProjectileAtMuzzle
                lw.CreateProjectileAtMuzzle = function(self, muzzle)
                    f.shots = f.shots + 1
                    local p = made(self, muzzle)
                    if p then table.insert(f.trash, p) end
                    return p
                end
                if extra then extra(f) end
                -- (on the ground where the redirector stands: the launcher's army does not see it)
                IssueClearCommands({ l })
                IssueAttack({ l }, r:GetPosition())
                local rhp = r:GetHealth()
                local lp = l:GetPosition()
                local copies = {}
                for i = 1, seconds * 10 do
                    for _, e in copies do
                        if not e.done then
                            if e.c:BeenDestroyed() then
                                e.done = true
                            else
                                local p = e.c:GetPosition()
                                e.last = { p[1], p[2], p[3] }
                            end
                        end
                    end
                    local n = r.ReforgedRedirects or 0
                    if n > f.redirects then
                        f.redirects = n
                        local c = r.ReforgedRedirected
                        if c then table.insert(f.trash, c) end
                        if c and table.getn(copies) < 3 then
                            local p = c:GetPosition()
                            table.insert(copies, { c = c, d0 = VDist2(p[1], p[3], lp[1], lp[3]), h0 = p[2] - lp[2],
                                last = { p[1], p[2], p[3] } })
                        end
                        if c and not f.copy then
                            f.copy = c
                            f.copyArmy = c:GetArmy()
                            f.copyLauncher = c:GetLauncher()
                            f.copyFriendly = c.ReforgedCollideFriendly
                            f.copyTarget = c.ReforgedTarget
                            f.at = GetGameTick()
                            f.glide = c.ReforgedGlide ~= nil
                        end
                        if onRedirect then onRedirect(f, c) end
                    end
                    if gone(l) or l:GetHealth() < lhp then f.hurt = true end
                    if f.stop or (f.hurt and f.redirects >= 1) then break end
                    WaitTicks(1)
                end
                f.redirectorHurt = r:GetHealth() < rhp
                note(string.format('%s: %d missile(s) fired, %d redirect(s), launcher hurt %s (health %s), redirector hurt %s',
                    id, f.shots, f.redirects, tostring(f.hurt == true), tostring(not gone(l) and l:GetHealth()),
                    tostring(f.redirectorHurt)))
                if f.copy then note(id .. ': the tactical missile flight is in (its glide back): ' .. tostring(f.glide)) end
                for k, e in copies do
                    local q = e.last
                    note(string.format('%s copy %d: redirected %.1f from the launcher (%.1f above it); last seen %.1f from it, %.1f above the ground, %s',
                        id, k, e.d0, e.h0, VDist2(q[1], q[3], lp[1], lp[3]), q[2] - GetSurfaceHeight(q[1], q[3]),
                        e.done and 'gone' or 'still flying'))
                end
                return f
            end

            -- the Loyalist and a launcher 40 away, on land
            local x, z, lx, lz = FindPair(false, 40)
            if not x then
                check('a land spot for the Loyalist', false, true)
            else
                local f = Duel('url0303', x, z, lx, lz, 45)
                if reforged then
                    check('the Loyalist redirects a missile of an enemy launcher', f.redirects >= 1, true)
                    check('the launcher is hurt by its own missile', f.hurt == true, true)
                    check("the copy is the Loyalist's army's", f.copyArmy, army)
                    check('the copy is launched by the Loyalist', f.copyLauncher == f.r, true)
                    check('the copy is marked to hit friends', f.copyFriendly, true)
                    check('the copy is aimed at the launcher', f.copyTarget == f.l, true)
                else
                    check('Vanilla: nothing is redirected by a MissileRedirect weapon', f.r.ReforgedRedirects, nil)
                end
                clear(f.trash)
                WaitSeconds(2)

                if reforged then
                    -- the launcher gone right after a redirect: the copy is destroyed in the air
                    local g = Duel('url0303', x, z, lx, lz, 45, function(f2, c)
                        if not gone(f2.l) then
                            f2.l:Destroy()
                            f2.stop = true
                        end
                    end)
                    local copy = g.copy
                    local destroyed = false
                    if copy then
                        for i = 1, 30 do
                            if copy:BeenDestroyed() then destroyed = true break end
                            WaitTicks(1)
                        end
                    end
                    check('with its launcher gone, a redirected missile is destroyed in the air', copy ~= nil and destroyed, true)
                    clear(g.trash)
                    WaitSeconds(2)
                end
            end

            -- the ships, at sea, and a launcher on land beyond their reach (56 away: they redirect near themselves), then
            -- one inside it (30 away: they redirect right after the launch; checked where the tactical missile flight is in, else noted); beside the launcher, an
            -- enemy Loyalist
            for _, dist in { 56, 30 } do
                local sx, sz, slx, slz = FindPair(true, dist)
                if not sx then
                    note('no sea with land ' .. dist .. ' away near the commander: the ships are not run there')
                elseif reforged then
                    for _, id in { 'urs0202', 'urs0303' } do
                        local shots = { n = 0 }
                        local f = Duel(id, sx, sz, slx, slz, 45, nil, function(f3)
                            -- an enemy Loyalist 8 from the launcher, on the side away from the ship
                            local dx, dz = slx - sx, slz - sz
                            local d = math.sqrt(dx * dx + dz * dz)
                            local ex, ez = slx + 8 * dx / d, slz + 8 * dz / d
                            if land(ex, ez) then
                                f3.e = at('url0303', ex, ez, enemy)
                                table.insert(f3.trash, f3.e)
                                WaitTicks(3)
                                f3.e:SetMaxHealth(50000)
                                f3.e:SetHealth(f3.e, 50000)
                                local w = f3.e:GetWeaponByLabel('MissileRedirect')
                                for i = 1, f3.e:GetWeaponCount() do
                                    local ww = f3.e:GetWeapon(i)
                                    if ww ~= w then ww:SetWeaponEnabled(false) end
                                end
                                if w then
                                    local before = w.CreateProjectileAtMuzzle
                                    w.CreateProjectileAtMuzzle = function(self, muzzle)
                                        shots.n = shots.n + 1
                                        return before(self, muzzle)
                                    end
                                end
                            end
                        end)
                        local where = ' (' .. id .. ', launcher ' .. dist .. ' away)'
                        check('the ship redirects a missile of an enemy launcher' .. where, f.redirects >= 1, true)
                        if dist > 44 or f.glide then
                            -- (inside the ships' 44 the copy is made at the launch: it turns back onto the launcher
                            --  only on the tactical missile flight, whose glide is the launcher's own point-blank fix)
                            check('the launcher is hurt by its own missile' .. where, f.hurt == true, true)
                        else
                            note('the launcher is hurt by its own missile' .. where .. ': ' .. tostring(f.hurt == true))
                        end
                        check('the copy is aimed at the launcher' .. where, f.copyTarget == f.l, true)
                        if f.e then
                            -- (let the copy arrive)
                            WaitSeconds(3)
                            note(string.format('the enemy Loyalist beside the launcher fired %d time(s)', shots.n))
                            check('an enemy redirector never redirects a redirected missile' .. where, f.e.ReforgedRedirects, nil)
                        end
                        clear(f.trash)
                        WaitSeconds(2)
                    end
                end
            end

            Sync.TestRedirect = 'done'
            LOG('TEST phase done')
        end)
    end
end
