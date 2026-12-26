-- (ours, 2026-12-26; TODO 129) test callback Marks129: where a shield's hit marks stand
Callbacks.Marks129 = function(data)
    ForkThread(function()
        local a, b = data.a, data.b
        local A, B = GetArmyBrain(a), GetArmyBrain(b)
        SetAlliance(a, b, 'Enemy')
        ForkThread(function() while true do B:GiveResource('ENERGY', 1000000) WaitTicks(5) end end)
        local home = A:GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local failed = 0
        local function check(what, ok) if not ok then failed = failed + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what) end
        local function flat(x, z) return GetTerrainHeight(x, z) end
        local cx, cz = home[1] + 40, home[3]
        local shooter = CreateUnitHPR('uel0201', a, home[1], flat(home[1], home[3] + 10), home[3] + 10, 0, 0, 0)
        shooter:SetFireState(1)
        -- two shields that overlap: x apart by 1.4 radii
        local one = CreateUnitHPR('ueb4202', b, cx, flat(cx, cz), cz, 0, 0, 0)
        WaitTicks(2)
        local two = CreateUnitHPR('ueb4202', b, cx + 18, flat(cx + 18, cz), cz, 0, 0, 0)
        WaitSeconds(12)
        local s1, s2 = one.MyShield, two.MyShield
        check('both shields are up', s1 and s2 and s1:IsOn() and s2:IsOn())
        local r = s1.Size / 2
        -- every emitter set on a shield's mark: whose, and how far out
        local marks, make = {}, CreateEmitterAtBone
        rawset(_G, 'CreateEmitterAtBone', function(e, bone, army, fx)
            local em = make(e, bone, army, fx)
            local p, who = e:GetPosition(), nil
            for name, s in { one = s1, two = s2 } do
                if not IsDestroyed(s) and VDist3(p, s:GetPosition()) < 0.5 and not IsUnit(e) then who = name end
            end
            if who then
                local set = em.OffsetEmitter
                em.OffsetEmitter = function(self, x, y, z) table.insert(marks, { who = who, out = z, e = e }) return set(self, x, y, z) end
            end
            return em
        end)
        local function count(who) local n, most = 0, 0 for _, m in marks do if m.who == who then n = n + 1 most = math.max(most, m.out) end end return n, most end
        -- a hit on the first shield's far side, as the engine hands it over: vector = the shield's middle less the place struck
        local h1, h2 = s1:GetHealth(), s2:GetHealth()
        s1:OnDamage(shooter, 200, Vector(r, 0, 0), 'Normal')
        WaitSeconds(0.5)
        local n1, out1 = count('one')
        local n2, out2 = count('two')
        check(string.format('a hit on one: %d emitters there, %.1f out (shell at %.1f)', n1, out1, r), n1 > 0 and math.abs(out1 - r) < 0.1)
        check(string.format('spill on the other: %.0f of its health gone', h2 - s2:GetHealth()), h2 - s2:GetHealth() > 1)
        check(string.format('and %d emitters there', n2), n2 == 0)
        -- a blast with its middle well outside the bubble
        marks = {}
        s1:OnDamage(shooter, 200, Vector(-(r + 9), 0, 0), 'Normal')
        WaitSeconds(0.5)
        n1, out1 = count('one')
        check(string.format('a blast %.1f from the middle: mark at %.1f (shell at %.1f)', r + 9, out1, r), n1 > 0 and out1 <= r + 0.01)
        -- an own hit on the second after a spill still marks it
        marks = {}
        s2:OnDamage(shooter, 0.9, Vector(r, 0, 0), 'Normal')
        WaitSeconds(0.5)
        check('the other still shows its own hits', (count('two')) > 0)
        -- the shield falls
        s1:OnDamage(shooter, 50, Vector(r, 0, 0), 'Normal')
        WaitSeconds(0.3)
        local e = nil
        for _, m in marks do if m.who == 'one' then e = m.e end end
        s1:OnDamage(shooter, s1:GetHealth() + 1, Vector(r, 0, 0), 'Normal')
        WaitSeconds(0.4)
        check('the first is down', not s1:IsOn())
        check('its marks are gone with it', e and e:BeenDestroyed())
        -- and a mark is gone after its five seconds
        marks = {}
        s2:OnDamage(shooter, 0.9, Vector(r, 0, 0), 'Normal')
        WaitSeconds(6)
        local all = table.getn(marks) > 0
        for _, m in marks do if not m.e:BeenDestroyed() then all = false end end
        check('a mark ends after five seconds', all and table.getn(s2.ReforgedMarks or {}) == 0)
        two:Destroy()
        rawset(_G, 'CreateEmitterAtBone', make)
        WaitSeconds(1)
        LOG('TEST done, ' .. failed .. ' failed')
        Sync.Marks129 = true
    end)
end
