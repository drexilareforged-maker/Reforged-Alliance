-- [supcom-fork] (2026-12-11, builder fact) A factory's pad is free as soon as the finished unit is clear of it (the
-- clean-room notes F-sim-313). A Reforged hook (package "engineering": joined to the end of /lua/defaultunits.lua only
-- in a Reforged game, after the packages before it in name order). The factory classes of this module are made anew on
-- top of what they are (FactoryUnit, AirFactoryUnit, LandFactoryUnit, SeaFactoryUnit, QuantumGateUnit), so the
-- factions' classes made from them afterwards (aeonunits.lua and the others) have it; nothing of the old classes is
-- assigned.
--   * A finished unit that is no aircraft is given a move-off-factory order (the engine's IssueMoveOffFactory) to the
--     roll-off point in the same tick, so the factory's rally orders follow it.
--   * The finishing animation plays at 10 x its speed, and back at 10 x when the pad is free.
--   * The factory stays busy only until the unit is gone or stands, on the map, more than half its larger footprint
--     side away from the factory's build bone, checked every 2 ticks. The original waited, every 0.5 s, for the unit's
--     move to the roll-off point to be done, so a unit held up there held the factory.
--   * An engineer that is no aircraft is turned to the roll-off spin (Unit:SetRotation) after the finishing animation,
--     just before it is let go (Reader R-q5 Q26b).
do
    local function Live(u) return u and not u.Dead and not u:BeenDestroyed() end

    -- half the larger footprint side of a unit
    local function HalfSide(u)
        local bp = u:GetBlueprint()
        local fp = bp.Footprint or {}
        return math.max(fp.SizeX or bp.SizeX or 1, fp.SizeZ or bp.SizeZ or 1) * 0.5
    end

    local function WithRollOff(Base)
        return Class(Base) {
            RollOffUnit = function(self)
                local u = self.UnitBeingBuilt
                if not Live(u) then return end
                local spin, x, y, z = self:CalculateRollOffPoint()
                self.ReforgedRollOffUnit = u
                IssueMoveOffFactory({ u }, Vector(x, y, z))
            end,

            FinishBuildThread = function(self, unitBeingBuilt, order)
                self:SetBusy(true)
                self:SetBlockCommandQueue(true)
                local bp = self:GetBlueprint()
                local bpAnim = bp.Display.AnimationFinishBuildLand
                if bpAnim and unitBeingBuilt and EntityCategoryContains(categories.LAND, unitBeingBuilt) then
                    self.RollOffAnim = CreateAnimator(self):PlayAnim(bpAnim):SetRate(10)
                    self.Trash:Add(self.RollOffAnim)
                    WaitTicks(1)
                    WaitFor(self.RollOffAnim)
                end
                -- an engineer (only those) is turned to the roll-off spin just before it is let go, a spin of 0 too
                -- (Reader R-q5 Q26b; Unit:SetRotation, degrees, 0 = +z)
                if order ~= 'Upgrade' and Live(unitBeingBuilt) and EntityCategoryContains(categories.ENGINEER, unitBeingBuilt)
                    and not EntityCategoryContains(categories.AIR, unitBeingBuilt) then
                    local ok, spin = pcall(self.CalculateRollOffPoint, self)
                    if ok then unitBeingBuilt:SetRotation(tonumber(spin) or 0) end
                end
                if Live(unitBeingBuilt) then unitBeingBuilt:DetachFrom(true) end
                self:DetachAll(bp.Display.BuildAttachBone or 0)
                self:DestroyBuildRotator()
                if order ~= 'Upgrade' then
                    ChangeState(self, self.RollingOffState)
                else
                    self:SetBusy(false)
                    self:SetBlockCommandQueue(false)
                end
            end,

            PlayFxRollOffEnd = function(self)
                if self.RollOffAnim then
                    self.RollOffAnim:SetRate(-10)
                    WaitFor(self.RollOffAnim)
                    self.RollOffAnim:Destroy()
                    self.RollOffAnim = nil
                end
            end,

            RolloffBody = function(self)
                self:SetBusy(true)
                self:SetBlockCommandQueue(true)
                self:PlayFxRollOff()
                local u = self.UnitBeingBuilt
                local bone = self:GetBlueprint().Display.BuildAttachBone or 0
                if Live(u) and not EntityCategoryContains(categories.AIR, u) then
                    local half = HalfSide(u)
                    while Live(u) and Live(self) do
                        local a, b = u:GetPosition(), self:GetPosition(bone)
                        if VDist2(a[1], a[3], b[1], b[3]) > half then break end
                        WaitTicks(2)
                    end
                else
                    -- (an aircraft: no move off; the original's wait for its move)
                    while Live(u) and self.MoveCommand and not IsCommandDone(self.MoveCommand) do
                        WaitTicks(2)
                    end
                end
                self.MoveCommand = nil
                self.ReforgedRollOffUnit = nil
                self:PlayFxRollOffEnd()
                self:SetBusy(false)
                self:SetBlockCommandQueue(false)
                ChangeState(self, self.IdleState)
            end,
        }
    end

    FactoryUnit = WithRollOff(FactoryUnit)
    AirFactoryUnit = WithRollOff(AirFactoryUnit)
    LandFactoryUnit = WithRollOff(LandFactoryUnit)
    SeaFactoryUnit = WithRollOff(SeaFactoryUnit)
    QuantumGateUnit = WithRollOff(QuantumGateUnit)
end
