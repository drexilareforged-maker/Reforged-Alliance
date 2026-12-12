-- [reforged-weapons] (2026-12-11, builder tgt) Layers and movement (clean-room sim.md F-sim-365, 366, 367), a Reforged
-- hook (package "units-layers": joined to the end of /lua/sim/Unit.lua after the packages before it in name order;
-- only in a Reforged game). Each change wraps what it finds.
--
--   F-sim-365 1. A mobile unit's layer handling runs once more when it is finished, as if it came from no layer
--                onto its own (OnLayerChange(layer, 'None')): every per-layer rule (speed multipliers, sonar, build
--                rules, water vision) holds from its first tick, also for a unit built in the water or on the sea
--                floor. (The engine's own 'None' event comes at creation, before the unit's scripts are set up.)
--             2. Water vision is switched on when a unit with a water vision radius goes from Land or no layer to
--                Seabed, Water or Sub, and off when it goes from Seabed, Water, Sub or no layer to Land (the original
--                switched it only between Seabed and Land).
--             3. A unit's Dive button is taken away while it dives or surfaces (vertical motion Up or Down) and given
--                back when it reaches the top or the bottom: no second dive or surface order mid-way.
--   F-sim-366 Physics.WaterSpeedMultiplier applies to hover units on the Water layer and to the other units that have
--             it (the slow amphibious Wagner) on the Seabed layer; on any other layer the multiplier is 1. The
--             Megalith's own script keeps its own (Seabed, 1.25). The engine applies a multiplier below 1 twice, as the
--             original's engine does, so the written value gives the same speed as in other games with it.
--   F-sim-367 1. A mobile builder told to build or assist a unit of an army that is neither its own nor allied stops:
--                a beat later (out of the build's own beat) its orders are cleared; the unit gets no more from it.
--             2. (A unit that cannot fly, let go by a transport in the air, already falls without thrust of its own
--                in this engine until it lands, in every game: nothing here for it.)
do
    local Before = Unit
    local Has = EntityCategoryContains
    local Wet = { Seabed = true, Water = true, Sub = true }

    local function Gone(u) return not u or u:BeenDestroyed() or u.Dead end

    -- the speed multiplier F-sim-366 gives a unit on layer, or nil when the unit has none of its own to apply
    local function WaterMult(self, layer)
        local bp = self:GetBlueprint()
        local m = bp.Physics and bp.Physics.WaterSpeedMultiplier
        if not m or string.lower(self:GetUnitId() or '') == 'xrl0403' then return nil end
        if Has(categories.HOVER, self) then
            if layer == 'Water' then return m end
            return 1
        end
        if layer == 'Seabed' then return m end
        return 1
    end

    Unit = Class(Before) {
        OnLayerChange = function(self, new, old)
            Before.OnLayerChange(self, new, old)
            if self.Dead then return end
            local bp = self:GetBlueprint()
            if bp.Intel and (bp.Intel.WaterVisionRadius or 0) > 0 then
                if Wet[new] and (old == 'Land' or old == 'None') then
                    self:EnableIntel('WaterVision')
                elseif new == 'Land' and (Wet[old] or old == 'None') then
                    self:DisableIntel('WaterVision')
                end
            end
            local m = WaterMult(self, new)
            if m and m ~= (self.ReforgedWaterMult or 1) then
                self.ReforgedWaterMult = m
                self:SetSpeedMult(m)
            end
        end,

        OnStopBeingBuilt = function(self, builder, layer)
            local r = Before.OnStopBeingBuilt(self, builder, layer)
            if not Gone(self) and Has(categories.MOBILE, self) then
                self:OnLayerChange(self:GetCurrentLayer(), 'None')
            end
            return r
        end,

        OnMotionVertEventChange = function(self, new, old)
            Before.OnMotionVertEventChange(self, new, old)
            if new == 'Up' or new == 'Down' then
                if not self.ReforgedDiveHidden and not self.Dead and self:TestCommandCaps('RULEUCC_Dive') then
                    self.ReforgedDiveHidden = true
                    self:RemoveCommandCap('RULEUCC_Dive')
                end
            elseif (new == 'Top' or new == 'Bottom') and self.ReforgedDiveHidden then
                self.ReforgedDiveHidden = nil
                if not self:BeenDestroyed() then self:AddCommandCap('RULEUCC_Dive') end
            end
        end,

        OnStartBuild = function(self, built, order)
            local r = Before.OnStartBuild(self, built, order)
            if built and not Gone(self) and not built:BeenDestroyed() and Has(categories.MOBILE, self) then
                local own, theirs = self:GetArmy(), built:GetArmy()
                if own ~= theirs and not IsAlly(own, theirs) then
                    self:ForkThread(function(self)
                        WaitTicks(1)
                        if not Gone(self) then IssueClearCommands({ self }) end
                    end)
                end
            end
            return r
        end,
    }
end
