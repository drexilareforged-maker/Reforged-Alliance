-- [ui3] Weapon and armour detail in the build menu's tooltip (ours, 2026-12-12; Q3-ui3, ui.md F-ui-074). The large tooltip of a unit in
-- the build menu (the game's /lua/ui/game/unitviewDetail.lua View) gets a second box over it with:
--   * for a builder, the orders it gives (build, repair, reclaim, capture);
--   * the armour: its type and each damage type it takes other than in full, in per cent (the game's armordefinition);
--   * the weapons, the ones the unit has ("Weapons"), the ones an upgrade gives ("From upgrades") and the death weapons
--     ("On death"); a line each, equal weapons counted ("x2"): name, category, "manual fire", then damage, splash, range
--     (minimum to maximum), the time between shots and the damage a second; a nuke its inner and outer damage and radius,
--     a charged weapon its energy cost, a missile launcher the missile's mass, energy and build time;
--   * the sums of the damage a second by class (direct fire, indirect fire, anti-navy, anti-air) when the unit has more
--     than one weapon and the sum is above zero.
-- The damage a second follows the tooltip rules: the damage of a shot is its damage plus its damage to shields; a beam (life
-- above 0) hits once and again for every collision delay (plus one tick) it lives; any other weapon its damage over time's
-- pulses, plus the initial damage (the balance's own field when set, else the blueprint's), times the fragments of its shell
-- and of the shells they become. The cycle is folded as the game's tooltip does (see Fold: per stage the longer of the
-- rate-of-fire cooldown and the stage's own length, a tenth more when the own length reaches the cooldown, all in tenths
-- of a second). Manual fire, kamikaze and defence weapons and nukes show no damage a
-- second (a nuke its inner and outer damage), death weapons are listed apart. The sums count a weapon of one name as many
-- times as it occurs. Read from the blueprints; nothing in the
-- simulation changes. Only with the Options' "Show Weapon Detail In The Build Menu" on (the default), the tooltip's own
-- information setting on Full, and in a Reforged game.
local Group = import('/lua/maui/group.lua').Group
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
local UIUtil = import('/lua/ui/uiutil.lua')
local Prefs = import('/lua/user/prefs.lua')

local WIDTH = 330

-- for the tests: what the box says now { shown, lines = { text ... } }
State = { shown = false, lines = {} }

local box = false
local texts = {}

local function Vanilla()
    local ok, v = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return not ok or v
end

function Enabled()
    if Vanilla() then return false end
    local v = Prefs.GetOption('reforged_weapon_detail')
    return not (v == 0 or v == false)
end

local function Number(x, digits)
    if not x then return '0' end
    local s = string.format('%.' .. (digits or 0) .. 'f', x)
    if digits and digits > 0 then s = string.gsub(s, '0+$', '') s = string.gsub(s, '%.$', '') end
    return s
end

-- the damage types a unit's armour takes other than in full: { { name, per cent } ... }
function ArmourTable(armour)
    local out = {}
    local ok, defs = pcall(function() return import('/lua/armordefinition.lua').armordefinition end)
    if not ok or type(defs) ~= 'table' then return out end
    for _, def in defs do
        if def[1] == armour then
            for i = 2, table.getn(def) do
                local _, _, name, mult = string.find(def[i], '^(%S+)%s+(%S+)$')
                mult = tonumber(mult)
                if name and mult and name ~= 'Normal' and math.abs(mult - 1) > 0.0001 then
                    table.insert(out, { name = name, percent = mult * 100 })
                end
            end
        end
    end
    return out
end

local function Ticks(seconds) return math.floor((seconds or 0) * 10 + 0.5) end

-- a time in seconds as whole tenths of a second, a time above 0 at least one tenth
local function TenthsOf(seconds)
    local t = Ticks(seconds)
    if (seconds or 0) > 0 and t < 1 then t = 1 end
    return t
end

-- The firing cycle, as the game's tooltip folds it (all times in whole tenths of a second). Each stage of the cycle takes
-- the longer of the rate-of-fire cooldown C and its own length S (muzzles x the muzzle delay, plus the charge time), and
-- one tenth more when its own length reaches the cooldown; the reload time is in the last stage's own length. The racks of
-- a weapon that fires them together are one stage, any other weapon's racks a stage each. Returns the projectiles of a
-- cycle P, the cycle's length T in tenths, and whether the tooltip shows a steady rate (every rack one muzzle, no reload).
-- A weapon with no rack list (a teleport) gives P = 0.
local function Fold(w)
    local racks = w.RackBones
    if type(racks) ~= 'table' or table.getn(racks) < 1 then return 0, 0, false end
    local rate = w.RateOfFire or 1
    if rate <= 0 then return 0, 0, false end
    local cooldown = math.max(1, Ticks(1 / rate))
    local charge = TenthsOf(w.RackSalvoChargeTime)
    local reload = TenthsOf(w.RackSalvoReloadTime)
    local delay = TenthsOf(w.MuzzleSalvoDelay) + TenthsOf(w.MuzzleChargeDelay)
    local size = math.max(1, math.floor(w.MuzzleSalvoSize or 1))
    local shots, steady, own = 0, true, {}
    for _, rack in racks do
        local muzzles = size
        if (w.MuzzleSalvoDelay or 0) == 0 and type(rack) == 'table' and type(rack.MuzzleBones) == 'table'
           and table.getn(rack.MuzzleBones) > 0 then
            muzzles = table.getn(rack.MuzzleBones)
        end
        shots = shots + muzzles
        if muzzles ~= 1 then steady = false end
        table.insert(own, muzzles * delay)
    end
    if w.RackFireTogether then
        local sum = 0
        for _, s in own do sum = sum + s end
        own = { sum }
    end
    local total = 0
    local last = table.getn(own)
    for i, s in own do
        local length = s + charge
        if i == last then length = length + reload end
        if cooldown <= length then total = total + length + 1 else total = total + cooldown end
    end
    return shots, total, steady and reload == 0
end

-- The projectiles of a cycle and the seconds of it
function Cycle(w)
    local shots, total = Fold(w)
    return shots, total / 10
end

-- What a weapon's line shows: the projectiles and the seconds between them; a weapon of one muzzle a rack with no reload
-- shows the steady rate (the cycle divided by the projectiles, one projectile)
local function Shown(w)
    local shots, total, steady = Fold(w)
    if steady and shots > 1 then return 1, total / shots / 10 end
    return shots, total / 10
end

local function ProjectileBp(id)
    if type(id) ~= 'string' or id == '' then return nil end
    return __blueprints[id] or __blueprints[string.lower(id)]
end

-- the shells a projectile becomes: its Fragments times its fragment shell's, and so on down the chain of fragment ids
local function FragmentFactor(w)
    local factor = 1
    local bp = ProjectileBp(w.ProjectileId)
    local depth = 0
    while bp and depth < 8 do
        local phys = bp.Physics or {}
        factor = factor * math.max(1, phys.Fragments or 1)
        bp = ProjectileBp(phys.FragmentId)
        depth = depth + 1
    end
    return factor
end

local function IsDeath(w)
    local label = string.lower(w.Label or '')
    local category = string.lower(w.WeaponCategory or '')
    local damageType = string.lower(w.DamageType or '')
    return string.sub(label, 1, 5) == 'death' or label == 'deathweapon' or damageType == 'deathexplosion'
        or category == 'death' or w.FireOnDeath == true
end

local function IsNuke(w)
    return w.NukeWeapon == true or (w.NukeInnerRingDamage or 0) > 0 or (w.NukeOuterRingDamage or 0) > 0
end

-- no damage a second: manual fire, kamikaze and defence weapons, nukes, death weapons; and ([unitdb] 2026-12-27) an overcharge that fires
-- by itself: its 15,000 a shot made the commanders' sum 3,100 instead of 100
local function NoDps(w)
    local category = string.lower(w.WeaponCategory or '')
    return w.ManualFire == true or w.OverChargeWeapon == true or category == 'kamikaze' or category == 'defense' or IsNuke(w) or IsDeath(w)
end

-- the damage one shot deals in all: its damage and its damage to shields; a beam (lifetime above 0) that many times over,
-- once and again for every collision delay it lives (no damage over time, initial damage or fragments); any other weapon its
-- damage over time's pulses, plus the initial damage (the balance's own field when set, else the blueprint's), times the
-- fragments of its shell and of the fragments' shells
local function PerShot(w)
    local d = (w.Damage or 0) + (w.DamageToShields or 0)
    local life = Ticks(w.BeamLifetime)
    if life > 0 then
        return d * (1 + math.floor(life / (Ticks(w.BeamCollisionDelay) + 1)))
    end
    local pulses = w.DoTPulses
    if not pulses or pulses < 1 then pulses = 1 end
    local initial = w.ReforgedInitialDamage
    if initial == nil then initial = w.InitialDamage end
    return (d * pulses + (initial or 0)) * FragmentFactor(w)
end

-- the damage a second of a weapon, in whole numbers; 0 for the weapons that show none
function Dps(w)
    if NoDps(w) then return 0 end
    local shots, total = Fold(w)
    if total <= 0 then return 0 end
    return math.floor(PerShot(w) * shots * 10 / total + 0.5)
end

local function ClassOf(w)
    local c = string.lower(w.WeaponCategory or '')
    if string.find(c, 'anti air', 1, true) then return 'Anti-air' end
    if string.find(c, 'anti navy', 1, true) then return 'Anti-navy' end
    if string.find(c, 'indirect', 1, true) or string.find(c, 'artillery', 1, true) or string.find(c, 'missile', 1, true)
       or string.find(c, 'bomb', 1, true) then return 'Indirect fire' end
    if string.find(c, 'direct', 1, true) and not w.IgnoreIfDisabled then return 'Direct fire' end
    return nil
end

local function NameOf(w)
    local n = w.DisplayName
    if type(n) == 'string' and n ~= '' then
        local loc = LOC(n)
        if loc and loc ~= '' then return loc end
    end
    return w.Label or 'Weapon'
end

-- one weapon's lines as { head, body, damage a second } ; the head and body are the same for equal weapons
local function Describe(w)
    local dps = Dps(w)
    local death = IsDeath(w)
    local head = NameOf(w)
    if w.WeaponCategory and not death then head = head .. ' (' .. LOC(w.WeaponCategory) .. ')' end
    if w.ManualFire then head = head .. ', manual fire' end
    local bits = {}
    if IsNuke(w) then
        table.insert(bits, 'damage ' .. Number(w.NukeInnerRingDamage) .. ' inner (radius ' .. Number(w.NukeInnerRingRadius, 1)
            .. '), ' .. Number(w.NukeOuterRingDamage) .. ' outer (radius ' .. Number(w.NukeOuterRingRadius, 1) .. ')')
    elseif (w.Damage or 0) > 0 then
        local shots = Shown(w)
        local d = 'damage ' .. Number(w.Damage, 1)
        if (w.DamageToShields or 0) > 0 then d = d .. ' (+' .. Number(w.DamageToShields, 1) .. ' to shields)' end
        if shots > 1 then d = d .. ' x' .. Number(shots) end
        if (w.DoTPulses or 0) > 1 then d = d .. ' over ' .. Number(w.DoTPulses) .. ' pulses' end
        local initial = w.ReforgedInitialDamage
        if initial == nil then initial = w.InitialDamage end
        if (initial or 0) > 0 and not death then d = d .. ' + ' .. Number(initial, 1) .. ' on impact' end
        table.insert(bits, d)
        if (w.DamageRadius or 0) > 0 then table.insert(bits, 'splash ' .. Number(w.DamageRadius, 1)) end
    end
    if (w.MaxRadius or 0) > 1 and not death then
        table.insert(bits, 'range ' .. ((w.MinRadius or 0) > 0 and (Number(w.MinRadius) .. ' to ') or '') .. Number(w.MaxRadius))
    end
    local _, cycle = Shown(w)
    if cycle > 0 and not death then table.insert(bits, 'every ' .. Number(cycle, 1) .. 's') end
    if (w.EnergyRequired or 0) > 0 then table.insert(bits, 'charge ' .. Number(w.EnergyRequired) .. ' energy') end
    if w.ProjectileId and __blueprints[w.ProjectileId] and __blueprints[w.ProjectileId].Economy then
        local e = __blueprints[w.ProjectileId].Economy
        if (e.BuildCostMass or 0) > 0 or (e.BuildCostEnergy or 0) > 0 then
            table.insert(bits, 'missile ' .. Number(e.BuildCostMass) .. ' mass, ' .. Number(e.BuildCostEnergy) .. ' energy, '
                .. Number(e.BuildTime) .. ' build time')
        end
    end
    if dps > 0 then table.insert(bits, 'DPS ' .. Number(dps)) end
    return head, table.concat(bits, ', '), dps
end

-- The lines the box says for a blueprint: a list of { text, color }.
function Lines(bp)
    local lines = {}
    local function Add(text, color) table.insert(lines, { text = text, color = color or 'ffd8e0e8' }) end
    -- the builder's orders (the blueprint's CommandCaps is a number, one bit an order)
    local caps = bp.General and tonumber(bp.General.CommandCaps) or 0
    local Bits = { RULEUCC_Repair = 64, RULEUCC_Capture = 128, RULEUCC_Reclaim = 1048576 }
    local function Can(name) return Bits[name] ~= nil and math.mod(math.floor(caps / Bits[name]), 2) == 1 end
    local builds = bp.Economy and (bp.Economy.BuildRate or 0) > 0 and type(bp.Economy.BuildableCategory) == 'table'
        and table.getn(bp.Economy.BuildableCategory) > 0
    local orders = {}
    if builds then table.insert(orders, 'build') end
    if Can('RULEUCC_Repair') then table.insert(orders, 'repair') end
    if Can('RULEUCC_Reclaim') then table.insert(orders, 'reclaim') end
    if Can('RULEUCC_Capture') then table.insert(orders, 'capture') end
    if orders[1] and (builds or Can('RULEUCC_Reclaim')) then Add('Orders: ' .. table.concat(orders, ', '), 'ffbfe6ff') end
    -- the armour
    local armour = bp.Defense and bp.Defense.ArmorType
    if armour then
        local text = 'Armour: ' .. armour
        local other = ArmourTable(armour)
        if other[1] then
            local t = {}
            for _, o in other do table.insert(t, o.name .. ' ' .. Number(o.percent, 1) .. '%') end
            text = text .. ' (takes ' .. table.concat(t, ', ') .. ')'
        end
        Add(text, 'ffbfe6ff')
    end
    -- the weapons: those the unit has, those an upgrade gives, those on death
    local groups = { basic = {}, upgrade = {}, death = {} }
    local order = { 'basic', 'upgrade', 'death' }
    local titles = { basic = 'Weapons', upgrade = 'From upgrades', death = 'On death' }
    local classes = {}
    local classOrder = { 'Direct fire', 'Indirect fire', 'Anti-navy', 'Anti-air' }
    local count, total = 0, 0
    local byName, nameOrder = {}, {}
    for _, w in bp.Weapon or {} do
        local head, body, dps = Describe(w)
        if w.WeaponCategory then count = count + 1 end
        -- ([looks3] PR-129: the anti-nuke missile, whose weapon does no damage of its own, is listed with the cost of its charge)
        local pe = w.CountedProjectile and w.ProjectileId and __blueprints[w.ProjectileId] and __blueprints[w.ProjectileId].Economy
        local counted = pe and ((pe.BuildCostMass or 0) > 0 or (pe.BuildCostEnergy or 0) > 0)
        if (w.Damage or 0) > 0 or IsNuke(w) or counted then
            local kind = IsDeath(w) and 'death' or ((w.EnabledByEnhancement or w.RequiresEnhancement) and 'upgrade' or 'basic')
            local key = head .. '|' .. body
            local list = groups[kind]
            local found = false
            for _, e in list do
                if e.key == key then e.n = e.n + 1 found = true break end
            end
            if not found then table.insert(list, { key = key, head = head, body = body, n = 1 }) end
        end
        -- the sums: weapons of one name count by their number, with the first one's figures
        local c = ClassOf(w)
        if c and dps > 0 then
            local name = (w.DisplayName and w.DisplayName ~= '') and w.DisplayName or (w.Label or head)
            if byName[name] then
                byName[name].n = byName[name].n + 1
            else
                byName[name] = { class = c, dps = dps, n = 1 }
                table.insert(nameOrder, name)
            end
        end
    end
    for _, name in nameOrder do
        local e = byName[name]
        classes[e.class] = (classes[e.class] or 0) + e.dps * e.n
        total = total + e.dps * e.n
    end
    for _, kind in order do
        if groups[kind][1] then
            Add(titles[kind] .. ':', 'ffffd966')
            for _, e in groups[kind] do
                Add((e.n > 1 and ('x' .. e.n .. ' ') or '') .. e.head)
                if e.body ~= '' then Add('    ' .. e.body, 'ffa8b8c8') end
            end
        end
    end
    if count > 1 and total > 0 then
        local t = {}
        for _, c in classOrder do
            if classes[c] and classes[c] > 0 then table.insert(t, c .. ' ' .. Number(classes[c])) end
        end
        if t[1] then Add('Total DPS: ' .. table.concat(t, ', '), 'ffffd966') end
    end
    return lines
