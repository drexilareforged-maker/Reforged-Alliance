-- [reforged-rules] (2026-12-12, builder fact) F-sim-393 HARMS sinks into place (clean-room sim.md group D; the table's
-- row "sinking acceleration to the seabed" 0.5), package "sinking": joined to the end of this unit's script in a
-- Reforged game only. The unit is built on the water (the balance layer's layer rule) and, once finished, goes down:
-- its model (a slider on the root bone) and its collision box fall with the acceleration of Reforged.SinkAcceleration
-- (distance = a x t x t / 2) for at most Reforged.SinkSeconds (3.4 s) or until the bottom, then it stays there.
-- Enemy armies that had seen it (a blip) when it began get a vision flash at its place for 0.3 s, radius 4. A HARMS
-- that dies while it is still going down keeps going down while it dies. The reference does it by swapping the unit for
-- a hidden copy; this does it to the unit itself (same health, fire state and orders). The aim point of weapons
-- shooting at it stays where its blueprint puts it (engine batch).
do
    local Base = TypeClass
    TypeClass = Class(Base) {
        OnStopBeingBuilt = function(self, builder, layer)
            Base.OnStopBeingBuilt(self, builder, layer)
            self:ReforgedHarmsSink(true)
        end,

        ReforgedHarmsSink = function(self, flash)
            if self.ReforgedHarmsStarted then return end
            self.ReforgedHarmsStarted = true
            local bp = self:GetBlueprint()
            local r = bp.Reforged or {}
            local accel, seconds = r.SinkAcceleration, r.SinkSeconds
            if not accel or not seconds then return end
            local pos = self:GetPosition()
            local depth = pos[2] - GetTerrainHeight(pos[1], pos[3])
            if depth <= 0 then return end
            ForkThread(self.ReforgedHarmsSinkMain, self, accel, seconds, depth, flash,
                r.SinkFlashRadius or 4, r.SinkFlashSeconds or 0.3)
        end,

        ReforgedHarmsSinkMain = function(self, accel, seconds, depth, flash, flashRadius, flashSeconds)
            local bp = self:GetBlueprint()
            local ox, oy, oz = bp.CollisionOffsetX or 0, bp.CollisionOffsetY or 0, bp.CollisionOffsetZ or 0
            local sx, sy, sz = bp.SizeX or 1, bp.SizeY or 1, bp.SizeZ or 1
            local slider = CreateSlider(self, 0)
            self.Trash:Add(slider)
            local t, down, seen, have = 0, 0, {}, {}
            -- the enemy armies that have a blip of it (it has been seen), added to `seen` once each
            local function Look()
                local mine = self:GetArmy()
                for i, _ in ArmyBrains do
                    if i ~= mine and IsEnemy(mine, i) and self:GetBlip(i) and not have[i] then
                        have[i] = true
                        table.insert(seen, i)
                    end
                end
            end
            while not self:BeenDestroyed() and t < seconds and down < depth do
                WaitTicks(1)
                if self:BeenDestroyed() then return end
                if flash then Look() end
                t = math.min(t + 0.1, seconds)
                down = math.min(0.5 * accel * t * t, depth)
                slider:SetGoal(0, -down, 0)
                slider:SetSpeed(-1)
                self.ReforgedHarmsDown = down
                self:SetCollisionShape('Box', ox, oy + sy * 0.5 - down, oz, sx * 0.5, sy * 0.5, sz * 0.5)
            end
            if self:BeenDestroyed() then return end
            self.ReforgedHarmsDone = true
            if self.Dead then return end
            if flash then Look() end
            -- the enemies that had seen it get a brief look at its final place
            local pos = self:GetPosition()
            local VizMarker = import('/lua/sim/VizMarker.lua').VizMarker
            for _, i in ipairs(seen) do
                self.ReforgedHarmsFlashed = (self.ReforgedHarmsFlashed or 0) + 1
                self.Trash:Add(VizMarker({
                    X = pos[1], Z = pos[3], Radius = flashRadius, LifeTime = flashSeconds, Army = i,
                    Omni = false, Radar = false, Vision = true, WaterVision = true,
                }))
            end
        end,
    }
end
