-- [supcom-fork] (2026-12-12, builder fact) Where a finished unit leaves its factory (the clean-room notes F-sim-314,
-- 625). A Reforged hook (package "rolloff": joined to the end of /lua/defaultunits.lua only in a Reforged game, after
-- the packages before it in name order, the engineering package's roll-off among them). The factory classes of this
-- module are made anew on top of what they are (FactoryUnit, AirFactoryUnit, LandFactoryUnit, SeaFactoryUnit,
-- QuantumGateUnit), so the factions' classes made from them afterwards have it.
--   * The roll-off point is the one of the blueprint's Physics.RollOffPoints nearest the rally point. A factory that
--     guards (assists) another follows the guard chain to its end and takes that factory's rally point; with no rally
--     point at all, the point nearest the factory itself.
--   * A naval factory fits the point to the ship: its x is the build attach bone's x offset from the factory, its z
--     (1 + 0.1 x the ship's SizeZ) x the point's z, so a long ship clears the dock before it turns. The rule holds for
--     every naval factory (SeaFactoryUnit). The naval factories' points themselves: rules/59-rolloff.lua.
--   * (A naval factory's failed build: the unit, always unfinished then, is removed by its own OnFailedToBeBuilt; no
--     factory script here removes a finished one.)
do
    local function Live(u) return u and not u.Dead and not u:BeenDestroyed() end

    -- the rally point of the factory at the end of the guard chain (nil when it has none)
    local function Rally(self)
        local f, seen = self, {}
        for i = 1, 20 do
            seen[f] = true
            local g = f.GetGuardedUnit and f:GetGuardedUnit()
            if not Live(g) or seen[g] or not EntityCategoryContains(categories.FACTORY, g) then break end
            f = g
        end
        return f:GetRallyPoint()
    end

    local function WithPoint(Base, naval)
        return Class(Base) {
            CalculateRollOffPoint = function(self)
                local points = self:GetBlueprint().Physics.RollOffPoints
                local px, py, pz = unpack(self:GetPosition())
                if not points or not points[1] then return 0, px, py, pz end
                local rally = naval and self:GetRallyPoint() or Rally(self)
                local rx, rz = px, pz
                if rally then rx, rz = rally[1], rally[3] end
                local key, lowest = 1, nil
                for k, v in points do
                    local d = VDist2(rx, rz, v.X + px, v.Z + pz)
                    if not lowest or d < lowest then key, lowest = k, d end
                end
                local p = points[key]
                local built = self.UnitBeingBuilt
                local spin = p.UnitSpin
                local ubp = built and not built:BeenDestroyed() and built:GetBlueprint()
                if ubp and ubp.Display and ubp.Display.ForcedBuildSpin then spin = ubp.Display.ForcedBuildSpin end
                local x, z = p.X, p.Z
                if naval and ubp then
                    local bone = self:GetBlueprint().Display.BuildAttachBone or 0
                    x = self:GetPosition(bone)[1] - px
                    z = (1 + 0.1 * (ubp.SizeZ or 0)) * p.Z
                end
                return spin, x + px, p.Y + py, z + pz
            end,
        }
    end

    FactoryUnit = WithPoint(FactoryUnit)
    AirFactoryUnit = WithPoint(AirFactoryUnit)
    LandFactoryUnit = WithPoint(LandFactoryUnit)
    SeaFactoryUnit = WithPoint(SeaFactoryUnit, true)
    QuantumGateUnit = WithPoint(QuantumGateUnit)
end