end

function Hide()
    if box and not IsDestroyed(box) then box:Hide() end
    State = { shown = false, lines = {} }
end

local function Build(view)
    box = Group(view)
    box.Depth:Set(function() return view.Depth() + 30 end)
    box.Left:Set(function() return view.Left() end)
    box.Width:Set(function() return math.max(view.Width(), WIDTH) end)
    box:DisableHitTest(true)
    box.back = Bitmap(box)
    box.back:SetSolidColor('d00c1218')
    box.back.Left:Set(box.Left)
    box.back.Right:Set(box.Right)
    box.back.Top:Set(box.Top)
    box.back.Bottom:Set(box.Bottom)
    box.back.Depth:Set(function() return box.Depth() + 1 end)
    box.back:DisableHitTest(true)
    texts = {}
end

-- called after the game's Show(bp, builder, id) with the tooltip's view
function Show(view, bp, viewState)
    if not view or not bp or not Enabled() or (viewState and viewState ~= 'full') then return Hide() end
    local lines = Lines(bp)
    if not lines[1] then return Hide() end
    if not box or IsDestroyed(box) then
        box = false
        Build(view)
    end
    local top = 6
    for i, line in lines do
        local t = texts[i]
        if not t then
            t = UIUtil.CreateText(box, '', 12, UIUtil.bodyFont)
            t:SetDropShadow(true)
            t:DisableHitTest(true)
            t.Depth:Set(function() return box.Depth() + 5 end)
            t.Left:Set(function() return box.Left() + 6 end)
            t.Right:Set(function() return box.Right() - 6 end)
            t:SetClipToWidth(true)
            texts[i] = t
        end
        local at = top
        t.Top:Set(function() return box.Top() + at end)
        t:SetText(line.text)
        t:SetColor(line.color)
        t:Show()
        top = top + 14
    end
    local height = top + 4
    box.Height:Set(height)
    box.Bottom:Set(function() return view.Top() - 4 end)
    box:Show()
    -- (PR-55: after the box's own Show, which shows every child again: the lines of the unit before stayed on, over the panel)
    for i = table.getn(lines) + 1, table.getn(texts) do texts[i]:Hide() end
    local plain = {}
    for _, l in lines do table.insert(plain, l.text) end
    State = { shown = true, lines = plain }
end

-- for the tests
function GetBox() return box end
function GetTexts() return texts end
