-- [ui3] Rings under the cursor and the overcharge cursor (ours, 2026-12-11; Q3-ui3, ui.md F-ui-083 and F-ui-084). Reforged
-- games only; a Vanilla game keeps the game's own attack ring and nuke ring. Called from our hook of
-- /lua/ui/controls/worldview.lua (the world view's OnUpdateCursor, every frame, and the game's DecalFunctions).
-- - Attack: a ring the size of the biggest splash among the selected units' weapons that fire by themselves (not
--   anti-air, death, teleport, overcharge, the manually fired, or those an upgrade gives); in the attack mode, or with
--   the option "Always Show Splash Damage Indicator" whenever the selected units can attack.
-- - Nuke launch: two rings, the inner and the outer damage radius, the biggest among the selected launchers.
-- - Tactical missile launch: a ring of the missile's damage radius.
-- - Overcharge: a ring of the shot's damage radius, and the cursor tells whether the shot kills what is under it: the
--   game's own when it does, orange when it does not, grey when nothing is known of the target (the energy stored, the
--   target's health and shield now, against the damage the simulation will deal: the weapon's Reforged table, the same
--   rule as /lua/sim/defaultweapons.lua's overcharge: the energy share the shell may use, at most the maximum, at least
--   the minimum; exactly 400 for a commander and 800 for a structure).
-- A ring is a picture only: nothing about the order changes.
local UIUtil = import('/lua/ui/uiutil.lua')
local Prefs = import('/lua/user/prefs.lua')

-- for the tests: what was worked out last
State = { attack = nil, spread = nil, nuke = nil, tactical = nil, overcharge = nil, verdict = nil }

local AttackTexture = '/textures/ui/common/game/AreaTargetDecal/weapon_icon_small.dds'
local NukeTexture = '/textures/ui/common/game/AreaTargetDecal/nuke_icon_small.dds'
local SpreadTexture = '/moho64ui/reforged/textures/spread_ring.dds'  -- [ui8vis] ours: a clean ring, no cross-hairs (made by code)
local ShortCursor = '/moho64ui/reforged/textures/oc_cursor_short.png'     -- orange: the shot would not kill it
local UnknownCursor = '/moho64ui/reforged/textures/oc_cursor_unknown.png' -- grey: nothing is known of the target
-- (for a mod of ours: its own pictures instead, the rings' folder and who says a pointer's picture by its name; the mod "Reforged Battlefield")
local OurPointer
function UsePictures(folder, pointer)
    AttackTexture, NukeTexture, SpreadTexture = folder .. 'attack.dds', folder .. 'nuke.dds', folder .. 'spread.dds'
    OurPointer = pointer
