-- [reforged-rules] (2026-12-11, builder bal) Weapons the Reforged balance adds to units of the game's own (the
-- clean-room balance table's "weapon added" rows, generated into balance/added_weapons.lua by tools/balance_gen.py).
-- Run by the Reforged blueprint layer in a Reforged game only, after 10-balance.lua and before the load-time rules
-- (12-load-time.lua), which then treat the added weapons as every other.
-- Each added weapon starts as a copy of one of the unit's own weapons (its bones, sounds and projectile), takes the
-- table's values and goes at the end of the unit's list, so the weapons the engine and the scripts find first stay
-- the same. Today: the commanders' automatic overcharge (Label AutoOverCharge, a copy of OverCharge that picks its own
-- targets: ManualFire off; its script is the "overcharge" Reforged hook package's).
doscript '/lua/reforged/rules/balance/added_weapons.lua'

ReforgedBlueprintStep('added weapons', function(bps)
    local function Copy(t)
        if type(t) ~= 'table' then return t end
        local c = {}
        for k, v in pairs(t) do c[k] = Copy(v) end
        return setmetatable(c, getmetatable(t))
    end
    local function Set(t, path, value)
        local from = 1
        while true do
            local dot = string.find(path, '.', from, true)
            if not dot then break end
            local key = string.sub(path, from, dot - 1)
            if type(t[key]) ~= 'table' then t[key] = {} end
            t = t[key]
            from = dot + 1
        end
        t[string.sub(path, from)] = Copy(value)
    end
    local function Del(t, path)
        local from = 1
        while true do
            local dot = string.find(path, '.', from, true)
            if not dot then break end
            t = t[string.sub(path, from, dot - 1)]
            if type(t) ~= 'table' then return end
            from = dot + 1
        end
        t[string.sub(path, from)] = nil
    end

    local made, missing = 0, 0
    for _, a in ipairs(ReforgedAddedWeapons or {}) do
        local bp = bps.Unit[a.unit]
        local source = nil
        for _, w in ipairs(bp and bp.Weapon or {}) do
            if w.Label == a.from then source = w break end
        end
        if source then
            local w = Copy(source)
            w.Label = a.label
            w.ManualFire = false
            for _, row in ipairs(a.rows) do
                if row[2] == 'del' then Del(w, row[1]) else Set(w, row[1], row[3]) end
            end
            table.insert(bp.Weapon, w)
            made = made + 1
        else
            missing = missing + 1
            LOG('Reforged added weapons: ', a.unit, ' has no weapon ', a.from, ' to make ', a.label, ' from')
        end
    end
    LOG('Reforged added weapons: ', made, ' made, ', missing, ' not')
    ReforgedAddedWeapons = nil
end)
