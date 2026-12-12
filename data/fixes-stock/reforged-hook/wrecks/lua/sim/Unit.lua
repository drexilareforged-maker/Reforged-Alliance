-- [supcom-fork] (2026-12-11, builder fact) Wrecks: rebuilding on one, which deaths leave one, where it lies and how
-- long it takes to reclaim (the clean-room notes F-sim-305, 316, 317, 318). A Reforged hook (package "wrecks": the
-- engine joins it to the end of /lua/sim/Unit.lua only in a Reforged game, after the packages before it in name
-- order, so after the balance's wreck value and the falling package's sinking). Unit becomes a class of its own made
-- from the one it finds. The wreck's own damage rule is this package's /lua/wreckage.lua.
--   * Which deaths: a unit leaves a wreck when it was overkilled by no more than its health, was at least half built,
--     and, an EXPERIMENTAL or a STRUCTURE, was finished; whatever layer it died on (the blueprint's
--     Wreckage.WreckageLayers are not asked). Drones (POD) leave none, nor does a unit without a wreck blueprint.
--   * The value stays the balance's (the whole cost, the tech share, x 0.6 on the water, the overkill and build cuts).
--     The reclaim time multiplier is twice the blueprint's and is not cut by the overkill: the time follows the value.
--     The wreck's health is the unit's own maximum health x Wreckage.HealthMult, whole.
--   * Where: a unit that died off the land and the sea floor (in the air, on or under the water) leaves its wreck on
--     the ground (terrain height + the terrain type's offset), except a ship that was only partly built. In a game
--     with a human army that is no campaign, a wreck outside the playable area is moved to its nearest point inside.
--   * Rebuilding: an engineer (ENGINEER, no FACTORY) that starts a unit exactly on a wreck of that unit's blueprint
--     gives it a head start in health alone: max health x (the wreck's mass left / (BuildCostMass x Wreckage.MassMult))
--     x 0.5. The engine then builds it from there (its build progress catches up with its health). The wreck goes.
--     (The engine's own rebuild bonus is none, in both modes.)
--   * A unit killed while being built (in a factory, say) is no longer destroyed at once when its build fails: its
--     death goes on as any other, so it leaves its wreck when it was built enough, and its death destroys it.
-- The engine keeps no limit on the number of wrecks (Prop.AddBoundedProp does nothing in it).
do
    local Before = Unit

    local function Has(cat, u) return EntityCategoryContains(cat, u) end

    -- the playable area (x0, z0, x1, z1)
    local function Playable()
        local rect = ScenarioInfo.MapData and ScenarioInfo.MapData.PlayableRect
        if rect and rect[3] and rect[4] then return rect[1], rect[2], rect[3], rect[4] end
        local w, h = GetMapSize()
        return 0, 0, w, h
    end

    -- a game with a human army that is no campaign
    local function KeepInside()
        local t = ScenarioInfo.type
        if type(t) == 'string' and string.find(string.lower(t), 'campaign') then return false end
        for _, brain in ArmyBrains do
            if brain.BrainType == 'Human' then return true end
        end
        return false
    end

    local function Ground(x, z) return GetTerrainHeight(x, z) + GetTerrainTypeOffset(x, z) end

    Unit = Class(Before) {
        OnFailedToBeBuilt = function(self)
            if self.Dead then return end
            return Before.OnFailedToBeBuilt(self)
        end,

        CreateWreckage = function(self, overkillRatio)
            if overkillRatio and overkillRatio > 1 then return end
            if Has(categories.POD, self) then return end
            local w = self:GetBlueprint().Wreckage
            if not w or not w.Blueprint then return end
            local done = self:GetFractionComplete()
            if done < 0.5 then return end
            if done < 1 and (Has(categories.EXPERIMENTAL, self) or Has(categories.STRUCTURE, self)) then return end
            return self:CreateWreckageProp(overkillRatio)
        end,

        CreateWreckageProp = function(self, overkillRatio)
            local prop = Before.CreateWreckageProp(self, overkillRatio)
            if not prop then return prop end
            local w = self:GetBlueprint().Wreckage
            local time = (w.ReclaimTimeMultiplier or 1) * 2
            prop:SetReclaimValues(time, time, prop.MassReclaim or 0, prop.EnergyReclaim or 0)
            prop.ReforgedWreckTime = time
            prop.ReforgedWreckMass = prop.MassReclaim or 0
            prop.ReforgedWreckEnergy = prop.EnergyReclaim or 0
            local health = self:GetMaxHealth() * (w.HealthMult or 1)
            if health > 0 then
                prop:SetMaxHealth(health)
                prop:SetHealth(self, health)
            end
            local p = prop:GetPosition()
            local x, y, z = p[1], p[2], p[3]
            local layer = self:GetCurrentLayer()
            if layer ~= 'Land' and layer ~= 'Seabed' and not (Has(categories.NAVAL, self) and self:GetFractionComplete() < 1) then
                y = Ground(x, z)
            end
            if KeepInside() then
                local x0, z0, x1, z1 = Playable()
                local nx, nz = math.min(math.max(x, x0), x1), math.min(math.max(z, z0), z1)
                if nx ~= x or nz ~= z then
                    x, z = nx, nz
                    y = Ground(x, z)
                end
            end
            if x ~= p[1] or y ~= p[2] or z ~= p[3] then Warp(prop, Vector(x, y, z)) end
            return prop
        end,

        OnStartBeingBuilt = function(self, builder, layer)
            local r = Before.OnStartBeingBuilt(self, builder, layer)
            if builder and not builder.Dead and Has(categories.ENGINEER, builder) and not Has(categories.FACTORY, builder) then
                local p = self:GetPosition()
                local id = self:GetUnitId()
                for _, e in GetReclaimablesInRect(p[1] - 0.5, p[3] - 0.5, p[1] + 0.5, p[3] + 0.5) or {} do
                    if IsProp(e) and not e:BeenDestroyed() and type(e.AssociatedBP) == 'string' and string.lower(e.AssociatedBP) == id then
                        local q = e:GetPosition()
                        if math.abs(q[1] - p[1]) < 0.01 and math.abs(q[3] - p[3]) < 0.01 then
                            local bp = self:GetBlueprint()
                            local whole = (bp.Economy.BuildCostMass or 0) * ((bp.Wreckage or {}).MassMult or 0)
                            if whole > 0 then
                                local left = (e.MassReclaim or 0) * math.min(1, math.max(0, e:GetFractionComplete()))
                                local head = math.min(1, left / whole * 0.5)
                                if head > 0 and self:GetHealth() < self:GetMaxHealth() * head then
                                    self:SetHealth(builder, self:GetMaxHealth() * head)
                                end
                            end
                            e:Destroy()
                            break
                        end
                    end
                end
            end
            return r
        end,
    }
end
