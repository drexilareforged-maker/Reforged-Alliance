-- [supcom-fork] ([ui-58 follow-up] 2026-12-11) The input-modal dialogs that hear Escape themselves (MakeInputModal
-- with an Escape function: the Options' Cancel, a question's No, the mod manager's and the replay list's Cancel),
-- newest last, for uimain.lua's EscapeHandler (our hook there). This file is a hook: the program reads it after the
-- game's /lua/ui/uiutil.lua, which stays as it is.
local MakeInputModalBeforeReforged = MakeInputModal
local reforgedEscapeModals = {}

function MakeInputModal(control, onEnterFunc, onEscFunc)
    MakeInputModalBeforeReforged(control, onEnterFunc, onEscFunc)
    if control and onEscFunc then table.insert(reforgedEscapeModals, control) end
end

-- the newest such dialog still up, or nil
function ReforgedEscapeModalUp()
    for i = table.getn(reforgedEscapeModals), 1, -1 do
        local c = reforgedEscapeModals[i]
        if c and not IsDestroyed(c) then return c end
        table.remove(reforgedEscapeModals, i)
    end
    return nil
end

-- [ukstart] (ours, 2026-12-18; PR-82) The menus must always come up. The game's SetCurrentSkin sets every skin value
-- from skins[skin] or else skins['default'], and a LazyVar's Set(nil) raises: on two players' PCs (Windows uk-UA, a
-- Russian game copy, loc_RU.scd) it raised at uiutil.lua(176) for tooltipTitleColor, uimain.SetupUI failed and the game
-- ended on a black window. The game's own 'default' skin has no tooltipTitleColor, tooltipBorderColor or factionFont
-- (any other skin carries them), so any run that reaches SetCurrentSkin with 'default' (a profile's saved skin) or with a
-- skins file that lacks a value stops there. Before the game's function runs: the skins table is mended (every value it
-- reads, from the game's own values, put into 'default' where missing; a missing 'uef' is 'default'), and 'default'
-- is taken as 'uef' (it "is not really a skin", as the game's RotateSkin has it). Both modes (a start failure). The first
-- call logs the skins file, the skin, the language and the loc folders once, for a report.
do
    local stock = {  -- the game's values (its uef skin, its 'default'), for any a skins file lacks
        tooltipTitleColor = "FF004142", tooltipBorderColor = "FF7392a5", factionFont = "Zeroes Three",
        buttonFont = "Zeroes Three", dialogButtonFont = "Zeroes Three", bodyFont = "Arial", fixedFont = "Arial",
        titleFont = "Zeroes Three", fontColor = "FFbadbdb", bodyColor = "FF6FA" .. "FA" .. "F", fontOverColor = "FFFFFFFF",
        fontDownColor = "FF1a3c28", dialogCaptionColor = "FFbadbdb", dialogColumnColor = "FF6FA" .. "FA" .. "F",
        dialogButtonColor = "FF69AB4D", highlightColor = "FF7FA8A4", disabledColor = "FF47555a",
        panelColor = "FF4A5D6B", transparentPanelColor = "AA4A5D6B", consoleBGColor = "BB008080",
        consoleFGColor = "white", consoleTextBGColor = "80000000", menuFontSize = 18,
        texturesPath = "/textures/ui/common", imagerMesh = "/meshes/game/map-border_mesh",
    }
    local function Mend()
        local ok, mod = pcall(import, '/lua/skins/skins.lua')
        if not ok or type(mod) ~= 'table' then return false end
        if type(mod.skins) ~= 'table' then mod.skins = {} end
        local skins = mod.skins
        if type(skins.default) ~= 'table' then skins.default = {} end
        local d = skins.default
        local filled = ''
        for key, value in stock do
            if d[key] == nil then d[key] = value; filled = filled .. ' ' .. key end
        end
        if type(d.layouts) ~= 'table' then d.layouts = { "bottom", "left", "right" }; filled = filled .. ' layouts' end
        if type(skins.uef) ~= 'table' then skins.uef = d; filled = filled .. ' (uef)' end
        return true, filled
    end

    local logged = false
    local SetCurrentSkinStock = SetCurrentSkin
    -- (the skins file as the engine holds it: its size and time, the archive this very file came from, the skins in it)
    local function LogSetup(asked, skin, filled)
        local where = '?'
        local ok, info = pcall(DiskGetFileInfo, '/lua/skins/skins.lua')
        if ok and type(info) == 'table' then where = 'size ' .. tostring(info.SizeBytes) .. ' time ' .. tostring(info.LastWriteTime) end
        local ok2, src = pcall(function() return debug.getinfo(SetCurrentSkinStock, 'S').source end)
        if ok2 then where = where .. ', uiutil.lua from ' .. tostring(src) end
        local names = ''
        local ok3, mod = pcall(import, '/lua/skins/skins.lua')
        if ok3 and type(mod) == 'table' and type(mod.skins) == 'table' then
            for name in mod.skins do names = names .. ' ' .. tostring(name) end
        end
        local folders = ''
        if DiskFindFiles then
            local ok, found = pcall(DiskFindFiles, '/loc', '*strings_db.lua')
            if ok and type(found) == 'table' then
                for _, f in found do folders = folders .. ' ' .. tostring(f) end
            end
        end
        local choice = ''
        pcall(function() choice = tostring(GetPreference('options_overrides.language', '')) end)
        LOG("Reforged: skin setup: skin asked " .. tostring(asked) .. ", used " .. tostring(skin) .. ", skins file "
            .. where .. ", skins:" .. names .. ", missing in 'default' (filled in):" .. tostring(filled) .. ", language "
            .. tostring(__language) .. " (chosen: '" .. choice .. "'), loc files:" .. folders)
    end

    function SetCurrentSkin(skin)
        local asked = skin
        if skin == 'default' then skin = 'uef' end
        local _, filled = Mend()
        if not logged then
            logged = true
            pcall(LogSetup, asked, skin, filled)
        end
        local ok, why = pcall(SetCurrentSkinStock, skin)
        if ok then return end
        WARN("Reforged: SetCurrentSkin(" .. tostring(asked) .. ") failed, the 'uef' skin is used: " .. tostring(why))
        Mend()
        SetCurrentSkinStock('uef')
    end
end

-- [ui3] (ours, 2026-12-12; ui.md F-ui-091) Use Factional Interface Text Colour. The game's own skin gives each faction its text colours
-- (SetCurrentSkin); with the option Off (a Reforged game) the default skin's text colours are used for every faction.
-- On (the default) is the game as it is. ReforgedFactionText(value) applies a change of the row at once.
do
    local factionText = nil   -- the row's value as the Options last said it; nil: read the profile
    local function Wanted()
        if factionText ~= nil then return factionText end
        local ok, v = pcall(function() return import('/lua/user/prefs.lua').GetOption('reforged_faction_text') end)
        if ok and (v == 0 or v == false) then return 0 end
        return 1
    end
    local SetCurrentSkinBeforeText = SetCurrentSkin
    function SetCurrentSkin(skin)
        SetCurrentSkinBeforeText(skin)
        pcall(function()
            if Wanted() ~= 0 or import('/moho64ui/reforged/mode.lua').Vanilla() then return end
            local d = import('/lua/skins/skins.lua').skins['default']
            fontColor:Set(d.fontColor)
            bodyColor:Set(d.bodyColor)
            fontOverColor:Set(d.fontOverColor)
            if d.fontDownColor then fontDownColor:Set(d.fontDownColor) end
        end)
    end
    function ReforgedFactionText(value)
        factionText = value
        pcall(function() SetCurrentSkin(currentSkin()) end)
    end
end

-- [wishes1] (ours, 2026-12-19; PR-115 "translate the description of the new settings") In a game whose language is Russian
-- the game's LOC is given our table of Russian texts to look in first (/moho64ui/reforged/locru.lua: the texts of the settings,
-- tooltips and lobby options we added, which the game's own strings file cannot hold). Both modes (a text only; the game's own
-- texts are still the game's). Other languages: nothing happens.
do
    local ok, why = pcall(function() import('/moho64ui/reforged/locru.lua').Install({ valueTags = true }) end)
    if not ok then WARN("Reforged: Russian texts: " .. tostring(why)) end
end
