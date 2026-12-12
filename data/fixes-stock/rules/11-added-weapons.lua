-- [reforged-rules] (2026-12-11, builder bal) Weapons the Reforged balance adds to units of the game's own (the
-- clean-room balance table's "weapon added" rows, generated into balance/added_weapons.lua by tools/balance_gen.py).
-- Run by the Reforged blueprint layer in a Reforged game only, after 10-balance.lua and before the load-time rules
-- (12-load-time.lua), which then treat the added weapons as every other.
-- Each added weapon starts as a copy of one of the unit's own weapons (its bones, sounds and projectile), takes the
-- table's values and goes at the end of the unit's list, so the weapons the engine and the scripts find first stay
-- the same. Today: the commanders' automatic overcharge (Label AutoOverCharge, a copy of OverCharge that picks its own
-- targets: ManualFire off; its script is the "overcharge" Reforged hook package's), and the second anti-torpedo
-- launchers of the Exodus (uas0201), the Tempest (uas0401) and the Vesper (xas0204) and the tactical missile defence of
-- the Aeon and Seraphim carriers (uas0303, xss0303): an entry may name the unit whose weapon it starts from
-- (fromunit: the same faction's cruiser's) and its parts on this unit's model (parts: the muzzle bone, the rack bone,
-- the turret bones and an aim precedence), which the copy takes in place of the source's.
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
        local from = a.fromunit and bps.Unit[a.fromunit] or bp
        for _, w in ipairs(from and from.Weapon or {}) do
            if w.Label == a.from then source = w break end
        end
        if source and bp then
            local w = Copy(source)
            w.Label = a.label
            w.ManualFire = false
            for _, row in ipairs(a.rows) do
                if row[2] == 'del' then Del(w, row[1]) else Set(w, row[1], row[3]) end
            end
            local p = a.parts
            if p then
                if p.muzzle then
                    w.RackBones = { { MuzzleBones = { p.muzzle }, RackBone = p.rack or p.muzzle } }
                end
                w.TurretBoneYaw, w.TurretBonePitch, w.TurretBoneMuzzle = p.yaw, p.pitch, p.tmuzzle
                if p.precedence then w.AimControlPrecedence = p.precedence end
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
