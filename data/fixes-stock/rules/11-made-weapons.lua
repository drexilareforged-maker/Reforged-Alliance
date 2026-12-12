-- [reforged-rules] (2026-12-11, builder bal) Weapons the Reforged balance adds to units of the game's own that have no
-- weapon to start from (the clean-room balance table's "weapon added" rows of a weapon whose place the table empties,
-- generated into balance/made_weapons.lua by tools/balance_gen.py). Run by the Reforged blueprint layer in a Reforged
-- game only, after 10-balance.lua and 11-added-weapons.lua and before the load-time rules (12-load-time.lua), which
-- then treat the weapons made here as every other.
-- Each weapon is made from the table's values and the parts the table leaves out, below: its bones on the unit's model,
-- its name and its sound. It goes at the end of the unit's list, so the weapons the engine and the scripts find first
-- stay the same. Today: the missile redirector (Label MissileRedirect, clean-room F-sim-362) of the Loyalist (url0303),
-- the Cybran cruiser (urs0202) and carrier (urs0303), on the bones of what it replaces (the Loyalist's redirect
-- sphere, the ships' Zapper), with no recoil; its script is the "missiles" Reforged hook package's. And the missile
-- guidance helper (Label GuidanceHelper) of the Aeon tech 2 transport (uaa0104) and the four tech 1 transports
-- (uaa0107, uea0107, ura0107, xsa0107): no damage, no shot, no turret, on the model's root bone; its script is the
-- game's own base weapon (no shot), so it only lets the transport take and hold an attack order on a target.
doscript '/lua/reforged/rules/balance/made_weapons.lua'

-- Label -> unit -> its parts: yaw, pitch and muzzle bones (none: no turret), the rack bone (bone 0, the root, when
-- none is named), a sound cue of the URSWeapon bank, and an aim precedence above the default 10 where the bones are a
-- removed weapon's (that weapon stays in the list, kept off, with its own aim controller on them: Reforged.Removed,
-- 10-balance.lua)
local Parts = {
    MissileRedirect = {
        url0303 = { yaw = 'Turret_Muzzle', pitch = 'Turret_Muzzle', muzzle = 'Turret_Muzzle', rack = 'Turret_Muzzle' },
        urs0202 = { yaw = 'zapper', pitch = 'zapper', muzzle = 'Zapper_Muzzle', rack = 'zapper', cue = 'URS0202_Anti_Missile',
                    precedence = 20 },
        urs0303 = { yaw = 'Zapper_Turret', pitch = 'Zapper_Turret', muzzle = 'Zapper_Muzzle', rack = 'Zapper_Turret',
                    cue = 'URS0303_Anti_Missile', precedence = 20 },
    },
    GuidanceHelper = { uaa0104 = {}, uaa0107 = {}, uea0107 = {}, ura0107 = {}, xsa0107 = {} },
}
local Names = { MissileRedirect = 'Missile Redirector', GuidanceHelper = 'Missile Guidance Helper' }

ReforgedBlueprintStep('made weapons', function(bps)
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
    local MakeSound = rawget(_G, 'Sound')

    local made, missing = 0, 0
    for _, a in ipairs(ReforgedMadeWeapons or {}) do
        local bp = bps.Unit[a.unit]
        local p = Parts[a.label] and Parts[a.label][a.unit]
        if bp and p then
            local w = {
                Label = a.label,
                DisplayName = Names[a.label] or a.label,
                RackBones = { { MuzzleBones = { p.muzzle or 0 }, RackBone = p.rack or 0 } },
                RackRecoilDistance = 0,
                TurretBoneYaw = p.yaw,
                TurretBonePitch = p.pitch,
                TurretBoneMuzzle = p.muzzle,
                AimControlPrecedence = p.precedence,
                Audio = {},
            }
            if p.cue then
                local s = { Bank = 'URSWeapon', Cue = p.cue, LodCutoff = 'Weapon_LodCutoff' }
                w.Audio.Fire = MakeSound and MakeSound(s) or s
            end
            for _, row in ipairs(a.rows) do
                if row[2] == 'del' then Del(w, row[1]) else Set(w, row[1], row[3]) end
            end
            bp.Weapon = bp.Weapon or {}
            table.insert(bp.Weapon, w)
            made = made + 1
        else
            missing = missing + 1
            LOG('Reforged made weapons: no ', tostring(a.unit), ' or no parts to make its ', tostring(a.label), ' from')
        end
    end
    LOG('Reforged made weapons: ', made, ' made, ', missing, ' not')
    ReforgedMadeWeapons = nil
end)
