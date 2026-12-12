-- [supcom-fork] (2026-12-11, builder fact) Structures: the fire state they start in, and walls sharing their damage
-- (the clean-room notes F-sim-324, 330). A Reforged hook (package "structures": joined to the end of
-- /lua/sim/Unit.lua only in a Reforged game, after the packages before it in name order). Unit becomes a class of its
-- own made from the one it finds.
--   * F-sim-324: structures (factories too), experimentals and commanders start in fire state 2 (Ground Fire in the
--     order panel's help), set when they are made; the player may change it as before. A structure on it still fires
--     at enemies in range by itself. The engine gives a factory's fire state to every unit it makes, so the units of a
--     factory left on its start state start on Ground Fire as well (clarifications R-q4 Q17 a).
--   * F-sim-325: a structure with a weapon category (DIRECTFIRE, ANTIAIR, ANTINAVY, ARTILLERY, or ANTIMISSILE that is no
--     SILO; not the Aeon shield-disruptor tower uab4201) is turned, when it is made, to face a target: the map's
--     centre, or, unless it is tech 2, tech 3 or experimental artillery, the enemy unit within max(40, 1.1 x its
--     longest weapon range) of the highest surface threat that its army has on radar or has ever seen (anti-air
--     structures look at aircraft, the others at structures, land and naval units; a unit never seen counts 1). A
--     structure whose footprint is not square turns in steps of 180 degrees (its footprint on the map stays right);
--     square static artillery in steps of 90; the others to the target itself.
--   * F-sim-330: when a wall takes damage, each wall of the same army right beside it (a side, not a corner) takes
--     20 % of that damage, of the damage type ReforgedWallSpill (1.0 against every armour: a type the armour table
--     does not name), which spills no further. The instigator is the first damage's.
do
    local Before = Unit
    local FirstFire = nil
    local Spill = 'ReforgedWallSpill'

    -- F-sim-325: where a weapon structure turns to when it is made (nil: it is left as it is)
    local Armed, Artillery, AntiAir = nil, nil, nil
    local function FaceTarget(self)
        if not Armed then
            Armed = categories.STRUCTURE * (categories.DIRECTFIRE + categories.ANTIAIR + categories.ANTINAVY
                + categories.ARTILLERY + (categories.ANTIMISSILE - categories.SILO))
            Artillery = categories.ARTILLERY * (categories.TECH2 + categories.TECH3 + categories.EXPERIMENTAL)
            AntiAir = categories.ANTIAIR
        end
        if not EntityCategoryContains(Armed, self) or self:GetUnitId() == 'uab4201' then return nil end
        local bp = self:GetBlueprint()
        local pos = self:GetPosition()
        local w, h = GetMapSize()
        local tx, tz = w / 2, h / 2
        if not EntityCategoryContains(Artillery, self) then
            local range = 0
            for _, wp in bp.Weapon or {} do
                if type(wp.MaxRadius) == 'number' and wp.MaxRadius > range then range = wp.MaxRadius end
            end
            local want = categories.STRUCTURE + categories.LAND + categories.NAVAL
            if EntityCategoryContains(AntiAir, self) then want = categories.AIR end
            local army = self:GetArmy()
            local best, bestThreat = nil, nil
            local units = self:GetAIBrain():GetUnitsAroundPoint(want, pos, math.max(40, 1.1 * range), 'Enemy') or {}
            for _, u in units do
                if not u.Dead and not u:BeenDestroyed() then
                    local blip = u:GetBlip(army)
                    if blip and (blip:IsOnRadar(army) or blip:IsSeenEver(army)) then
                        local threat = 1
                        if blip:IsSeenEver(army) then
                            threat = (u:GetBlueprint().Defense or {}).SurfaceThreatLevel or 0
                        end
                        if not bestThreat or threat > bestThreat then
                            best, bestThreat = u, threat
                        end
                    end
                end
            end
            if best then
                local p = best:GetPosition()
                tx, tz = p[1], p[3]
            end
        end
        local dx, dz = tx - pos[1], tz - pos[3]
        if math.abs(dx) < 0.01 and math.abs(dz) < 0.01 then return nil end
        local a = math.atan2(dx, dz)
        local fp = bp.Footprint or {}
        local step = nil
        if (fp.SizeX or 1) ~= (fp.SizeZ or 1) then
            step = math.pi
        elseif EntityCategoryContains(categories.ARTILLERY, self) then
            step = math.pi / 2
        end
        if step then a = math.floor(a / step + 0.5) * step end
        return a
    end

    -- the walls of the same army right beside a wall
    local function Beside(self)
        local fp = self:GetBlueprint().Footprint or {}
        local size = math.max(1, fp.SizeX or 1, fp.SizeZ or 1)
        local out = {}
        local army = self:GetArmy()
        local units = self:GetAIBrain():GetUnitsAroundPoint(categories.WALL, self:GetPosition(), 1.2 * size, 'Ally') or {}
        for _, u in units do
            if u ~= self and not u.Dead and not u:BeenDestroyed() and u:GetArmy() == army then
                table.insert(out, u)
            end
        end
        return out
    end

    Unit = Class(Before) {
        OnCreate = function(self)
            local r = Before.OnCreate(self)
            if not FirstFire then
                FirstFire = categories.STRUCTURE + categories.EXPERIMENTAL + categories.COMMAND
            end
            if EntityCategoryContains(FirstFire, self) then self:SetFireState(2) end
            local a = FaceTarget(self)
            if a then self:SetOrientation(OrientFromDir(Vector(math.sin(a), 0, math.cos(a))), true) end
            return r
        end,

        DoTakeDamage = function(self, instigator, amount, vector, damageType)
            local spill = nil
            if damageType ~= Spill and amount > 0 and EntityCategoryContains(categories.WALL, self) then
                spill = Beside(self)
            end
            local r = Before.DoTakeDamage(self, instigator, amount, vector, damageType)
            if spill then
                local source = instigator
                if not source or source:BeenDestroyed() then source = self end
                for _, u in spill do
                    if not u.Dead and not u:BeenDestroyed() then
                        Damage(source, u:GetPosition(), u, 0.2 * amount, Spill)
                    end
                end
            end
            return r
        end,
    }
end
