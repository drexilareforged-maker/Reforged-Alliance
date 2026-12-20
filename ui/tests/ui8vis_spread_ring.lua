-- [ui8vis] (ours, 2026-12-19; a player's report on the Scathis "the damage zone remains the same + it has contours") The landing circle
-- of a spread weapon in the attack mode (/moho64ui/reforged/cursorrings.lua, option "Show Artillery Landing Area"
-- reforged_splash_spread, default on). Run like cursor_rings_ui3.lua (-ThreeArmies -Callbacks; Seton's Clutch; cheats on). In Reforged:
-- - a Scathis selected, the attack mode: the game's disc stays the one shell's splash (twice DamageRadius across) and a ring of ours,
--   twice (splash + ReforgedFixedSpread) across, is drawn with it; gone when the mode ends;
-- - the option off: no ring of ours; a bomber (no spread): none;
-- - the option's row exists, English and Russian.
-- With -Options 'ReforgedMode=vanilla': none of ours (the game's disc only), and nothing worked out.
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
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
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
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'url0401', army = 1, x = home[1] + 16, z = home[3] + 16, count = 1 } }, false)
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'uea0103', army = 1, x = home[1] - 16, z = home[3] + 16, count = 1 } }, false)
    WaitSeconds(4)

    local gun
    for _, w in __blueprints.url0401.Weapon do if w.Label == 'Gun01' then gun = w end end
    local splash = (gun.DamageRadius or 0) + (gun.FixedSpreadRadius or 0)
    local outer = splash + (gun.ReforgedFixedSpread or 0)
    LOG("TEST note: Scathis splash radius " .. splash .. ", landing circle radius " .. outer)
    if not vanilla then check("the Scathis has a spread of its own", (gun.ReforgedFixedSpread or 0) > 0, true) end

    -- 1. the Scathis, the attack mode
    local sc = ours('url0401')
    check("a Scathis selected", table.getn(sc), 1)
    SelectUnits(sc)
    Prefs.SetOption('reforged_splash_spread', 1)
    mode('RULEUCC_Attack')
    if vanilla then
        check("Vanilla: none of our rings", ringCount(), 0)
        check("Vanilla: nothing worked out by us", rings.State.spread, nil)
    else
        check("the game's disc is the one shell's splash across", view.DecalScale and view.DecalScale[1], splash * 2)
        local ring = view.ReforgedRings and view.ReforgedRings.spread
        check("the landing ring is ours", ring ~= nil, true)
        check("it is twice splash + spread across", ring and ring.size, outer * 2)
        check("the circle the module worked out", rings.State.spread, outer)
        check("it is bigger than the disc", outer > splash, true)
    end
    endMode()
    check("no ring after the order mode", ringCount(), 0)

    -- 2. the option off
    if not vanilla then
        Prefs.SetOption('reforged_splash_spread', 0)
        mode('RULEUCC_Attack')
        check("option off: no landing ring", view.ReforgedRings and view.ReforgedRings.spread, nil)
        check("option off: the game's disc is still there", view.DecalScale and view.DecalScale[1], splash * 2)
        endMode()
        Prefs.SetOption('reforged_splash_spread', 1)
    end

    -- 3. a bomber: no spread, no ring
    local bomber = ours('uea0103')
    check("a bomber selected", table.getn(bomber), 1)
    SelectUnits(bomber)
    mode('RULEUCC_Attack')
    check("a bomber: no landing ring", view.ReforgedRings and view.ReforgedRings.spread, nil)
    check("a bomber: nothing worked out", rings.State.spread, nil)
    endMode()

    -- 4. the option row, English and Russian
    if not vanilla then
        local logic = import("/lua/options/optionslogic.lua")
        local item = logic.FindOptionItem('reforged_splash_spread')
        check("the option row exists", item ~= nil, true)
        check("its default is on", item and item.default, 1)
        local ru = import('/moho64ui/reforged/locru.lua')
        local function has(text) return ru.Text(text) ~= nil end
        check("the title has a Russian text", has("Show Artillery Landing Area"), true)
        check("the tip has a Russian text", item and has(item.tip), true)
    end
    done()
end)
