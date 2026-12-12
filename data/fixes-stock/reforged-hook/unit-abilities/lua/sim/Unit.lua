-- [reforged-rules] (2026-12-11, builder fact) Unit abilities (clean-room sim.md group D), package "unit-abilities":
-- joined to the end of /lua/sim/Unit.lua in a Reforged game only. Helpers the package's unit-script hooks
-- (units/<id>/<id>_script.lua) call; nothing of the Unit class is changed here.

-- F-sim-389: an intel button (RULEUTC_CloakToggle, _StealthToggle, _JammingToggle) starts off for a human player's
-- unit and on for an AI's. Both go through the unit's own toggle code (OnScriptBitSet / OnScriptBitClear), so the
-- intel, its energy upkeep and the button agree; a unit without that button is left as it is.
function ReforgedIntelToggleStart(unit, toggle)
    if not unit:TestToggleCaps(toggle) then return end
    local brain = unit:GetAIBrain()
    local off = brain and brain.BrainType == 'Human' or false
    -- (set or cleared only when it differs: the unit's own script may have set it already. An AI's unit whose bit
    --  is clear already gets the energy upkeep the clear would have turned on, as the toggle's own clear does.)
    if unit:GetScriptBit(toggle) ~= off then
        unit:SetScriptBit(toggle, off)
    elseif not off then
        unit:SetMaintenanceConsumptionActive()
    end
    unit:RequestRefreshUI()
end

-- F-sim-390: a unit whose anti-air weapon and ground weapon turn one turret. The ground weapon has the turret
-- (the anti-air weapon looks for targets but does not aim) until the anti-air weapon gets an air target: then the
-- ground weapon is off and the anti-air weapon aims, from where the ground weapon had the turret. When the anti-air
-- weapon loses its target, the ground weapon has the turret back.
function ReforgedSharedTurretStart(unit, aa, ground)
    unit.ReforgedSharedTurret = { aa = aa, ground = ground }
    unit.ReforgedAirFirst = true
    ReforgedSharedTurretAir(unit, false)
end

function ReforgedSharedTurretAir(unit, air)
    local spec = unit.ReforgedSharedTurret
    if not spec or unit:BeenDestroyed() or unit:IsDead() or (unit.ReforgedAirFirst or false) == air then return end
    local a, g = unit:GetWeaponByLabel(spec.aa), unit:GetWeaponByLabel(spec.ground)
    if not (a and g) then return end
    unit.ReforgedAirFirst = air
    local am, gm = a:GetAimManipulator(), g:GetAimManipulator()
    if air then
        unit:SetWeaponEnabledByLabel(spec.ground, false)
        a:AimManipulatorSetEnabled(true)
        if am and gm then am:SetHeadingPitch(gm:GetHeadingPitch()) end
    else
        a:AimManipulatorSetEnabled(false)
        unit:SetWeaponEnabledByLabel(spec.ground, true)
        if am and gm then gm:SetHeadingPitch(am:GetHeadingPitch()) end
    end
end

-- The anti-air weapon class of such a unit: its target events hand the turret over. (The default weapon answers
-- OnGotTarget in its idle and packing states and OnLostTarget at class level and in its firing state, so those are
-- the places; each calls the weapon's own code as well.)
function ReforgedSharedTurretAA(WeaponClass)
    local function Got(state)
        return function(self)
            ReforgedSharedTurretAir(self.unit, true)
            local f = state and state.OnGotTarget
            if f then f(self) end
        end
    end
    local function Lost(state)
        return function(self)
            local f = state and state.OnLostTarget
            if f then f(self) end
            ReforgedSharedTurretAir(self.unit, false)
        end
    end
    return Class(WeaponClass) {
        OnGotTarget = Got(WeaponClass),
        OnLostTarget = Lost(WeaponClass),
        IdleState = State(WeaponClass.IdleState) { OnGotTarget = Got(WeaponClass.IdleState) },
        WeaponPackingState = State(WeaponClass.WeaponPackingState) { OnGotTarget = Got(WeaponClass.WeaponPackingState) },
        RackSalvoFiringState = State(WeaponClass.RackSalvoFiringState) {
            OnLostTarget = Lost(WeaponClass.RackSalvoFiringState),
        },
    }
end

-- F-sim-385: a stun on death. Every unit within a sphere of `radius` around the unit (3D) that is not of its own army
-- nor of an allied one (enemies and neutral armies), of category `allow` but not `deny`, and not flying at that
-- moment, is stunned for `seconds`. The units are those the map's grid holds there, whatever the army sees.
function ReforgedDeathStun(unit, radius, seconds, allow, deny)
    local pos = unit:GetPosition()
    local army = unit:GetArmy()
    local found = GetUnitsInRect(pos[1] - radius, pos[3] - radius, pos[1] + radius, pos[3] + radius) or {}
    local r2 = radius * radius
    local cat = deny and (allow - deny) or allow
    for _, u in found do
        if u ~= unit and not u:BeenDestroyed() and not u:IsDead() and not IsAlly(army, u:GetArmy())
            and EntityCategoryContains(cat, u) and u:GetCurrentLayer() ~= 'Air' then
            local p = u:GetPosition()
            local dx, dy, dz = p[1] - pos[1], p[2] - pos[2], p[3] - pos[3]
            if dx * dx + dy * dy + dz * dz <= r2 then u:SetStunned(seconds) end
        end
    end
end

-- F-sim-385: a suicide weapon armed only while the unit is in one of `states` (unit states: 'Attacking',
-- 'Patrolling', ...), checked every `ticks` ticks; off otherwise, so walking past enemies sets nothing off.
-- `whileArmed(unit, armed)`, when given, is called whenever the state changes.
function ReforgedSuicideArming(unit, label, states, ticks, whileArmed)
    unit:SetWeaponEnabledByLabel(label, false)
    unit.ReforgedArmed = false
    unit:ForkThread(function(self)
        while not self:BeenDestroyed() and not self:IsDead() do
            local on = false
            for _, s in states do
                if self:IsUnitState(s) then
                    on = true
                    break
                end
            end
            if on ~= self.ReforgedArmed then
                self.ReforgedArmed = on
                self:SetWeaponEnabledByLabel(label, on)
                if whileArmed then whileArmed(self, on) end
            end
            WaitTicks(ticks)
        end
    end)
end
