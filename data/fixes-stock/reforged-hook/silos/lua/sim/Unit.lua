-- [supcom-fork] (2026-12-11, builder fact) A missile silo's build follows its adjacency bonus at once (the clean-room
-- notes F-sim-327, its silo part; the running part, a mass extractor's or fabricator's bonus only while it works, is in
-- the "fixes" package). A Reforged hook (package "silos": joined to the end of /lua/sim/Unit.lua only in a Reforged
-- game, after the packages before it in name order). Unit becomes a class of its own made from the one it finds.
--   * The engine reads a missile's costs once, when its build starts (the silo's energy and mass build bonus included),
--     so a bonus gained or lost in mid-build changed nothing until the next missile.
--   * Here, when a silo's energy or mass build bonus changes while it builds a missile that is less than 99 % done
--     (a neighbour finished, lost, switched on or off), the build is stopped and given again at once: a strategic
--     missile when the missile in work is one (its weapon's NukeWeapon; the silo's STRATEGIC category when unknown),
--     a tactical one otherwise, on gain and on loss alike. The beats already built are kept and auto mode is put back,
--     so the new cost applies from the next beats on.
--   * Missiles queued behind the one in work are not given again (the engine's stop clears its list, and the sim
--     cannot read its length).
do
    local Before = Unit

    local function Mods(self)
        return self:GetEnergyBuildAdjMod() or 1, self:GetMassBuildAdjMod() or 1
    end

    -- the beats a missile of the weapon's projectile takes at the silo's build rate (as the engine reckons them)
    local function Beats(self, weapon)
        local bp = weapon and weapon.GetProjectileBlueprint and weapon:GetProjectileBlueprint()
        local time = bp and bp.Economy and bp.Economy.BuildTime or 0
        local rate = math.max(0.1, self:GetEconomyBuildRate() or 1)
        return time * 10 / rate
    end

    local function Restart(self)
        local w = self.ReforgedSiloWork
        if not w or self.ReforgedSiloRestarting then return end
        local done = self:GetWorkProgress() or 0
        if done >= 0.99 then return end
        local nuke = w.nuke
        local beats = math.floor(done * w.beats + 0.5)
        local auto = self.ReforgedAutoMode == true
        self.ReforgedSiloRestarting = true
        self.ReforgedSiloWork = nil
        self:StopSiloBuild()
        -- (with a third argument the engine sets the beats done of the missile to come, of either kind)
        self:GiveNukeSiloAmmo(beats, true)
        if nuke then
            IssueSiloBuildNuke({ self })
        else
            IssueSiloBuildTactical({ self })
        end
        if auto then self:SetAutoMode(true) end
        self.ReforgedSiloRestarting = nil
    end

    Unit = Class(Before) {
        OnAutoModeOn = function(self)
            self.ReforgedAutoMode = true
            if Before.OnAutoModeOn then return Before.OnAutoModeOn(self) end
        end,

        OnAutoModeOff = function(self)
            self.ReforgedAutoMode = false
            if Before.OnAutoModeOff then return Before.OnAutoModeOff(self) end
        end,

        OnSiloBuildStart = function(self, weapon)
            local r = Before.OnSiloBuildStart(self, weapon)
            local nuke
            local wbp = weapon and weapon.GetBlueprint and weapon:GetBlueprint()
            if wbp then
                nuke = wbp.NukeWeapon == true
            else
                nuke = EntityCategoryContains(categories.STRATEGIC, self)
            end
            local e, m = Mods(self)
            self.ReforgedSiloWork = { e = e, m = m, nuke = nuke, beats = Beats(self, weapon) }
            return r
        end,

        OnSiloBuildEnd = function(self, weapon)
            self.ReforgedSiloWork = nil
            return Before.OnSiloBuildEnd(self, weapon)
        end,

        -- (the buff code calls this after it sets the energy or mass build bonus)
        UpdateConsumptionValues = function(self)
            local r = Before.UpdateConsumptionValues(self)
            local w = self.ReforgedSiloWork
            if w and not self.Dead and not self:BeenDestroyed() and self:IsUnitState('SiloBuildingAmmo') then
                local e, m = Mods(self)
                if math.abs(e - w.e) > 1e-6 or math.abs(m - w.m) > 1e-6 then Restart(self) end
            end
            return r
        end,
    }
end