end
local PerDamage = 6   -- energy per point of overcharge damage (the simulation's)

function Reforged()
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and not vanilla
end

function Always()
    local v = Prefs.GetOption('reforged_splash_always')
    return v == 1 or v == true
end

-- [ui8vis] the option "Show Artillery Landing Area" (default on): a soft ring at the circle a spread weapon's shells land in
function SpreadOn()
    local v = Prefs.GetOption('reforged_splash_spread')
    return v == nil or v == 1 or v == true
end

-- ---- what a blueprint's weapons give --------------------------------------------------------------------------------

local Skip = { ['Anti Air'] = true, Death = true, Teleport = true, Defense = true }

local function Splash(w)
    return (tonumber(w.DamageRadius) or 0) + (tonumber(w.FixedSpreadRadius) or 0)
end

-- [ui8vis, PR-135 / players' report on the Scathis "the damage zone remains the same"] A weapon with ReforgedFixedSpread (a
-- radius in world units: the Scathis, 63; data/fixes-stock/reforged-hook/weapons-spread) throws its shells anywhere within that
-- circle round the aimed spot, at any range, but the attack ring showed only the one shell's splash (12): the same small
-- disc at every target and every distance, with the real zone ten times wider unmarked. The spread's circle (splash + spread)
-- is worked out apart from the splash disc.
local function Spread(w)
    return tonumber(w.ReforgedFixedSpread) or 0
end

local function Fires(w)
    return not (w.ManualFire or w.OverChargeWeapon or w.EnabledByEnhancement or w.DummyWeapon or w.NukeWeapon
        or Skip[w.WeaponCategory] or w.CountedProjectile)
end

-- the biggest splash of the weapons that fire by themselves (0 when none has any); second: the biggest circle their shells land in
local function AttackRadius(bp)
    local best, outer = 0, 0
    for _, w in (bp.Weapon or {}) do
        if Fires(w) then
            best = math.max(best, Splash(w))
            outer = math.max(outer, Splash(w) + Spread(w))
        end
    end
    return best, outer
end

local function TacticalRadius(bp)
    local best = 0
    for _, w in (bp.Weapon or {}) do
        if w.WeaponCategory == 'Missile' and not w.NukeWeapon and (w.CountedProjectile or w.ManualFire) and not w.OverChargeWeapon then
            best = math.max(best, Splash(w))
        end
    end
    return best
end

local function NukeRadii(bp)
    local inner, outer = 0, 0
    for _, w in (bp.Weapon or {}) do
        if w.NukeWeapon or w.NukeOuterRingRadius or w.NukeInnerRingRadius then
            inner = math.max(inner, tonumber(w.NukeInnerRingRadius) or 0)
            outer = math.max(outer, tonumber(w.NukeOuterRingRadius) or 0)
        end
    end
    return inner, outer
end

local function OverchargeWeapon(bp)
    for _, w in (bp.Weapon or {}) do
        if w.OverChargeWeapon then return w end
    end
end

-- the units a ring is worked out from: the ones the engine says can carry out the order
local function Attackers()
    local list = GetValidAttackingUnits and GetValidAttackingUnits()
    if not list or table.getn(list) == 0 then return {} end
    return list
end

local function Scan(units, fn)
    local seen, best, best2 = {}, 0, 0
    for _, u in units do
        local bp = u:GetBlueprint()
        local id = bp and bp.BlueprintId
        if id and not seen[id] then
            seen[id] = true
            local a, b = fn(bp)
            best = math.max(best, a or 0)
            best2 = math.max(best2, b or 0)
        end
    end
    return best, best2
end

-- ---- the rings (diameters, as the decal's scale takes them) ---------------------------------------------------------

-- the attack ring's diameter, or nil to leave it to the game's own
function AttackSize(always)
    local units = always and (GetSelectedUnits() or {}) or Attackers()
    if table.getn(units) == 0 then State.attack = nil State.spread = nil return nil end
    local r, outer = Scan(units, AttackRadius)
    State.attack = r
    State.spread = outer > r and outer or nil
    if r <= 0 then return nil end
    return r * 2
end

-- [ui8vis] the diameter of the circle a spread weapon's shells land in (see Spread), or nil when no selected weapon spreads or the
-- option "Show Artillery Landing Area" is off. Call after AttackSize, which works it out.
function SpreadSize()
    if not SpreadOn() then return nil end
    local outer = State.spread
    if not outer or outer <= 0 then return nil end
    return outer * 2
end

function NukeSizes()
    local inner, outer = Scan(Attackers(), NukeRadii)
    State.nuke = { inner, outer }
    if outer <= 0 then return nil end
    return inner * 2, outer * 2
end

function TacticalSize()
    local r = Scan(Attackers(), TacticalRadius)
    State.tactical = r
    if r <= 0 then return nil end
    return r * 2
end

function OverchargeSize()
    local w = nil
    for _, u in (GetSelectedUnits() or {}) do
        w = OverchargeWeapon(u:GetBlueprint())
        if w then break end
    end
    if not w then State.overcharge = nil return nil end
    State.overcharge = Splash(w)
    if Splash(w) <= 0 then return nil end
    return Splash(w) * 2
end

-- ---- does the overcharge shot kill what is under the cursor -------------------------------------------------------------

-- 'kills', 'short' (it would not) or 'unknown' (nothing under the cursor, or nothing known of it)
function Verdict()
    local w = nil
    for _, u in (GetSelectedUnits() or {}) do
        w = OverchargeWeapon(u:GetBlueprint())
        if w then break end
    end
    if not w then return 'unknown' end
    local info = GetRolloverInfo and GetRolloverInfo()
    if not info or not info.blueprintId or not info.health then return 'unknown' end
    local bp = __blueprints and (__blueprints[info.blueprintId] or __blueprints[string.lower(info.blueprintId)])
    if not bp then return 'unknown' end
    local own = w.Reforged or {}
    local id = bp.BlueprintId or info.blueprintId
    local damage
    if EntityCategoryContains(categories.COMMAND, id) then
        damage = own.OverchargeCommanders or 400
    elseif EntityCategoryContains(categories.STRUCTURE, id) then
        damage = own.OverchargeStructures or 800
    else
        local totals = GetEconomyTotals and GetEconomyTotals()
        local stored = totals and totals.stored and totals.stored.ENERGY
        if not stored then return 'unknown' end
        damage = math.min(own.OverchargeMaxDamage or w.Damage or 15000,
            (own.OverchargeEnergyShare or 0.9) * stored / PerDamage)
        damage = math.max(own.OverchargeMinDamage or 0, damage)
    end
    local hp = info.health
    local shield = bp.Defense and bp.Defense.Shield and bp.Defense.Shield.ShieldMaxHealth
    if shield and (info.shieldRatio or 0) > 0 then hp = hp + info.shieldRatio * shield end
    return damage >= hp and 'kills' or 'short'
end

-- the cursor of a verdict: the game's own one when the shot kills (nil), else ours
function CursorFor(verdict)
    if OurPointer and (verdict == 'short' or verdict == 'unknown') then return { OurPointer('overcharge_' .. verdict), 2, 2 } end
    if verdict == 'short' then return { ShortCursor, 15, 15 } end
    if verdict == 'unknown' then return { UnknownCursor, 15, 15 } end
    return nil
end

-- ---- the world view's hooks -------------------------------------------------------------------------------------------

-- the game's DecalFunctions entries for the attack and the nuke order (one ring each: the nuke's outer one)
-- (TODO 81) commanders only, none with a splash: no ring. Reforged's data marks commanders SHOWATTACKRETICLE (for the tactical
-- missile), so the game's own function gave the UEF commander its nuke's circle (Display.AttackReticleSize, 55 across) for every
-- attack order, with or without the upgrade, though an attack order never fires that missile. A player took it for an area attack.
local function OnlyCommanders()
    local list = Attackers()
    if table.getn(list) == 0 then return false end
    for _, u in list do
        if not EntityCategoryContains(categories.COMMAND, u) then return false end
    end
    return true
