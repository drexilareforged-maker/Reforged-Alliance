-- [supcom-fork] (2026-12-11, builder fact) Wrecks: rebuilding on one, which deaths leave one, where it lies and how
-- long it takes to reclaim (the clean-room notes F-sim-305, 316, 317, 318). A Reforged hook (package "wrecks": the
-- engine joins it to the end of /lua/sim/Unit.lua only in a Reforged game, after the packages before it in name
-- order, so after the balance's wreck value and the falling package's sinking). Unit becomes a class of its own made
-- from the one it finds. The wreck's own damage rule is this package's /lua/wreckage.lua.
--   * Which deaths: a unit leaves a wreck when it was overkilled by no more than its health, was at least half built,
--     and, an EXPERIMENTAL or a STRUCTURE, was finished; whatever layer it died on (the blueprint's
--     Wreckage.WreckageLayers are not asked). Drones (POD) leave none, nor does a unit without a wreck blueprint.
--   * The value stays the balance's (the whole cost, the tech share, x 0.6 on the water, the overkill and build cuts),
--     except that the tech share is the mass's alone: the energy is the whole energy cost x Wreckage.EnergyMult, then
--     x 0.6 on the water and the same cuts (F-sim-317). The reclaim time multiplier is twice the blueprint's and is
--     not cut by the overkill: the time follows the value. The wreck's health is the unit blueprint's maximum health x
--     Wreckage.HealthMult (1 when it has none), whole: veterancy or buffs on the unit do not raise it.
--   * Where (F-sim-318, 564): a finished unit that died in the air, and a finished ship or submarine (NAVAL, no
--     STRUCTURE), leaves its wreck on the ground (terrain height + the terrain type's offset), the sea floor under
--     water; a unit on the land or the sea floor too. Anything else keeps the game's place (a hovering unit or a
--     structure on the water: the surface). A unit still under construction leaves its wreck where it is (in its
--     factory, never pushed into the ground). In a game with a human army that is no campaign, a wreck outside the
--     playable area is moved to its nearest point inside.
--   * The wreck's hit box (F-sim-564) is the dying unit's own: its blueprint box (SizeX/Y/Z, CollisionOffsetX/Y/Z) with
--     the bottom at the offset, as the engine places a unit's, at the unit's own height when the wreck stayed where
--     the unit was, turned as the wreck. (The game's centred the box on the offset, half its height lower.) An
--     aircraft that fell lies flat: only its heading is kept.
--   * Rebuilding: an engineer (ENGINEER, no FACTORY) that starts a unit exactly on a wreck of that unit's blueprint
--     gives it a head start in health alone: max health x (the wreck's mass left / (BuildCostMass x Wreckage.MassMult))
--     x 0.5. The engine then builds it from there (its build progress catches up with its health). The wreck goes.
--     [rebuild141] (2026-12-26, bug post 1586554130011394151) So too on the wreck of a unit its blueprint names in
--     Economy.RebuildBonusIds, as in the original game (a tech 1 factory on the wreck of a tech 2 or 3 one of its kind; a
--     support factory on its HQ's): the engine keeps that wreck for the rebuild and removes it, so without this the wreck
--     and its mass were gone for nothing. A wreck worth more than the new unit gives no more than the half.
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

    -- the tech share the balance's wreck value puts on mass and energy alike (its CreateWreckageProp); energy takes none
    local function TechShare(u)
        if Has(categories.COMMAND, u) or Has(categories.SUBCOMMANDER, u) then return 0.9 end
        if Has(categories.EXPERIMENTAL, u) then return 0.6 end
        if Has(categories.TECH3, u) then return 0.7 end
        if Has(categories.TECH2, u) then return 0.8 end
        if Has(categories.TECH1, u) then return 0.9 end
        return 1
    end

    -- [rebuild141] may a unit of blueprint bp be rebuilt on the wreck of unit `was`?
    local function RebuildsOn(bp, id, was)
        if was == id then return true end
        for _, other in (bp.Economy or {}).RebuildBonusIds or {} do
            if type(other) == 'string' and string.lower(other) == was then return true end
        end
        return false
    end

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
            local share = TechShare(self)
            local energy = (prop.EnergyReclaim or 0) / share
            if prop.MaxEnergyReclaim then
                prop:SetMaxReclaimValues(prop.ReclaimTimeMassMult or time, prop.ReclaimTimeEnergyMult or time,
                    prop.MaxMassReclaim or 0, prop.MaxEnergyReclaim / share)
            end
            prop:SetReclaimValues(time, time, prop.MassReclaim or 0, energy)
            prop.ReforgedWreckTime = time
            prop.ReforgedWreckMass = prop.MassReclaim or 0
            prop.ReforgedWreckEnergy = energy
            local def = self:GetBlueprint().Defense or {}
            local health = (def.MaxHealth or def.Health or self:GetMaxHealth()) * (w.HealthMult or 1)
            if health > 0 then
                prop:SetMaxHealth(health)
                prop:SetHealth(self, health)
            end
            local p = prop:GetPosition()
            local x, y, z = p[1], p[2], p[3]
            local at = self:GetPosition()
            local layer = self:GetCurrentLayer()
            local moved = false
            if self:GetFractionComplete() < 1 then
                y = at[2]
            elseif layer == 'Air' or (Has(categories.NAVAL, self) and not Has(categories.STRUCTURE, self)) then
                y = Ground(x, z)
                moved = true
            end
            if KeepInside() then
                local x0, z0, x1, z1 = Playable()
                local nx, nz = math.min(math.max(x, x0), x1), math.min(math.max(z, z0), z1)
                if nx ~= x or nz ~= z then
                    x, z = nx, nz
                    y = Ground(x, z)
                    moved = true
                end
            end
            if x ~= p[1] or y ~= p[2] or z ~= p[3] then Warp(prop, Vector(x, y, z)) end
            local fell = Has(categories.AIR, self) and (layer == 'Air' or self.ReforgedFalling or self.ReforgedCrashLayer)
            if fell then
                -- lying flat: the heading alone (the turn about the up axis that keeps the nose's way)
                local q = self:GetOrientation()
                local qx, qy, qz, qw = q[1], q[2], q[3], q[4]
                local yaw = math.atan2(2 * (qx * qz + qw * qy), 1 - 2 * (qx * qx + qy * qy))
                prop:SetOrientation({ 0, math.sin(yaw / 2), 0, math.cos(yaw / 2) }, true)
            end
            local bp = self:GetBlueprint()
            local sx, sy, sz = bp.SizeX or 1, bp.SizeY or 1, bp.SizeZ or 1
            local dy = moved and 0 or (at[2] - y)
            prop:SetPropCollision('Box', bp.CollisionOffsetX or 0, (bp.CollisionOffsetY or 0) + sy * 0.5 + dy,
                bp.CollisionOffsetZ or 0, sx * 0.5, sy * 0.5, sz * 0.5)
            return prop
        end,

        OnStartBeingBuilt = function(self, builder, layer)
            local r = Before.OnStartBeingBuilt(self, builder, layer)
            if builder and not builder.Dead and Has(categories.ENGINEER, builder) and not Has(categories.FACTORY, builder) then
                local p = self:GetPosition()
                local id = self:GetUnitId()
                for _, e in GetReclaimablesInRect(p[1] - 0.5, p[3] - 0.5, p[1] + 0.5, p[3] + 0.5) or {} do
                    if IsProp(e) and not e:BeenDestroyed() and type(e.AssociatedBP) == 'string'
                        and RebuildsOn(self:GetBlueprint(), id, string.lower(e.AssociatedBP)) then
                        local q = e:GetPosition()
                        if math.abs(q[1] - p[1]) < 0.01 and math.abs(q[3] - p[3]) < 0.01 then
                            local bp = self:GetBlueprint()
                            local whole = (bp.Economy.BuildCostMass or 0) * ((bp.Wreckage or {}).MassMult or 0)
                            if whole > 0 then
                                local left = (e.MassReclaim or 0) * math.min(1, math.max(0, e:GetFractionComplete()))
                                local head = math.min(1, left / whole) * 0.5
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
