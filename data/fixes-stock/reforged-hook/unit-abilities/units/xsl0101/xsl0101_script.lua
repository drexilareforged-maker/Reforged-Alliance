-- [reforged-rules] (2026-12-11, builder fact) F-sim-386 the Selen's auto-cloak (clean-room sim.md group D), package
-- "unit-abilities": joined to the end of this unit's script in a Reforged game only. Its cloak button (the
-- blueprint's RULEUTC_CloakToggle, rules/51-unit-abilities.lua) is auto-cloak, and it starts off (the bit set).
-- With it on, a Selen that has stood still for the blueprint's StealthWaitTime, without firing and without an attack
-- order, cloaks: radar stealth and cloak on, its weapon off, its energy upkeep on, its vision and radar radius x 0.8.
-- Moving, firing, an attack order or turning the button off shows it again. Its intel calls carry their own reason
-- ('auto-cloak', F-sim-331), so other scripts' calls do not cloak it.
do
    local Base = TypeClass
    local Walker = import('/lua/seraphimunits.lua').SWalkingLandUnit
    local CloakBit = 8      -- RULEUTC_CloakToggle
    local Shrink = 0.8

    local function SetWeapons(self, on)
        for i = 1, self:GetWeaponCount() do
            local label = self:GetWeapon(i):GetBlueprint().Label
            if label and label ~= 'DeathWeapon' then self:SetWeaponEnabledByLabel(label, on) end
        end
    end

    local function Cloak(self)
        if self.Cloaked then return end
        self.Cloaked = true
        self:EnableUnitIntel('RadarStealth', 'auto-cloak')
        self:EnableUnitIntel('Cloak', 'auto-cloak')
        SetWeapons(self, false)
        self:SetMaintenanceConsumptionActive()
        self.ReforgedRadii = {}
        for _, kind in { 'Vision', 'Radar' } do
            local r = self:GetIntelRadius(kind)
            if r and r > 0 then
                self.ReforgedRadii[kind] = r
                self:SetIntelRadius(kind, r * Shrink)
            end
        end
    end

    local function Show(self)
        if not self.Cloaked then return end
        self.Cloaked = false
        self:DisableUnitIntel('RadarStealth', 'auto-cloak')
        self:DisableUnitIntel('Cloak', 'auto-cloak')
        SetWeapons(self, true)
        self:SetMaintenanceConsumptionInactive()
        for kind, r in self.ReforgedRadii or {} do self:SetIntelRadius(kind, r) end
        self.ReforgedRadii = nil
    end

    -- (stopped: no horizontal motion event yet, or the last one was 'Stopped')
    local function Stopped(self)
        return self.ReforgedHorz == nil or self.ReforgedHorz == 'Stopped'
    end

    TypeClass = Class(Base) {
        OnStopBeingBuilt = function(self, builder, layer)
            Walker.OnStopBeingBuilt(self, builder, layer)
            -- (the intel starts on; off until it cloaks)
            self:DisableUnitIntel('RadarStealth', 'auto-cloak')
            self:DisableUnitIntel('Cloak', 'auto-cloak')
            self.Cloaked = false
            self.ReforgedAutoCloak = false
            self:SetScriptBit('RULEUTC_CloakToggle', true)
            ChangeState(self, self.VisibleState)
        end,

        OnScriptBitSet = function(self, bit)
            if bit ~= CloakBit then return Base.OnScriptBitSet(self, bit) end
            self.ReforgedAutoCloak = false
            ChangeState(self, self.VisibleState)
            Show(self)
        end,

        OnScriptBitClear = function(self, bit)
            if bit ~= CloakBit then return Base.OnScriptBitClear(self, bit) end
            self.ReforgedAutoCloak = true
            if Stopped(self) and not self:IsUnitState('Attacking') then
                -- (through VisibleState, so the wait starts afresh even when the weapon left it in InvisState)
                ChangeState(self, self.VisibleState)
                ChangeState(self, self.InvisState)
            end
        end,

        InvisState = State() {
            Main = function(self)
                if not self.ReforgedAutoCloak then
                    ChangeState(self, self.VisibleState)
                    return
                end
                if not self.Cloaked then
                    local wait = self:GetBlueprint().Intel.StealthWaitTime
                    if wait then WaitSeconds(wait) end
                    if self:BeenDestroyed() or self:IsDead() then return end
                    if self:IsUnitState('Attacking') then
                        ChangeState(self, self.VisibleState)
                        return
                    end
                    Cloak(self)
                end
                -- an attack order shows it (its weapon is off, so nothing else would)
                while not self:BeenDestroyed() and not self:IsDead() and self.Cloaked do
                    if self:IsUnitState('Attacking') then
                        ChangeState(self, self.VisibleState)
                        return
                    end
                    WaitTicks(3)
                end
            end,

            OnMotionHorzEventChange = function(self, new, old)
                self.ReforgedHorz = new
                if new ~= 'Stopped' then
                    ChangeState(self, self.VisibleState)
                end
                Walker.OnMotionHorzEventChange(self, new, old)
            end,
        },

        VisibleState = State() {
            Main = function(self)
                Show(self)
            end,

            OnMotionHorzEventChange = function(self, new, old)
                self.ReforgedHorz = new
                if new == 'Stopped' and self.ReforgedAutoCloak then
                    ChangeState(self, self.InvisState)
                end
                Walker.OnMotionHorzEventChange(self, new, old)
            end,
        },
    }
end
