-- Checks of group F's P3 entries, part a: shields and building (builder bugs2, fourth shift, 2026-12-11; clean-room
-- sim.md group F). TEST ONLY: appended after ui/tests/fixes_kit_sim.lua (run_test.ps1 -SimTest). Armies as
-- -ThreeArmies (army 3 is the enemy). The wanted answers are the fixed game's; a Vanilla run shows the original's.
--   F-sim-503: a tech 2 shield whose army runs out of energy drops within a few beats, and comes back once energy
--              returns, after its energy recharge time.
--   F-sim-505: a mobile shield generator loaded while its bubble recharges after damage does not raise the bubble on
--              the transport; it is up again after the drop.
--   F-sim-506: an Absolver's shot at a unit with a personal shield takes its shield damage off the personal shield.
--   F-sim-507: an Aeon tech 2 shield killed at 95 % built never raises a bubble.
--   F-sim-514: area damage on an extractor's upgrade under way hurts the extractor, not the upgrade.
--   F-sim-540: a weapon that needs energy starts no drain while its unit is being built.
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
    -- a dry square of half-size `r` near (cx, cz) from the commander (offsets returned), or the first one tried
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

    FixTests['p3a1_energy'] = function(T)
        local brain = ArmyBrains[T.army]
        local cx, cz = dry(T, spots, 8)
        local gen = at(T, 'uab4202', cx, cz)
        topUp(T)
        T.waitFor(function() topUp(T) return gen.MyShield and gen.MyShield:IsOn() end, 10)
        WaitSeconds(2)
        T.check('503: the set-up: the shield is up', gen.MyShield and gen.MyShield:IsOn() or false, true)
        local down = nil
        for i = 1, 60 do
            brain:TakeResource('ENERGY', brain:GetEconomyStored('ENERGY'))
            WaitTicks(1)
            if not gen.MyShield:IsOn() then down = i break end
        end
        T.note('503: the shield dropped ' .. tostring(down) .. ' beats after the energy ran out')
        T.check('503: out of energy, the shield drops within 5 beats', down ~= nil and down <= 5, true)
        -- energy back: up again after its energy recharge time
        local bp = __blueprints['uab4202'].Defense.Shield
        local wait = (bp.ShieldEnergyDrainRechargeTime or 10)
        local back = nil
        for i = 1, (wait + 10) * 10 do
            topUp(T)
            WaitTicks(1)
            if gen.MyShield:IsOn() and gen.MyShield:GetHealth() > 0 then back = i break end
        end
        T.note(string.format('503: energy back, the shield up after %s beats (energy recharge time %s s)', tostring(back),
            tostring(wait)))
        T.check('503: energy back, the shield comes up again', back ~= nil, true)
        T.clear({ gen })
    end

    FixTests['p3a2_transport'] = function(T)
        local cx, cz = dry(T, { { -40, 40 }, { 40, -40 }, { -40, -40 }, { 40, 40 }, { 0, 60 }, { 60, 0 } }, 6)
        local foe = at(T, 'uel0201', cx + 100, cz + 100, 3)
        foe:SetCanTakeDamage(false)
        local pw = at(T, 'ueb1301', cx - 30, cz - 30)
        local gen = at(T, 'uel0307', cx, cz)
        local tr = at(T, 'uea0104', cx + 10, cz)
        topUp(T)
        T.waitFor(function() topUp(T) return gen.MyShield and gen.MyShield:IsOn() end, 10)
        WaitSeconds(2)
        T.check('505: the set-up: the mobile shield is up', gen:ShieldIsOn(), true)
        -- knocked down by damage: it recharges, and is loaded meanwhile
        local s = gen.MyShield
        Damage(foe, gen:GetPosition(), s, s:GetHealth() + 10, 'Normal')
        WaitTicks(2)
        T.note('505: after the hit the bubble is ' .. (gen:ShieldIsOn() and 'up' or 'down'))
        IssueTransportLoad({ gen }, tr)
        T.waitFor(function() topUp(T) return gen:IsUnitState('Attached') end, 40)
        T.check('505: the set-up: the generator is aboard', gen:IsUnitState('Attached'), true)
        local rt = (__blueprints['uel0307'].Defense.Shield.ShieldRechargeTime or 10)
        local upAboard = false
        for i = 1, (rt + 6) * 10 do
            topUp(T)
            WaitTicks(1)
            if gen:ShieldIsOn() then upAboard = true end
        end
        T.check('505: aboard a transport, a recharging bubble stays down', upAboard, false)
        local p = tr:GetPosition()
        IssueTransportUnload({ tr }, { p[1] + 15, p[2], p[3] })
        T.waitFor(function() topUp(T) return not gen:IsUnitState('Attached') end, 40)
        local upAfter = T.waitFor(function() topUp(T) return gen:ShieldIsOn() end, rt + 15)
        T.check('505: dropped, the bubble is up again', upAfter, true)
        T.clear({ gen, tr, foe, pw })
    end

    FixTests['p3a3_disruptor'] = function(T)
        local cx, cz = dry(T, { { 0, -60 }, { 0, 60 }, { 60, 0 }, { -60, 0 } }, 10)
        local titan = at(T, 'uel0303', cx, cz)
        local pw = at(T, 'ueb1301', cx - 30, cz)
        topUp(T)
        titan:SetMaxHealth(100000)
        titan:SetHealth(titan, 100000)
        T.waitFor(function() topUp(T) return titan.MyShield and titan.MyShield:IsOn() end, 10)
        WaitSeconds(1)
        local s = titan.MyShield
        T.check('506: the set-up: the Titan has a personal shield up', s and s:IsOn() or false, true)
        if not s then return end
        IssueStop({ titan })
        titan:SetFireState(1)
        local abs = at(T, 'dal0310', cx + 18, cz, 3)
        local proj = import('/projectiles/ADFShieldDisruptor01/ADFShieldDisruptor01_script.lua').TypeClass
        local before = proj.OnImpact
        local hits = {}
        proj.OnImpact = function(self, targetType, targetEntity)
            local sh0 = s:GetHealth()
            local h0 = alive(titan) and titan:GetHealth() or 0
            before(self, targetType, targetEntity)
            if targetEntity == titan or targetEntity == s then
                table.insert(hits, { kind = targetType, shield = sh0 - s:GetHealth(), health = h0 - (alive(titan) and titan:GetHealth() or 0), had = sh0 })
            end
        end
        IssueAttack({ abs }, titan)
        T.waitFor(function() topUp(T) return table.getn(hits) >= 1 end, 30)
        proj.OnImpact = before
        local h = hits[1]
        if h then
            T.note(string.format('506: first hit (%s): shield %.0f -> lost %.0f, health lost %.0f', h.kind, h.had, h.shield, h.health))
        end
        T.check('506: an Absolver shot takes its shield damage off the personal shield (>= 1000, or all it had)',
            h ~= nil and (h.shield >= 1000 or h.shield >= h.had - 1), true)
        T.clear({ abs, titan, pw })
    end

    FixTests['p3a4_built'] = function(T)
        local cx, cz = dry(T, { { 40, -40 }, { -40, 40 }, { 40, 40 }, { -40, -40 } }, 8)
        local pw = at(T, 'uab1301', cx - 30, cz - 30)
        local eng = at(T, 'ual0208', cx - 12, cz)
        WaitTicks(3)
        eng:SetBuildRate(__blueprints['uab4202'].Economy.BuildTime / 8)
        IssueBuildMobile({ eng }, { T.origin[1] + cx, 0, T.origin[3] + cz }, 'uab4202', {})
        local u
        T.waitFor(function()
            topUp(T)
            u = eng:GetFocusUnit()
            return u and u:GetFractionComplete() >= 0.95
        end, 60)
        IssueClearCommands({ eng })
        eng:Destroy()
        T.check('507: the set-up: an Aeon tech 2 shield at 95 % or more built', u ~= nil and u:GetFractionComplete() < 1, true)
        if not u then return end
        T.note(string.format('507: killed at %.2f built', u:GetFractionComplete()))
        u:Kill()
        local bubble = false
        for i = 1, 60 do
            if u.MyShield and u.MyShield.IsOn and u.MyShield:IsOn() then bubble = true end
            if u:BeenDestroyed() then break end
            WaitTicks(1)
        end
        T.check('507: no bubble from a shield generator killed while being built', bubble, false)
        T.clear({ pw })
    end

    FixTests['p3a5_upgrade'] = function(T)
        local cx, cz = dry(T, { { 40, 40 }, { -40, -40 }, { 40, -40 }, { -40, 40 } }, 4)
        local foe = at(T, 'uel0201', cx + 100, cz - 100, 3)
        foe:SetCanTakeDamage(false)
        local pw = at(T, 'ueb1301', cx - 30, cz - 30)
        local mex = at(T, 'ueb1103', cx, cz)
        WaitTicks(5)
        topUp(T)
        mex:SetMaxHealth(5000)
        mex:SetHealth(mex, 5000)
        IssueUpgrade({ mex }, 'ueb1202')
        local up
        T.waitFor(function()
            topUp(T)
            up = mex.UnitBeingBuilt or mex:GetFocusUnit()
            return up and up ~= mex and up:GetFractionComplete() > 0.1
        end, 30)
        T.check('514: the set-up: an extractor upgrade under way', up ~= nil and up ~= mex, true)
        if not up or up == mex then return end
        mex:SetBuildRate(0.01)
        WaitTicks(2)
        local uh0, mh0 = up:GetHealth(), mex:GetHealth()
        DamageArea(foe, mex:GetPosition(), 2, 200, 'Normal', false)
        WaitTicks(2)
        local uh1, mh1 = up:GetHealth(), mex:GetHealth()
        T.note(string.format('514: 200 splash: the upgrade %.0f -> %.0f, the extractor %.0f -> %.0f', uh0, uh1, mh0, mh1))
        T.check('514: the upgrade under way takes no area damage', uh1 >= uh0, true)
        T.check('514: the extractor itself takes it', mh1 < mh0, true)
        mex:SetBuildRate(__blueprints['ueb1202'].Economy.BuildTime / 2)
        T.waitFor(function() topUp(T) return up:GetFractionComplete() >= 1 or not alive(up) end, 30)
        WaitTicks(5)
        if alive(up) then
            local h0 = up:GetHealth()
            Damage(foe, up:GetPosition(), up, 50, 'Normal')
            WaitTicks(1)
            T.check('514: the finished upgrade can be damaged', up:GetHealth() < h0, true)
        else
            T.check('514: the finished upgrade can be damaged', 'upgrade gone', true)
        end
        T.clear({ up, mex, foe, pw })
    end

    FixTests['p3a6_drain'] = function(T)
        local cx, cz = dry(T, { { -40, -40 }, { 40, 40 }, { -40, 40 }, { 40, -40 } }, 6)
        local eng = at(T, 'uel0208', cx - 12, cz)
        WaitTicks(3)
        eng:SetBuildRate(__blueprints['ueb2303'].Economy.BuildTime / 20)
        IssueBuildMobile({ eng }, { T.origin[1] + cx, 0, T.origin[3] + cz }, 'ueb2303', {})
        local u
        T.waitFor(function()
            topUp(T)
            u = eng:GetFocusUnit()
            return u and u:GetFractionComplete() >= 0.3
        end, 60)
        IssueClearCommands({ eng })
        WaitSeconds(2)
        local drains = 0
        if u then
            for i = 1, u:GetWeaponCount() do
                local w = u:GetWeapon(i)
                if w.EconDrain then drains = drains + 1 end
            end
        end
        T.note(string.format('540: an artillery at %.2f built: %d weapon drain(s) under way',
            u and u:GetFractionComplete() or -1, drains))
        T.check('540: the set-up: an artillery being built', u ~= nil and u:GetFractionComplete() < 1, true)
        T.check('540: no weapon drain before it is finished', drains, 0)
        if u then
            eng:SetBuildRate(__blueprints['ueb2303'].Economy.BuildTime)
            IssueRepair({ eng }, u)
            T.waitFor(function() topUp(T) return u:GetFractionComplete() >= 1 end, 30)
            WaitSeconds(2)
            local after = 0
            for i = 1, u:GetWeaponCount() do
                local w = u:GetWeapon(i)
                local bp = w:GetBlueprint()
                if w.EconDrain or w.FirstShot or not (bp.EnergyRequired and bp.EnergyDrainPerSecond) then after = after + 1 end
            end
            T.check('540: finished, its weapon charges (drain begun or done)', after, u:GetWeaponCount())
        end
        T.clear({ u, eng })
    end
end
