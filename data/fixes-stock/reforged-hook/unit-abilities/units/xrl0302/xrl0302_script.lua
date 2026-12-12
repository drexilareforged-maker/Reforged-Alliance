-- [reforged-rules] (2026-12-11, builder fact) F-sim-385 the Fire Beetle (clean-room sim.md group D), package
-- "unit-abilities": joined to the end of this unit's script in a Reforged game only.
--   * One blast, whatever happens: the suicide weapon only kills the unit, and the blast is its death weapon's (the
--     blueprint's DeathWeapon, rules/51-unit-abilities.lua: 1100 EMP in radius 6.5, not friendly), whether it
--     detonates, is killed or is set off with the Detonate button.
--   * Armed only while attacking, patrolling, being captured or being reclaimed (checked every 6 ticks), so walking
--     past enemies sets nothing off and an enemy trying to capture or reclaim it does. On an attack order it keeps
--     full speed through its goal.
--   * Detonate: the button in the production toggle's place sets it off at once.
--   * On death (not while being built): trees knocked over twice in the blast's radius (not while it still falls
--     after a transport drop), 5 burning pieces thrown, a 2 s stun on mobile enemies within 7 (not experimentals,
--     walls or commanders, not flying ones), and it is removed with no wreck (rules: no Wreckage).
do
    local Base = TypeClass
    local Parent = import('/lua/cybranunits.lua').CWalkingLandUnit
    local UnitModule = import('/lua/sim/Unit.lua')
    local DetonateBit = 4       -- RULEUTC_ProductionToggle
    local Armed = { 'Attacking', 'Patrolling', 'BeingCaptured', 'BeingReclaimed' }

    local Weapons = {}
    for label, class in Base.Weapons do Weapons[label] = class end
    Weapons.Suicide = Class(Base.Weapons.Suicide) {
        OnFire = function(self)
            if self.unit:IsBeingBuilt() then return end
            self.unit:Kill()
        end,
    }

    -- the trees (and other props) within radius knocked over, as a 'Force' blow from the centre outwards; units are
    -- left alone (an area 'Force' blow would take 1 health from every unit, allies included)
    local function KnockProps(self, pos, radius)
        local x, z = pos[1], pos[3]
        for _, e in GetReclaimablesInRect(x - radius, z - radius, x + radius, z + radius) or {} do
            if IsProp(e) and not e:BeenDestroyed() and e.OnDamage then
                local p = e:GetPosition()
                local dx, dz = p[1] - x, p[3] - z
                local d = math.sqrt(dx * dx + dz * dz)
                if d <= radius then
                    if d > 0.01 then dx, dz = dx / d, dz / d else dx, dz = 1, 0 end
                    e:OnDamage(self, 1, { dx, 0, dz }, 'Force')
                end
            end
        end
    end

    -- full speed through the goal while attacking
    local function SpeedThrough(self, armed)
        local nav = self:GetNavigator()
        if nav then nav:SetSpeedThroughGoal(armed and self:IsUnitState('Attacking') or false) end
    end

    TypeClass = Class(Base) {
        Weapons = Weapons,

        OnStopBeingBuilt = function(self, builder, layer)
            Base.OnStopBeingBuilt(self, builder, layer)
            UnitModule.ReforgedSuicideArming(self, 'Suicide', Armed, 6, SpeedThrough)
        end,

        OnScriptBitSet = function(self, bit)
            if bit ~= DetonateBit then return Base.OnScriptBitSet(self, bit) end
            if not self:IsBeingBuilt() and not self:IsDead() then self:Kill() end
        end,

        OnScriptBitClear = function(self, bit)
            if bit ~= DetonateBit then return Base.OnScriptBitClear(self, bit) end
        end,

        OnKilled = function(self, instigator, kind, overkillRatio)
            local built = not self:IsBeingBuilt()
            local pos = self:GetPosition()
            local falling = self:GetCurrentLayer() == 'Air'
            Base.OnKilled(self, instigator, kind, overkillRatio)
            if not built then return end
            local radius = 6.5
            for _, w in self:GetBlueprint().Weapon or {} do
                if w.Label == 'DeathWeapon' then radius = w.DamageRadius or radius end
            end
            if not falling then
                KnockProps(self, pos, radius)
                KnockProps(self, pos, radius)
            end
            for i = 1, 5 do
                local n = math.mod(i - 1, 4) + 1
                local a = (i + Random()) * 1.2566
                local speed = 4 + 4 * Random()
                self:CreateProjectile('/effects/entities/DebrisMisc0' .. n .. '/DebrisMisc0' .. n .. '_proj.bp',
                    0, 0.5, 0, math.cos(a) * speed, 4.5 + 2 * Random(), math.sin(a) * speed)
            end
            UnitModule.ReforgedDeathStun(self, 7, 2, categories.MOBILE,
                categories.EXPERIMENTAL + categories.WALL + categories.COMMAND)
            self:Destroy()
        end,
    }
end
