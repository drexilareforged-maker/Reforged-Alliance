-- [reforged-rules] (2026-12-11, builder fact) F-sim-383 (clean-room sim.md group D), package "novax": joined to the
-- end of this unit's script in a Reforged game only. The Novax centre is a factory whose one product is its satellite
-- (the blueprint half: rules/54-novax.lua). Our own class, made from the game's air factory class; the game's own
-- class (a structure that made one free satellite) is not used.
--   * No free satellite: it is built as any unit is, on the launch cradle (the arms open into it once the centre is
--     finished, the game's own animation and sound). An AI army's centre orders its first one by itself.
--   * One at a time: from the moment one is finished until it is gone the centre may not build another (its own
--     build restriction); an order for one then is dropped when its turn comes, and one queued behind it too.
--   * Finished, the satellite is launched (the game's launch animation and sound, the arms close back after it),
--     let go, opened, and sent to the centre's rally point.
--   * When its satellite dies or is destroyed, the centre orders a new one by itself (unless one is queued already).
--     The centre does not die with its satellite; killed, it kills its satellite (which falls), destroyed it destroys
--     it, as the game's own did. Captured or given, it takes its satellite along (this package's /lua/SimUtils.lua).
do
    local AirFactoryUnit = import('/lua/defaultunits.lua').AirFactoryUnit
    local EffectUtil = import('/lua/EffectUtilities.lua')
    local Cradle = 'Attachpoint01'
    local OpenAnim = '/units/XEB2402/XEB2402_aopen.sca'
    local LaunchAnim = '/units/XEB2402/XEB2402_aopen01.sca'

    local function Alive(u) return u and not u.Dead and not u:BeenDestroyed() end

    XEB2402 = Class(AirFactoryUnit) {
        DeathThreadDestructionWaitTime = 8,

        OnStopBeingBuilt = function(self, builder, layer)
            AirFactoryUnit.OnStopBeingBuilt(self, builder, layer)
            self:ForkThread(self.ReforgedCradleThread)
        end,

        -- the arms open into the cradle, with the game's own lights
        ReforgedCradleThread = function(self)
            local army = self:GetArmy()
            local function Fx(bone, bp, x, y, z, scale)
                local e = CreateAttachedEmitter(self, bone, army, bp)
                if x then e:OffsetEmitter(x, y, z) end
                if scale then e:ScaleEmitter(scale) end
                self.Trash:Add(e)
            end
            local blink = '/effects/emitters/light_blue_blinking_01_emit.bp'
            Fx('Tower_B04', blink, 0.06, -0.10, 1.90)
            Fx('Tower_B04', blink, -0.06, -0.10, 1.90)
            Fx('Tower_B04', blink, 0.08, -0.5, 1.60)
            Fx('Tower_B04', blink, -0.04, -0.5, 1.60)
            Fx('ConstuctBeam01', '/effects/emitters/light_red_rotator_01_emit.bp', nil, nil, nil, 2)
            Fx('ConstuctBeam02', '/effects/emitters/light_red_rotator_01_emit.bp', nil, nil, nil, 2)
            if not self.AnimManip then
                self.AnimManip = CreateAnimator(self)
                self.Trash:Add(self.AnimManip)
            end
            self.AnimManip:PlayAnim(OpenAnim)
            self:PlayUnitSound('MoveArms')
            WaitFor(self.AnimManip)
            -- every army's centre orders its first satellite by itself (2026-12-19, units2, PR-94: the game's own centre made
            -- one the moment it was finished, so a player's did not need a second build; the order is the player's to
            -- cancel, and the satellite still costs what it costs)
            if not ArmyIsCivilian(army) and not self.ReforgedSatellite and not self.Dead and not self:BeenDestroyed()
                and self:GetNumBuildOrders(categories.SATELLITE) == 0 and self:CanBuild('xea0002') then
                IssueBuildFactory({ self }, 'xea0002', 1)
            end
        end,

        -- (the satellite is built straight on the cradle bone: no turning rotator)
        CreateBuildRotator = function(self) end,

        CreateBuildEffects = function(self, unitBeingBuilt, order)
            WaitSeconds(0.1)
            for _, bone in { 'ConstuctBeam01', 'ConstuctBeam02' } do
                self.BuildEffectsBag:Add(CreateAttachedEmitter(self, bone, self:GetArmy(), '/effects/emitters/flashing_blue_glow_01_emit.bp'))
                self.BuildEffectsBag:Add(self:ForkThread(EffectUtil.CreateDefaultBuildBeams, unitBeingBuilt, { bone }, self.BuildEffectsBag))
            end
        end,

        OnStartBuild = function(self, unitBeingBuilt, order)
            AirFactoryUnit.OnStartBuild(self, unitBeingBuilt, order)
            -- (a second one begun after all: the orders are cleared, which cancels it)
            if Alive(self.ReforgedSatellite) and unitBeingBuilt ~= self.ReforgedSatellite then
                self:ForkThread(function(c)
                    WaitTicks(1)
                    if Alive(c) then IssueClearCommands({ c }) end
                end)
            end
        end,

        -- the satellite and its centre know each other; the centre builds no other while it lives
        ReforgedLink = function(self, sat)
            self.ReforgedSatellite = sat
            sat.ReforgedCentre = self
            self:AddBuildRestriction(categories.SATELLITE)
            self:RequestRefreshUI()
        end,

        OnStopBuild = function(self, unitBeingBuilt, order)
            local u = unitBeingBuilt
            if Alive(u) and u:GetFractionComplete() >= 1 and EntityCategoryContains(categories.SATELLITE, u) then
                -- (at once, before the factory's next order can start)
                self:ReforgedLink(u)
                self:SetBusy(true)
                self:SetBlockCommandQueue(true)
            end
            AirFactoryUnit.OnStopBuild(self, unitBeingBuilt, order)
        end,

        FinishBuildThread = function(self, unitBeingBuilt, order)
            local sat = unitBeingBuilt
            if not sat or self.ReforgedSatellite ~= sat then
                return AirFactoryUnit.FinishBuildThread(self, unitBeingBuilt, order)
            end
            self:SetBusy(true)
            self:SetBlockCommandQueue(true)
            IssueClearCommands({ sat })  -- (the factory's rally orders it was given: it is sent once launched)
            local anim = self.AnimManip
            if not anim then
                anim = CreateAnimator(self)
                self.Trash:Add(anim)
                self.AnimManip = anim
            end
            anim:PlayAnim(LaunchAnim)
            self:PlayUnitSound('LaunchSat')
            WaitFor(anim)
            if self.ReforgedHandingOver or self.ReforgedSatellite ~= sat or not Alive(sat) then return end
            local army = self:GetArmy()
            self.Trash:Add(CreateAttachedEmitter(self, 'XEB2402', army, '/effects/emitters/uef_orbital_death_laser_launch_01_emit.bp'):OffsetEmitter(0, 0, 1))
            self.Trash:Add(CreateAttachedEmitter(self, 'XEB2402', army, '/effects/emitters/uef_orbital_death_laser_launch_02_emit.bp'):OffsetEmitter(0, 2, 1))
            self:ReforgedRelease(sat, true)
            -- the arms close back into the cradle
            anim:SetRate(-1)
            WaitFor(anim)
            if self.ReforgedHandingOver then return end
            self:SetBusy(false)
            self:SetBlockCommandQueue(false)
            ChangeState(self, self.IdleState)
        end,

        -- the satellite let go from the cradle and opened (send: to the rally point)
        ReforgedRelease = function(self, sat, send)
            if self.UnitBeingBuilt == sat then self.UnitBeingBuilt = nil end
            if sat:GetParent() ~= sat then sat:DetachFrom(true) end
            self:DetachAll(Cradle)
            if sat.Open then sat:Open() end
            sat.ReforgedLaunched = true
            if send then
                local rally = self:GetRallyPoint()
                local queue = sat:GetCommandQueue()
                if rally and not (queue and queue[1]) then IssueMove({ sat }, rally) end
            end
        end,

        -- (from the satellite: it died or is gone)
        ReforgedSatelliteLost = function(self, sat)
            if self.ReforgedSatellite ~= sat then return end
            self.ReforgedSatellite = nil
            if self.UnitBeingBuilt == sat then self.UnitBeingBuilt = nil end
            if self.ReforgedGone or self.Dead or self:BeenDestroyed() then return end
            self:RemoveBuildRestriction(categories.SATELLITE)
            self:RequestRefreshUI()
            if self:GetNumBuildOrders(categories.SATELLITE) == 0 then
                IssueBuildFactory({ self }, sat:GetUnitId(), 1)
            end
        end,

        OnKilled = function(self, instigator, type, overkillRatio)
            self.ReforgedGone = true
            local sat = self.ReforgedSatellite
            self.ReforgedSatellite = nil
            if sat and self.UnitBeingBuilt == sat then self.UnitBeingBuilt = nil end
            if Alive(sat) and not sat.IsDying then
                if sat:GetParent() ~= sat then sat:DetachFrom(true) end
                sat:Kill()
            end
            AirFactoryUnit.OnKilled(self, instigator, type, overkillRatio)
        end,

        OnDestroy = function(self)
            self.ReforgedGone = true
            local sat = self.ReforgedSatellite
            self.ReforgedSatellite = nil
            if not self.ReforgedHandingOver and Alive(sat) and not sat.IsDying then sat:Destroy() end
            AirFactoryUnit.OnDestroy(self)
        end,
    }
    TypeClass = XEB2402
end
