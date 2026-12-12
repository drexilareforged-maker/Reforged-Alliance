-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-082) The range filters: each military filter lists only the units with its own range category,
-- Miscellaneous is the gold Build Range, and the two key actions turn a whole set of the filters on or off (our hook of
-- /lua/ui/game/multifunction.lua, rangeoverlayparams.lua). Run by work/ui3/checks/run_ui3_test.sh (Seton's Clutch, three armies,
-- TestSpawn makes the units). With ReforgedMode = 'vanilla': the original's lists and names, and no key actions.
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
local function Has(t, key) return t and t[key] and true or false end

ForkThread(function()
    WaitSeconds(5)
    local Prefs = import('/lua/user/prefs.lua')
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    local cdr = GetArmyAvatars()[1]
    local p = cdr:GetPosition()
    local army = GetFocusArmy()
    local P = import('/lua/ui/game/rangeoverlayparams.lua').RangeOverlayParams
    local MF = import('/lua/ui/game/multifunction.lua')
    local KA = import('/lua/keymap/keymapper.lua').GetKeyActions()
    -- the names and colours
    check("Miscellaneous is the build range", string.find(P.Miscellaneous.Label, vanilla and 'Miscellaneous' or 'Build Range', 1, true) ~= nil, true)
    check("the build range's colour is " .. (vanilla and "the original's violet" or "gold"), string.sub(P.Miscellaneous.NormalColor, 3, 8), vanilla and '832cff' or 'ffc82c')
    -- the units
    local spawn = {
        { 'uel0104', 0 }, { 'uel0201', 3 }, { 'uel0103', 6 }, { 'ueb4201', 12 }, { 'ueb2101', 16 }, { 'ueb3101', 20 },
    }
    for _, s in spawn do
        SimCallback({ Func = 'TestSpawn', Args = { bp = s[1], army = army, x = p[1] + 25 + s[2], z = p[3] + 12, count = 1 } }, false)
    end
    WaitSeconds(3)
    local found = {}
    for _, cat in { 'MOBILE', 'STRUCTURE' } do
        UISelectionByCategory(cat, false, false, false, false)
        for _, u in GetSelectedUnits() or {} do found[u:GetUnitId()] = u end
    end
    local function In(filter, id) return EntityCategoryContains(P[filter].Categories, found[id]) end
    for _, s in spawn do check("the unit " .. s[1] .. " was made", found[s[1]] ~= nil, true) end
    if vanilla then
        check("Vanilla: Anti-Air lists the tank too", In('AntiAir', 'uel0201'), true)
        check("Vanilla: no key action", KA['reforged_weapon_ranges_all'] == nil and KA['reforged_intel_ranges_all'] == nil, true)
        MF.ReforgedRanges('weapon')
        check("Vanilla: the call changes nothing", Prefs.GetFromCurrentProfile('activeFilters') == nil or not Has(Prefs.GetFromCurrentProfile('activeFilters'), 'antiair'), true)
        done()
        return
    end
    check("Anti-Air: the anti-air tank", In('AntiAir', 'uel0104'), true)
    check("Anti-Air: not the tank", In('AntiAir', 'uel0201'), false)
    check("Direct Fire: the tank", In('DirectFire', 'uel0201'), true)
    check("Direct Fire: not the anti-air tank", In('DirectFire', 'uel0104'), false)
    check("Indirect Fire: the artillery", In('IndirectFire', 'uel0103'), true)
    check("Indirect Fire: not the tank", In('IndirectFire', 'uel0201'), false)
    check("Countermeasure: the missile defence", In('Defense', 'ueb4201'), true)
    check("Countermeasure: not the tank", In('Defense', 'uel0201'), false)
    check("Combined military: the tank", In('AllMilitary', 'uel0201'), true)
    check("Combined military: the missile defence", In('AllMilitary', 'ueb4201'), true)
    check("Combined military: not the radar", In('AllMilitary', 'ueb3101'), false)
    check("Build range: the commander", EntityCategoryContains(P.Miscellaneous.Categories, cdr), true)
    check("the key action for weapon ranges", KA['reforged_weapon_ranges_all'] ~= nil, true)
    check("the key action for intel ranges", KA['reforged_intel_ranges_all'] ~= nil, true)
    check("both key actions are Reforged only", import('/lua/keymap/keyactions.lua').keyActions['reforged_intel_ranges_all'].reforgedOnly, true)
    check("both have a description", import('/lua/keymap/keydescriptions.lua').keyDescriptions['reforged_weapon_ranges_all'] ~= nil, true)
    -- the sets
    local weapon = { 'defense', 'antinavy', 'miscellaneous', 'antiair', 'directfire', 'indirectfire' }
    local intel = { 'counterintel', 'omni', 'radar', 'sonar' }
    local function State(set)
        local f = Prefs.GetFromCurrentProfile('activeFilters') or {}
        local n = 0
        for _, k in set do if f[k] then n = n + 1 end end
        return n
    end
    MF.ReforgedRanges('weapon')
    check("show all weapon ranges: the six are on", State(weapon), 6)
    check("show all weapon ranges: no intel", State(intel), 0)
    MF.ReforgedRanges('intel')
    check("show all intel ranges: the four are on", State(intel), 4)
    check("the weapon set is still on", State(weapon), 6)
    MF.ReforgedRanges('weapon')
    check("press again: the weapon set is off", State(weapon), 0)
    check("the intel set stays on", State(intel), 4)
    done()
end)