end

function AttackDecal(original)
    if not Reforged() then return original() end
    local size = AttackSize(false)
    if not size and OnlyCommanders() then return false, AttackTexture, Vector(0, 1, 0) end
    if not size then return original() end
    return false, AttackTexture, Vector(size, 1, size)
end

function NukeDecal(original)
    if not Reforged() then return original() end
    local inner, outer = NukeSizes()
    if not outer then return original() end
    return false, NukeTexture, Vector(outer, 1, outer)
end

-- Our own rings, apart from the game's one (self.TargetDecal): { texture, size } by name. A decal is made when a ring
-- starts, moved with the mouse, and destroyed when it ends.
local function Place(view, name, texture, size)
    view.ReforgedRings = view.ReforgedRings or {}
    local ring = view.ReforgedRings[name]
    if not texture or not size then
        if ring then
            ring.decal:Destroy()
            view.ReforgedRings[name] = nil
        end
        return
    end
    if not ring then
        ring = { decal = import('/lua/user/UserDecal.lua').UserDecal {} }
        view.ReforgedRings[name] = ring
    end
    if ring.texture ~= texture then ring.decal:SetTexture(texture) ring.texture = texture end
    if ring.size ~= size then ring.decal:SetScale(Vector(size, 1, size)) ring.size = size end
    local at = GetMouseWorldPos()
    if at then ring.decal:SetPosition(at) end
end

function DestroyRings(view)
    for name in (view.ReforgedRings or {}) do Place(view, name, nil, nil) end
end

-- after the view's own OnUpdateCursor: the rings and cursor that are ours
function Update(view)
    if not Reforged() then DestroyRings(view) return end
    local mode = import('/lua/ui/game/commandmode.lua').GetCommandMode()
    local name = mode[1] == 'order' and mode[2] and mode[2].name or nil
    local inner, tactical, oc, always, spread = nil, nil, nil, nil, nil
    if name == 'RULEUCC_Attack' then
        -- (the game's own decal is the splash disc; the landing circle of a spread weapon is ours, round it)
        AttackSize(false)
        spread = SpreadSize()
    elseif name == 'RULEUCC_Nuke' then
        inner = NukeSizes()
    elseif name == 'RULEUCC_Tactical' then
        tactical = TacticalSize()
    elseif name == 'RULEUCC_Overcharge' then
        oc = OverchargeSize()
    elseif not mode[1] and Always() and view.bMouseIn then
        always = AttackSize(true)
        spread = SpreadSize()
    end
    Place(view, 'spread', SpreadTexture, spread)
    Place(view, 'nuke', NukeTexture, inner and inner > 0 and inner or nil)
    Place(view, 'tactical', AttackTexture, tactical)
    Place(view, 'overcharge', AttackTexture, oc)
    Place(view, 'always', AttackTexture, always)
    -- the overcharge cursor
    if name == 'RULEUCC_Overcharge' then
        local verdict = Verdict()
        State.verdict = verdict
        local cursor = CursorFor(verdict)
        local shown = view.ReforgedShown
        if cursor then
            -- (the game's own cursor of this frame is kept as the base: the view's next update starts from it, so the
            -- game does not apply its own again while ours stays)
            local base = shown and view.Cursor == shown.cursor and shown.base or view.Cursor
            view.Cursor = cursor
            view.ReforgedShown = { base = base, cursor = cursor }
            if not shown or shown.cursor[1] ~= cursor[1] then view:ApplyCursor() end
        elseif shown then
            view.ReforgedShown = nil
            view:ApplyCursor()
        end
    else
        State.verdict = nil
        view.ReforgedShown = nil
    end
end

-- before the view's own update: the game's own cursor back where ours was
function Restore(view)
    local shown = view.ReforgedShown
    if shown and view.Cursor == shown.cursor then view.Cursor = shown.base end
end
