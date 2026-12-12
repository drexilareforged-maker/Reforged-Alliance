-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-083 and F-ui-084) The rings under the cursor and the overcharge cursor
-- (/moho64ui/reforged/cursorrings.lua, our hook of /lua/ui/controls/worldview.lua; the option "Always Show Splash
-- Damage Indicator"). Run by work/ui3/checks/run_test_ui3.ps1 -Test cursor_rings_ui3.lua -ThreeArmies -Callbacks: Seton's
-- Clutch, army 1 the player; cheats on (the test callback TestSpawn). In Reforged:
-- - a bomber selected, the attack mode: the game's ring has the size of the bomb's splash (twice its radius);
-- - a nuke launcher: the outer ring is the game's, the inner a ring of ours; both in the weapon's own radii;
-- - a tactical missile launcher: one ring of ours; the commander in the overcharge mode: one ring;
-- - the option on, nothing ordered: the attack ring all the time; off: none;
-- - the overcharge cursor (the rollover and the economy stood in for): the game's own when the shot kills what is
--   under the cursor, orange when it does not, grey when nothing is known; exactly 400 for a commander, 800 for a
--   structure; the game's cursor again when the order mode ends; the rings gone with the order.
-- With -Options 'ReforgedMode=vanilla': none of ours (the game's attack ring and nuke ring only; its overcharge cursor).
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function done()
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end
local function ours(category)
    UISelectionByCategory(category, false, false, false, false)
    return GetSelectedUnits() or {}
end

ForkThread(function()
    WaitSeconds(5)
    local rings = import('/moho64ui/reforged/cursorrings.lua')
    local commandmode = import('/lua/ui/game/commandmode.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local options = (SessionGetScenarioInfo() or {}).Options or {}
    local vanilla = options.ReforgedMode == 'vanilla'
    local cdr = GetArmyAvatars()[1]
    if not cdr or not view then
        check("a commander and a world view", false, true)
        done()
        return
    end
    local home = cdr:GetPosition()
    GetCamera('WorldCamera'):SnapTo(home, nil, 90)
    WaitSeconds(2)
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))

    local function bp(id) return __blueprints[id] end
    local function weapon(id, label)
        for _, w in bp(id).Weapon do if w.Label == label then return w end end
    end
    local function mode(name)
        commandmode.StartCommandMode('order', { name = name })
        view.bMouseIn = true
        view:OnUpdateCursor()
    end
    local function endMode()
        commandmode.EndCommandMode(true)
        view:OnUpdateCursor()
    end
    local function ringCount()
        local n = 0
        for _ in (view.ReforgedRings or {}) do n = n + 1 end
        return n
    end

    SimCallback({ Func = 'TestSpawn', Args = { bp = 'uea0103', army = 1, x = home[1] + 14, z = home[3] + 14, count = 2 } }, false)
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'ueb2305', army = 1, x = home[1] - 16, z = home[3] + 16, count = 1 } }, false)
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'ueb2108', army = 1, x = home[1] - 16, z = home[3] - 16, count = 1 } }, false)
    WaitSeconds(3)

    -- 1. the attack ring
    local bomber = ours('UEA0103')
    check("two bombers selected", table.getn(bomber), 2)
    local radius = 0
    for _, w in bp('uea0103').Weapon do
        if not (w.ManualFire or w.OverChargeWeapon or w.EnabledByEnhancement or w.NukeWeapon or w.WeaponCategory == 'Anti Air'
            or w.WeaponCategory == 'Death') then
            radius = math.max(radius, (w.DamageRadius or 0) + (w.FixedSpreadRadius or 0))
        end
    end
    LOG("TEST note: the bomber's splash radius " .. radius)
    mode('RULEUCC_Attack')
    if vanilla then
        check("Vanilla: none of our rings", ringCount(), 0)
        check("Vanilla: the game's own ring is up", view.TargetDecal ~= nil and view.TargetDecal ~= false, true)
        check("Vanilla: nothing worked out by us", rings.State.attack, nil)
    else
        check("the attack ring is drawn", view.TargetDecal ~= nil and view.TargetDecal ~= false, true)
        check("it is twice the splash radius across", view.DecalScale and view.DecalScale[1], radius * 2)
        check("the splash the module worked out", rings.State.attack, radius)
    end
    endMode()
    check("no ring after the order mode", view.TargetDecal == nil or view.TargetDecal == false, true)

    -- 2. the nuke's two rings
    local nuke = ours('UEB2305')
    check("a nuke launcher selected", table.getn(nuke), 1)
    local nw
    for _, w in bp('ueb2305').Weapon do if w.NukeWeapon then nw = w end end
    mode('RULEUCC_Nuke')
    if vanilla then
        check("Vanilla: no inner ring of ours", ringCount(), 0)
        check("Vanilla: the game's ring is up", view.TargetDecal ~= nil and view.TargetDecal ~= false, true)
    else
        check("the nuke's outer ring is the game's own decal", view.DecalScale and view.DecalScale[1], nw.NukeOuterRingRadius * 2)
        local inner = view.ReforgedRings and view.ReforgedRings.nuke
        check("the inner ring is ours", inner ~= nil, true)
        check("it is twice the inner radius across", inner and inner.size, nw.NukeInnerRingRadius * 2)
    end
    endMode()
    check("both nuke rings gone", ringCount(), 0)

    -- 3. the tactical missile launch
    local tac = ours('UEB2108')
    check("a tactical missile launcher selected", table.getn(tac), 1)
    local tw
    for _, w in bp('ueb2108').Weapon do if w.WeaponCategory == 'Missile' then tw = w end end
    mode('RULEUCC_Tactical')
    if vanilla then
        check("Vanilla: no ring", ringCount(), 0)
    else
        local ring = view.ReforgedRings and view.ReforgedRings.tactical
        check("the tactical ring is ours", ring ~= nil, true)
        check("it is twice the missile's damage radius across", ring and ring.size, tw.DamageRadius * 2)
    end
    endMode()
    check("the tactical ring gone", ringCount(), 0)

    -- 4. the overcharge ring and cursor (the commander)
    local cmd = ours('COMMAND')
    check("the commander selected", table.getn(cmd) >= 1, true)
    local ow
    for _, w in cmd[1]:GetBlueprint().Weapon do if w.OverChargeWeapon then ow = w end end
    mode('RULEUCC_Overcharge')
    -- (the game's own cursor: in Reforged our update may already stand over it, which keeps it as ShownBase)
    local base = view.ReforgedShown and view.ReforgedShown.base and view.ReforgedShown.base[1] or (view.Cursor and view.Cursor[1])
    if vanilla then
        check("Vanilla: no ring", ringCount(), 0)
        check("Vanilla: the game's overcharge cursor", view.Cursor and view.Cursor[1], base)
        check("Vanilla: no verdict", rings.State.verdict, nil)
    else
        local ring = view.ReforgedRings and view.ReforgedRings.overcharge
        check("the overcharge ring is ours", ring ~= nil, true)
        check("it is twice the shot's damage radius across", ring and ring.size, (ow.DamageRadius or 0) * 2)
        local G = getfenv(0)
        local info, stored = nil, 100000
        local InfoBefore, EconBefore = G.GetRolloverInfo, G.GetEconomyTotals
        G.GetRolloverInfo = function() return info end
        G.GetEconomyTotals = function() return { stored = { ENERGY = stored } } end
        local function cursor()
            view:OnUpdateCursor()
            return view.Cursor and view.Cursor[1], rings.State.verdict
        end
        local short, unknown = '/moho64ui/reforged/textures/oc_cursor_short.png', '/moho64ui/reforged/textures/oc_cursor_unknown.png'
        -- nothing under the cursor
        info = nil
        local c, v = cursor()
        check("nothing under the cursor: grey", c, unknown)
        check("  the verdict", v, 'unknown')
        -- a tank, plenty of energy: 15000 at most (0.9 x 100000 / 6)
        info = { blueprintId = 'uel0201', health = 500, maxHealth = 500, shieldRatio = 0 }
        c, v = cursor()
        check("a 500 health tank, 100000 energy: the game's cursor", c, base)
        check("  the verdict", v, 'kills')
        info = { blueprintId = 'uel0201', health = 20000, maxHealth = 20000, shieldRatio = 0 }
        c, v = cursor()
        check("20000 health, 100000 energy (15000 at most): orange", c, short)
        check("  the verdict", v, 'short')
        -- little energy: 0.9 x 7500 / 6 = 1125, not under the minimum of 1250
        stored = 7500
        info = { blueprintId = 'uel0201', health = 1250, maxHealth = 1250, shieldRatio = 0 }
        c, v = cursor()
        check("1250 health, 7500 energy (the minimum, 1250): the game's cursor", c, base)
        info = { blueprintId = 'uel0201', health = 1300, maxHealth = 1300, shieldRatio = 0 }
        c, v = cursor()
        check("1300 health, 7500 energy: orange", c, short)
        stored = 100000
        -- a commander takes exactly 400, a structure exactly 800
        info = { blueprintId = 'uel0001', health = 400, maxHealth = 20000, shieldRatio = 0 }
        c, v = cursor()
        check("an enemy commander with 400 health: the game's cursor", c, base)
        info = { blueprintId = 'uel0001', health = 401, maxHealth = 20000, shieldRatio = 0 }
        c, v = cursor()
        check("an enemy commander with 401 health: orange", c, short)
        check("  the verdict", v, "short")
        info = { blueprintId = 'ueb1101', health = 800, maxHealth = 800, shieldRatio = 0 }
        c, v = cursor()
        check("a structure with 800 health: the game's cursor", c, base)
        info = { blueprintId = 'ueb1101', health = 801, maxHealth = 801, shieldRatio = 0 }
        c, v = cursor()
        check("a structure with 801 health: orange", c, short)
        check("  the verdict", v, "short")
        -- the game's cursor once the shot kills again, then when the order ends
        info = { blueprintId = 'uel0201', health = 100, maxHealth = 500, shieldRatio = 0 }
        c, v = cursor()
        check("back to the game's own cursor", c, base)
        G.GetRolloverInfo, G.GetEconomyTotals = InfoBefore, EconBefore
    end
    endMode()
    check("no ring after the overcharge order", ringCount(), 0)
    check("no verdict after it", rings.State.verdict, nil)

    -- 5. the option: the attack ring with nothing ordered
    ours('UEA0103')
    local Option = 'reforged_splash_always'
    local saved = Prefs.GetOption(Option)
    local function setOption(v)
        local all = Prefs.GetFromCurrentProfile('options') or {}
        all[Option] = v
        Prefs.SetToCurrentProfile('options', all)
    end
    setOption(1)
    view.bMouseIn = true
    view:OnUpdateCursor()
    if vanilla then
        check("Vanilla: no ring with the option on", ringCount(), 0)
    else
        local ring = view.ReforgedRings and view.ReforgedRings.always
        check("option on, bombers selected, nothing ordered: a ring", ring ~= nil, true)
        check("  twice the splash radius across", ring and ring.size, radius * 2)
        setOption(0)
        view:OnUpdateCursor()
        check("option off: no ring", ringCount(), 0)
        setOption(1)
        view:OnUpdateCursor()
        check("on again: a ring", ringCount(), 1)
        SelectUnits(nil)
        view:OnUpdateCursor()
        check("nothing selected: no ring", ringCount(), 0)
    end
    setOption(saved or 0)
    SelectUnits(nil)
    view:OnUpdateCursor()
    done()
end)
