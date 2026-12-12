-- [cmd] Reforged teleport (ours, 2026-12-11; task Q3-sim area "Teleport", built from the plain-words descriptions in
-- the clean-room notes sim.md F-sim-215 and F-sim-216). A Reforged hook (package "teleport"): the engine joins it to
-- the end of /lua/sim/Unit.lua only in a Reforged game, after the "balance" package, whose teleport (the cost and
-- time by distance, the arrival blast, Reforged.TeleportByDistance / TeleportDelay / TeleportFlatEnergy) it builds on.
-- A Vanilla game never reads this file. What it adds:
--   - the order is ignored when the unit teleports itself without the teleport order (RULEUCC_Teleport), or when the
--     spot lies outside the playable area less a border of 1 (a teleport cut short so: the unit stays where it is);
--   - the charge shows at the destination too: the game's own charge effect and the start sound there, from 40 % of
--     the charge time for units that pay by distance, after the blueprint's teleport delay for the others;
--   - at the end of the charge the unit jumps only if it is still teleporting and, teleporting itself, still has the
--     teleport order (it may have been loaded into a transport, or its teleporter enhancement removed); otherwise it
--     stays, its orders are cleared and it can move again;
--   - a UEF unit's arrival pushes over the trees within 9 and hides the unit for 0.3 s; a unit killed while hidden is
--     shown again.
-- The game's own effects only (the original's effect templates), nothing drawn or copied in.
-- (The engine's TestCommandCaps reads the blueprint's orders, as the original's does, not the ones a script added or
--  took off since; so this file keeps the unit's own changes, ReforgedHasCommandCap below.)
do
    local EffectTemplate = import('/lua/EffectTemplates.lua')
    local EntityClass = import('/lua/sim/Entity.lua').Entity
    local Before = Unit

    -- the playable area (x0, z0, x1, z1)
    local function Playable()
        local rect = ScenarioInfo.MapData and ScenarioInfo.MapData.PlayableRect
        if rect and rect[3] and rect[4] then return rect[1], rect[2], rect[3], rect[4] end
        local w, h = GetMapSize()
        return 0, 0, w, h
    end

    -- the charge's time in seconds to `location` (the balance package's cost when it is there, else the game's own)
    local function ChargeTime(unit, location)
        if unit.ReforgedTeleportCost then
            local _, time = unit:ReforgedTeleportCost(location)
            return time or 5
        end
        local eco = unit:GetBlueprint().Economy or {}
        local energy = (eco.BuildCostMass or 0) * (eco.TeleportMassMod or 0.01) + (eco.BuildCostEnergy or 0) * (eco.TeleportEnergyMod or 0.01)
        return energy * (eco.TeleportTimeMod or 0.01)
    end

    local function ClearDestination(unit)
        if unit.ReforgedTeleportThere then
            for _, fx in unit.ReforgedTeleportThere.fx do fx:Destroy() end
            unit.ReforgedTeleportThere.entity:Destroy()
            unit.ReforgedTeleportThere = nil
        end
        if unit.ReforgedTeleportThereThread then
            KillThread(unit.ReforgedTeleportThereThread)
            unit.ReforgedTeleportThereThread = nil
        end
    end

    -- the charge at the destination: an empty entity on the spot carries the game's charge effect and the start sound
    local function DestinationThread(unit, location)
        local bp = unit:GetBlueprint()
        local own = bp.Reforged or {}
        local wait = own.TeleportByDistance and 0.4 * ChargeTime(unit, location) or (own.TeleportDelay or 0)
        if wait > 0 then WaitSeconds(wait) end
        if unit.Dead or not unit:IsUnitState('Teleporting') then return end
        local x, z = location[1], location[3]
        local spot = EntityClass({ Owner = unit })
        Warp(spot, Vector(x, GetSurfaceHeight(x, z), z))
        local there = { entity = spot, fx = {} }
        unit.ReforgedTeleportThere = there
        local army = unit:GetArmy()
        local up = ((bp.Physics or {}).MeshExtentsY or 1) / 2
        for _, v in EffectTemplate.GenericTeleportCharge01 do
            table.insert(there.fx, CreateEmitterAtEntity(spot, army, v):OffsetEmitter(0, up, 0))
        end
        local sound = bp.Audio and bp.Audio.TeleportStart
        if sound then spot:PlaySound(sound) end
    end

    Unit = Class(Before) {
        -- the unit's orders as they are now: the blueprint's, with what its scripts added or took off since
        AddCommandCap = function(self, cap)
            self.ReforgedCommandCaps = self.ReforgedCommandCaps or {}
            self.ReforgedCommandCaps[cap] = true
            return Before.AddCommandCap(self, cap)
        end,
        RemoveCommandCap = function(self, cap)
            self.ReforgedCommandCaps = self.ReforgedCommandCaps or {}
            self.ReforgedCommandCaps[cap] = false
            return Before.RemoveCommandCap(self, cap)
        end,
        RestoreCommandCaps = function(self)
            self.ReforgedCommandCaps = nil
            return Before.RestoreCommandCaps(self)
        end,
        ReforgedHasCommandCap = function(self, cap)
            local own = self.ReforgedCommandCaps and self.ReforgedCommandCaps[cap]
            if own ~= nil then return own end
            return self:TestCommandCaps(cap) and true or false
        end,

        OnTeleportUnit = function(self, teleporter, location, orientation)
            if teleporter == self and not self:ReforgedHasCommandCap('RULEUCC_Teleport') then
                WARN('Reforged teleport: a teleport without the teleport order ignored (unit ' .. self:GetUnitId() .. ')')
                return
            end
            local x0, z0, x1, z1 = Playable()
            local x, z = location[1], location[3]
            if x < x0 + 1 or x > x1 - 1 or z < z0 + 1 or z > z1 - 1 then
                WARN('Reforged teleport: a teleport outside the playable area ignored (unit ' .. self:GetUnitId() .. ')')
                return
            end
            ClearDestination(self)
            self.ReforgedTeleporter = teleporter
            Before.OnTeleportUnit(self, teleporter, location, orientation)
            self.ReforgedTeleportThereThread = self:ForkThread(DestinationThread, location)
        end,

        OnFailedTeleport = function(self)
            ClearDestination(self)
            Before.OnFailedTeleport(self)
        end,

        -- (the teleport thread calls this when the charge is paid, just before the jump; the campaign's scripts call
        --  it too, outside any teleport: then it is only the effect)
        PlayTeleportOutEffects = function(self)
            ClearDestination(self)
            local ours = self.TeleportThread and self.UnitBeingTeleported == self and CurrentThread() == self.TeleportThread
            local capLost = self.ReforgedTeleporter == self and not self:ReforgedHasCommandCap('RULEUCC_Teleport')
            if ours and (not self:IsUnitState('Teleporting') or capLost) then
                -- no jump: the unit stays, mobile, with no orders; the thread ends here
                self:CleanupTeleportChargeEffects()
                self:StopUnitAmbientSound('TeleportLoop')
                self:SetWorkProgress(0.0)
                self:SetImmobile(false)
                self.UnitBeingTeleported = nil
                self.TeleportThread = nil
                IssueClearCommands({ self })
                KillThread(CurrentThread())
                WaitTicks(1)
                return
            end
            return Before.PlayTeleportOutEffects(self)
        end,

        -- (right after the jump)
        PlayTeleportInEffects = function(self)
            Before.PlayTeleportInEffects(self)
            if EntityCategoryContains(categories.UEF, self) then
                local pos = self:GetPosition()
                -- (the game's own way to push trees over: two light blows of the 'Force' kind)
                DamageArea(self, pos, 9, 1, 'Force', true)
                DamageArea(self, pos, 9, 1, 'Force', true)
                self:HideBone(0, true)
                self.ReforgedTeleportHidden = true
                self:ForkThread(function(unit)
                    WaitSeconds(0.3)
                    if unit.ReforgedTeleportHidden and not unit.Dead then
                        unit:ShowBone(0, true)
                        unit.ReforgedTeleportHidden = nil
                    end
                end)
            end
        end,

        OnKilled = function(self, instigator, type, overkillRatio)
            ClearDestination(self)
            if self.ReforgedTeleportHidden then
                self.ReforgedTeleportHidden = nil
                self:ShowBone(0, true)
            end
            Before.OnKilled(self, instigator, type, overkillRatio)
        end,
    }
end
