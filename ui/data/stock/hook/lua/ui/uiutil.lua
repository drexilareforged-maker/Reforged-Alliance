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
