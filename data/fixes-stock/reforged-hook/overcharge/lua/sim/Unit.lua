-- [reforged-rules] (2026-12-11, builder bal) Automatic overcharge (clean-room F-sim-214), a Reforged hook (package
-- "overcharge": joined to the end of /lua/sim/Unit.lua only in a Reforged game, after the "balance" package's).
-- A commander's (or a support commander's) second overcharge weapon, AutoOverCharge (rules/11-added-weapons.lua), fires
-- on its own while the player has it on (the sim callback ReforgedAutoOvercharge, /lua/SimCallbacks.lua of this
-- package). Its class is the unit's own OverCharge class (the unit script's), so it disables the main gun while armed,
-- re-enables it after the shot and pauses both overcharge weapons for 1 / its rate of fire (5 s), as the manual one does.
-- While on, every 0.1 s the unit arms it when it can overcharge (not paused, the energy its EnergyRequired asks stored,
-- the manual overcharge not armed, not building, repairing, reclaiming, capturing, upgrading or enhancing) and an
-- enemy it may shoot is within its range; it disarms when that no longer holds (when the unit starts building, without
-- re-enabling the main gun the build switched off) or when it has not fired 3 s after arming. Off by default.
-- The state goes to the interface as Sync.ReforgedAutoOC[entity id] = true / false, to the unit's owner and allies
-- only while the game goes on (to everyone watching, in a replay and after the game).
do
    local UnitBeforeAutoOC = Unit

    local Busy = { 'Building', 'Repairing', 'Reclaiming', 'Capturing', 'Upgrading', 'Enhancing' }
    local ArmedFor = 30   -- beats an armed weapon may wait for its shot

    local AutoClasses = {}
    -- The automatic weapon's class, made from the unit's own overcharge class.
    local function AutoClassOf(base)
        local c = AutoClasses[base]
        if c then return c end
        c = Class(base) {
            OnWeaponFired = function(self)
                self.ReforgedArmed = nil
                self.ReforgedShots = (self.ReforgedShots or 0) + 1
                return base.OnWeaponFired(self)
            end,
        }
        AutoClasses[base] = c
        return c
    end

    local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end

    -- the upgrade a weapon needs (EnabledByEnhancement), if any, is installed (the original's own test)
    local function Allowed(unit, weapon)
        local need = weapon:GetBlueprint().EnabledByEnhancement
        if not need then return true end
        for _, v in SimUnitEnhancements[unit:GetEntityId()] or {} do
            if v == need then return true end
        end
        return false
    end

    -- an enemy the automatic weapon may shoot within its range
    local function EnemyInReach(unit, weapon)
        local radius = weapon.ReforgedRadius or weapon:GetBlueprint().MaxRadius or 0
        local pos = unit:GetPosition()
        local found = unit:GetAIBrain():GetUnitsAroundPoint(categories.ALLUNITS - categories.UNTARGETABLE, pos, radius, 'Enemy')
        for _, u in found or {} do
            if Alive(u) then
                local layer = u:GetCurrentLayer()
                if layer ~= 'Air' and layer ~= 'Sub' then return true end
            end
        end
        return false
    end

    -- What this client's interface may hear of (the score board's check, ReforgedSeenHere): while the game goes on,
    -- a player's interface hears of its own army's units and its allies' alone; a watcher, a replay and, once the game
    -- is over, every player hear of every unit's. GetFocusArmy is this client's own and no part of the game: the Sync
    -- table goes to this client's interface alone, so every client's simulation stays the same.
    local function SeenHere(army)
        local focus = GetFocusArmy()
        if focus == -1 or SessionIsReplay() or IsGameOver() then return true end
        return army == focus or IsAlly(focus, army)
    end

    local function SyncState(unit, on)
        if not SeenHere(unit:GetArmy()) then return end
        Sync.ReforgedAutoOC = Sync.ReforgedAutoOC or {}
        Sync.ReforgedAutoOC[unit:GetEntityId()] = on
    end

    Unit = Class(UnitBeforeAutoOC) {
        GetWeaponClass = function(self, label)
            if label == 'AutoOverCharge' then
                local base = self.Weapons and self.Weapons.OverCharge
                if base then return AutoClassOf(base) end
            end
            return UnitBeforeAutoOC.GetWeaponClass(self, label)
        end,

        -- Automatic overcharge on (true) or off: the callback's work.
        ReforgedSetAutoOvercharge = function(self, on)
            if self.Dead or self:BeenDestroyed() then return end
            local auto = self:GetWeaponByLabel('AutoOverCharge')
            if not auto then return end
            on = on and true or false
            if (self.ReforgedAutoOC or false) == on then return end
            self.ReforgedAutoOC = on
            SyncState(self, on)
            if on then
                if not self.ReforgedAutoOCThread then
                    self.ReforgedAutoOCThread = self:ForkThread(self.ReforgedAutoOCWatch)
                end
            else
                if self.ReforgedAutoOCThread then
                    KillThread(self.ReforgedAutoOCThread)
                    self.ReforgedAutoOCThread = nil
                end
                self:ReforgedAutoOCDisarm(auto)
            end
        end,

        ReforgedIsBusy = function(self)
            for _, s in ipairs(Busy) do
                if self:IsUnitState(s) then return true end
            end
            return false
        end,

        -- Disarms the automatic weapon: as after a shot, or, while the unit works, only the weapon and its aim.
        ReforgedAutoOCDisarm = function(self, auto)
            if not auto.ReforgedArmed then return end
            auto.ReforgedArmed = nil
            if self:ReforgedIsBusy() or (self.ReforgedManualOC and self.ReforgedManualOC.ReforgedOn) then
                auto:SetWeaponEnabled(false)
                if auto.AimControl then
                    auto.AimControl:SetEnabled(false)
                    auto.AimControl:SetPrecedence(0)
                end
            else
                auto:OnDisableWeapon()
            end
        end,

        ReforgedAutoOCWatch = function(self)
            local auto = self:GetWeaponByLabel('AutoOverCharge')
            local bp = auto:GetBlueprint()
            local need = bp.EnergyRequired or 0
            local brain = self:GetAIBrain()
            self.ReforgedManualOC = self:GetWeaponByLabel('OverCharge')
            while self.ReforgedAutoOC and not self.Dead do
                local manual = self.ReforgedManualOC
                local can = not self:IsOverchargePaused() and not self:ReforgedIsBusy()
                    and not (manual and manual.ReforgedOn)
                    and brain:GetEconomyStored('ENERGY') >= need
                if auto.ReforgedArmed then
                    if not can or GetGameTick() - auto.ReforgedArmed > ArmedFor or not EnemyInReach(self, auto) then
                        self:ReforgedAutoOCDisarm(auto)
                    end
                elseif can and Allowed(self, auto) and EnemyInReach(self, auto) then
                    auto.ReforgedArmed = GetGameTick()
                    auto:OnEnableWeapon()
                end
                WaitTicks(1)
            end
            self.ReforgedAutoOCThread = nil
        end,

        OnKilled = function(self, instigator, type, overkillRatio)
            if self.ReforgedAutoOC then
                self.ReforgedAutoOC = false
                SyncState(self, false)
            end
            return UnitBeforeAutoOC.OnKilled(self, instigator, type, overkillRatio)
        end,
    }
end
