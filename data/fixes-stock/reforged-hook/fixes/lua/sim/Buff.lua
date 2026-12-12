-- [fixes] (2026-12-11, builder bugs2, fifth shift; clean-room sim.md F-sim-575) Reforged games only (a Reforged hook,
-- package "fixes": joined to the end of /lua/sim/Buff.lua). A buff that changes a unit's omni radius started from the
-- unit's radar radius, so a unit with a large radar and a small omni sensor got the radar's reach as omni (and one
-- with no radar lost its omni). Here the omni radius such a buff gives starts from the unit's own omni radius
-- (blueprint Intel.OmniRadius); every other part of the buff is worked out as before. The module's function that
-- applies a buff's effects to a unit is wrapped in this module's own table, by its name.
do
    local module = getfenv(1)
    local name = 'Buff' .. 'AffectUnit'
    local Before = module[name]

    module[name] = function(unit, buffName, instigator, afterRemove)
        Before(unit, buffName, instigator, afterRemove)
        local def = Buffs[buffName]
        if not (def and def.Affects and def.Affects.OmniRadius) then return end
        if unit.Dead or unit:BeenDestroyed() then return end
        local intel = unit:GetBlueprint().Intel or {}
        local wrong = BuffCalculate(unit, buffName, 'OmniRadius', intel.RadarRadius or 0)
        local right = BuffCalculate(unit, buffName, 'OmniRadius', intel.OmniRadius or 0)
        if right == wrong then return end
        if right > 0 then
            unit:SetIntelRadius('Omni', right)
            if wrong <= 0 then unit:EnableIntel('Omni') end
        else
            unit:DisableIntel('Omni')
        end
    end
end

-- [fixes] (2026-12-11, builder bugs2, seventh shift; clean-room sim.md F-sim-717) A buff's MaxHealth effect: the new
-- maximum was cut to a whole number downward (or not at all), a raised maximum added the difference to health but a
-- lowered one only cut health to it, and a "do not fill" effect (DoNoFill) never brought health down, so units sat
-- above their maximum once such a buff ended. Here the new maximum is rounded to the nearest whole number; without the
-- flag the missing health stays what it was (new health = new maximum - the old missing amount, at most the maximum,
-- at least 1); with it only the maximum changes, except that health above the new maximum comes down to it. While a
-- buff is being applied (an old copy taken off and the new one put on: a regeneration field's refresh, a veterancy
-- step) that cut waits until the new copy is on, so health does not dip.
do
    local module = getfenv(1)
    local affect = 'Buff' .. 'AffectUnit'
    local apply = 'Apply' .. 'Buff'
    local AffectBefore = module[affect]
    local ApplyBefore = module[apply]
    local applying = 0

    local function Cut(unit)
        if unit.Dead or unit:BeenDestroyed() then return end
        local max = unit:GetMaxHealth()
        if unit:GetHealth() > max then unit:SetHealth(unit, max) end
    end

    module[affect] = function(unit, buffName, instigator, afterRemove)
        local def = Buffs[buffName]
        local vals = def and def.Affects and def.Affects.MaxHealth
        if not vals or unit.Dead or unit:BeenDestroyed() then
            return AffectBefore(unit, buffName, instigator, afterRemove)
        end
        local oldMax, oldHealth = unit:GetMaxHealth(), unit:GetHealth()
        AffectBefore(unit, buffName, instigator, afterRemove)
        if unit.Dead or unit:BeenDestroyed() then return end
        local max = math.floor(unit:GetMaxHealth() + 0.5)
        if max < 1 then max = 1 end
        if max ~= unit:GetMaxHealth() then unit:SetMaxHealth(max) end
        if not vals.DoNoFill then
            local h = math.min(max, max - (oldMax - oldHealth))
            if h < 1 then h = 1 end
            unit:SetHealth(unit, h)
        elseif applying == 0 then
            Cut(unit)
        end
    end

    module[apply] = function(unit, buffName, instigator)
        applying = applying + 1
        local ok, err = pcall(ApplyBefore, unit, buffName, instigator)
        applying = applying - 1
        if unit and unit.GetMaxHealth and not unit:BeenDestroyed() then Cut(unit) end
        if not ok then error(err, 0) end
    end
end
