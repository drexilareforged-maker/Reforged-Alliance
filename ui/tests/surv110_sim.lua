-- (for surv110.lua, ours, 2026-12-30) an immortal commander and what wave table 2 promises: the clock does not wait, buildings outside the edge fall and
-- units do not, a destroyed wave brings the dome, a site keeps it away, warns, keeps off the commander, can be destroyed and be shot down. TEST ONLY.
Callbacks.TestSurv110 = function()
    local M, W, Rs = import('/moho64ui/reforged/rsurv_mode.lua'), import('/moho64ui/reforged/rsurv_waves.lua'), import('/moho64ui/reforged/rsurv_sim.lua')
    local o, brain = ScenarioInfo.Options, ArmyBrains[1]
    local fails = 0
    local function Check(what, ok) if not ok then fails = fails + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what) end
    local function Ok(u) return u and not u.Dead and not u:BeenDestroyed() end
    local function Make(id, a, r) local x, z = Rs.Dome.x + math.cos(a) * r, Rs.Dome.z + math.sin(a) * r; return CreateUnitHPR(id, brain.Name, x, GetTerrainHeight(x, z), z, 0, 0, 0) end
    local function Till(f, most) local t = GetGameTick(); while not f() and GetGameTick() - t < most do WaitTicks(1) end return f() end
    ForkThread(function()
        while not (M.State and M.State.rsRound and M.State.phase == 'build') do WaitTicks(1) end
        local S = M.State
        local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
        cdr:SetCanTakeDamage(false)
        local function KillWave() for _, u in S.units do if Ok(u) and u.ReforgedWave then u:Kill() end end end
        -- 1. nobody kills anything: the next wave comes to the second
        local w = S.rsRound
        Till(function() return S.phase == 'wave' end, 6000)
        local came = GetGameTick()
        WaitTicks(20)
        local out, unit = Make('ueb1101', 1, Rs.Dome.radius + 60), Make('uel0101', 2, Rs.Dome.radius + 60)
        unit:SetCanTakeDamage(false)
        Till(function() return S.rsRound > w end, 6000)
        Check(string.format('round %d not cleared: wave %d comes after %.1f s, asked %d', w, w + 1, (GetGameTick() - came) / 10, W.IntervalOf(S, w)), math.abs((GetGameTick() - came) / 10 - W.IntervalOf(S, w)) <= 1.5)
        Check('it counts as survived', S.rsCleared == w)
        WaitTicks(12)
        Check('the building outside the new edge fell', not Ok(out))
        Check('the unit outside did not', Ok(unit))
        Check('the old enemies live on: ' .. (S.waveCount[w] or 0), (S.waveCount[w] or 0) > 0)
        Check('no dome', not Rs.Dome.up)
        -- 2. everything dead at once: the dome, until the next wave's time
        came = S.waveTick
        w = S.rsRound
        local standing = table.getn(S.pockets) > 0
        KillWave()
        if not standing then
            Check('the wave destroyed: the dome is back', Till(function() return Rs.Dome.up end, 400))
            Check('the unit left outside is destroyed', not Ok(unit))
            Till(function() return S.phase == 'wave' end, 6000)
            Check(string.format('the next wave at its own second all the same: %.1f of %d', (GetGameTick() - came) / 10, W.IntervalOf(S, w)), math.abs((GetGameTick() - came) / 10 - W.IntervalOf(S, w)) <= 1.5)
        end
        -- 3. the sites
        local seen, launches = {}, 0
        for i = 1, 12 do Make('ueb4202', i * 0.52, 14); Make('ueb1101', i * 0.52 + 0.2, 24); Make('ueb1101', i * 0.52, 62) end
        local smd = Make('ueb4302', 0.26, 22)
        smd:SetCanTakeDamage(false)
        smd:GiveTacticalSiloAmmo(5)
        local had = smd:GetTacticalSiloAmmoCount()
        local function Mark(kind) for _, p in S.pockets do if p.kind == kind and p.state == 'active' then return p end end end
        local t0 = GetGameTick()
        while GetGameTick() - t0 < 24000 and not (seen.arty and seen.nuke) do
            WaitTicks(10)
            local kept = 0
            for _, u in S.units do if Ok(u) and u.ReforgedWave and GetGameTick() - (u.SvBorn or 0) > 100 then u:Kill() end end
            for _, kind in { 'arty', 'nuke' } do
                local p = not seen[kind] and Mark(kind)
                if p then
                    seen[kind] = true
                    local d = VDist2(p.x, p.z, Rs.Dome.x, Rs.Dome.z)
                    LOG(string.format('TEST note: %s in round %d at %.0f from the middle, edge %.0f, next %.0f, %d things stand there', kind, S.rsRound, d, Rs.Dome.radius, S.nextRadius or 0, table.getn(p.all)))
                    Check('the ' .. kind .. ' site stands outside the dome', d > Rs.Dome.radius + 15)
                    Check('its place is seen', p.guns[1]:GetBlip(brain:GetArmyIndex()) and p.guns[1]:GetBlip(brain:GetArmyIndex()):IsSeenNow(brain:GetArmyIndex()) or false)
                    Till(function() return S.waveUnits == 0 and not S.pending[1] end, 300)
                    KillWave()
                    WaitTicks(300)
                    Check('while it stands the dome stays open', not Rs.Dome.up)
                    if kind == 'arty' then
                        Till(function() KillWave(); return p.shots end, 1500)
                        Check('the artillery fires ' .. math.floor((GetGameTick() - p.born) / 10) .. ' s after it was announced', p.shots and GetGameTick() - p.born >= 890)
                    else
                        local at = p.nextLaunch
                        Check('the first launch comes ' .. math.floor((at - p.born) / 10) .. ' s after it was announced', at - p.born >= 2990)
                        Till(function() KillWave(); return (p.launches or 0) > 0 or GetGameTick() > at + 50 end, 6000)
                        Check('it was launched, after the warnings', (p.launches or 0) > 0)
                        local function Left() return table.getn(brain:GetListOfUnits(categories.STRUCTURE, false)) end
                        local before = Left()
                        Till(function() KillWave(); return false end, 700)
                        Check('and nothing fell: ' .. Left() .. ' of ' .. before .. ' buildings stand', Left() >= before - 1)
                        Check('the missile defence shot it down: ' .. (Ok(smd) and smd:GetTacticalSiloAmmoCount() or 'gone') .. ' of ' .. had .. ' left', Ok(smd) and smd:GetTacticalSiloAmmoCount() < had)
                        Check('the commander lives', Ok(cdr))
                    end
                    for _, u in p.guns do if Ok(u) then u:Kill() end end
                    Till(function() return p.state ~= 'active' end, 50)
                    Check('destroyed, it is over', p.state == 'cleared')
                    KillWave()
                    if not Mark('arty') and not Mark('nuke') and (S.phaseEnd - GetGameTick()) / 10 > 45 then
                        Check('and the dome can come back', Till(function() KillWave(); return Rs.Dome.up end, 450))
                    end
                end
            end
        end
        Check('both kinds of site came by round ' .. S.rsRound, seen.arty and seen.nuke)
        WaitTicks(20)
        LOG('TEST done: ' .. fails .. ' failed')
    end)
end
