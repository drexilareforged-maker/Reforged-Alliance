-- The cost of a charge, in the orders panel's tooltips (ours, 2026-12-19; players' report PR-129 "the nuke, anti-nuke, sub
-- nuke and the support commander's teleport do not show the cost of their charge"). The game's own tooltips for the
-- missile build buttons ("Build Strategic Missile", "Build Missile") and the teleport button say nothing of the price.
-- In a Reforged game, when the selection changes, the three tooltips' texts are made again for what is selected:
--   - the build buttons: the missile's cost (the projectile blueprint's Economy: mass, energy, build time) and the time
--     the launcher's own build rate takes for it, for the selected launcher's counted missile (the nuke for the nuke
--     button, the others for the tactical missile / anti-nuke button);
--   - the teleport button: the energy and time of the charge of the selected units that can teleport (the same figures
--     as the cost tag of teleportcost.lua, from where the unit stands; a unit whose cost goes by distance says what the
--     distance adds and that the cursor tag shows the whole).
-- In a Vanilla game the game's own texts are put back. Called from our hook of /lua/ui/game/orders.lua.

local TooltipInfo = import('/lua/ui/help/tooltips.lua')

local Keys = { 'build_nuke', 'build_nuke_auto', 'build_tactical', 'build_tactical_auto', 'teleport' }
local Original = {}

-- the game's own descriptions, kept the first time
local function Keep()
    for _, k in Keys do
        local t = TooltipInfo.Tooltips[k]
        if t and Original[k] == nil then Original[k] = t.description or '' end
    end
end

local function Number(n)
    n = math.floor((n or 0) + 0.5)
    local s = tostring(n)
    local out = ''
    while string.len(s) > 3 do
        out = ',' .. string.sub(s, -3) .. out
        s = string.sub(s, 1, -4)
    end
    return s .. out
end

local function Time(seconds)
    seconds = math.floor(seconds + 0.5)
    if seconds >= 60 then return string.format('%d:%02d', math.floor(seconds / 60), math.mod(seconds, 60)) end
    return seconds .. ' s'
end

--- the counted missile of a blueprint: its weapon (nuke or not), or nil
local function Silo(bp, nuke)
    for _, w in bp and bp.Weapon or {} do
        if w.CountedProjectile and w.ProjectileId and ((w.NukeWeapon and true or false) == nuke) then
            local p = __blueprints[w.ProjectileId]
            local e = p and p.Economy
            if e and ((e.BuildCostMass or 0) > 0 or (e.BuildCostEnergy or 0) > 0 or (e.BuildTime or 0) > 0) then
                return e, w
            end
        end
    end
    return nil
end

--- The sentence for the missile build button of a unit blueprint (nuke: the strategic missile), or nil.
function MissileText(bp, nuke)
    local e = Silo(bp, nuke)
    if not e then return nil end
    local rate = bp.Economy and bp.Economy.BuildRate or 0
    local text = 'Each missile costs ' .. Number(e.BuildCostMass) .. ' mass and ' .. Number(e.BuildCostEnergy) .. ' energy'
    if rate > 0 and (e.BuildTime or 0) > 0 then
        text = text .. ', and takes ' .. Time(e.BuildTime / rate) .. ' to build at this launcher\'s rate'
    end
    return text .. '.'
end

--- The sentence for the teleport button of the units (those that can teleport), or nil.
function TeleportText(units)
    local T = import('/moho64ui/reforged/teleportcost.lua')
    local total, longest, byDistance, n = 0, 0, false, 0
    for _, u in T.Teleporters(units) do
        local bp = u:GetBlueprint() or {}
        local p = u:GetPosition()
        local energy, time = T.Cost(bp, p, p)
        total = total + energy
        if time > longest then longest = time end
        if bp.Reforged and bp.Reforged.TeleportByDistance then byDistance = true end
        n = n + 1
    end
    if n == 0 then return nil end
    local text = 'The charge takes ' .. Number(total) .. ' energy'
    if longest > 0 then text = text .. ' over ' .. Time(longest) end
    if byDistance then
        return text .. ' at the least; the distance adds to it. Move the cursor to see the whole cost.'
    end
    return text .. '. Move the cursor to see the cost for the distance.'
end

local function Set(key, extra)
    local t = TooltipInfo.Tooltips[key]
    if not t then return end
    local base = Original[key] or ''
    if extra then
        local words = LOC(base)
        if words ~= '' and not string.find(words, '[%.!?]$') then words = words .. '.' end
        t.description = (words ~= '' and (words .. ' ') or '') .. extra
    else
        t.description = base
    end
end

--- Makes the tooltips for the selection (a list of user units).
function Refresh(selection)
    Keep()
    local vanilla = false
    pcall(function() vanilla = import('/moho64ui/reforged/mode.lua').Vanilla() end)
    local nuke, tactical, tele
    if not vanilla then
        for _, u in selection or {} do
            local bp = u:GetBlueprint()
            nuke = nuke or MissileText(bp, true)
            tactical = tactical or MissileText(bp, false)
        end
        tele = TeleportText(selection)
    end
    Set('build_nuke', nuke)
    Set('build_nuke_auto', nuke)
    Set('build_tactical', tactical)
    Set('build_tactical_auto', tactical)
    Set('teleport', tele)
end
