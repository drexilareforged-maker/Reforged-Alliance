-- PR-82 (the game does not open on Ukrainian Windows: SetupUI's SetCurrentSkin set a LazyVar to nil): the skin setup
-- must come up whatever the skins table or the profile's skin holds. Front-end test:
--   run_test_ui3.ps1 -Frontend -StopAtDone -Test skin_fallback_pr82.lua   (a profile with skin = "default" tests SetupUI itself)
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1; LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local UIUtil = import('/lua/ui/uiutil.lua')
local skins = import('/lua/skins/skins.lua').skins
local Prefs = import('/lua/user/prefs.lua')

-- the profile the run was started with (run.ps1 -ProfileExtra 'skin = "default",' puts the stock game's failing value there)
LOG("TEST info profile skin at the start: " .. tostring(Prefs.GetFromCurrentProfile('skin')))
check("the colour set by the start is a colour", type(UIUtil.tooltipTitleColor()), "string")

-- 1. the stock 'default' skin: no tooltipTitleColor, tooltipBorderColor, factionFont (the case that failed at uiutil.lua(176))
local ok, why = pcall(UIUtil.SetCurrentSkin, 'default')
check("SetCurrentSkin('default') comes up", ok, true)
if not ok then LOG("TEST info " .. tostring(why)) end
check("  its tooltip colour is set", type(UIUtil.tooltipTitleColor()), "string")
check("  its faction font is set", type(UIUtil.factionFont()), "string")

-- 2. unknown names and wrong kinds of value
for _, v in { 'xyz', '', 5, true } do
    local ok2 = pcall(UIUtil.SetCurrentSkin, v)
    check("SetCurrentSkin(" .. tostring(v) .. ") comes up", ok2, true)
end
check("  (nil too)", (pcall(UIUtil.SetCurrentSkin, nil)), true)

-- 3. a skins table from somewhere else: not one skin has the tooltip colours, a skin lacks fonts, 'default' has nothing
local saved = {}
for name, s in skins do saved[name] = {} for k, v in s do saved[name][k] = v end end
for name, s in skins do s.tooltipTitleColor = nil; s.tooltipBorderColor = nil; s.factionFont = nil end
check("no skin has a tooltip colour: SetCurrentSkin('uef') comes up", (pcall(UIUtil.SetCurrentSkin, 'uef')), true)
check("  the tooltip colour is still a colour", type(UIUtil.tooltipTitleColor()), "string")
for k in skins.default do skins.default[k] = nil end
for _, name in {'uef', 'aeon', 'cybran', 'seraphim'} do for _, key in { 'bodyFont', 'fontColor', 'layouts', 'highlightColor' } do skins[name][key] = nil end end
check("an empty 'default' and thin skins: SetCurrentSkin('aeon') comes up", (pcall(UIUtil.SetCurrentSkin, 'aeon')), true)
check("  the body font is a string", type(UIUtil.bodyFont()), "string")
check("  the font colour is a string", type(UIUtil.fontColor()), "string")
local saved_uef = skins.uef
skins.uef = nil; skins.aeon = nil; skins.cybran = nil; skins.seraphim = nil; skins.default = nil
check("only an empty skins table: SetCurrentSkin('uef') comes up", (pcall(UIUtil.SetCurrentSkin, 'uef')), true)
check("  the tooltip colour is a string", type(UIUtil.tooltipTitleColor()), "string")
-- (put back what was there)
for name, s in saved do skins[name] = s end
UIUtil.SetCurrentSkin('uef')

LOG("TEST done: " .. failed .. " failed")
