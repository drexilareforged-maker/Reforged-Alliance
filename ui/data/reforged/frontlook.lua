-- The mod "Reforged Interface" in the front end (ours, 2027-01-01, TODO 366). The game loads the mods of the interface with a battle only; the main menu,
-- the campaign's pages and the lists of saved games and replays come before one. So the look and the writing's colours are put on here, when the player has
-- the mod on, and taken away when not (the program keeps its looks from one game to the next). Called from our hook of /lua/ui/uimain.lua, SetupUI.
local UID = '6e0f7f7c-52a1-4f0b-9a1d-0c5d1f3be366'

State = { on = false }

-- before the game chooses its skin: the colours
function Before()
    State.on = false
    local ok, why = pcall(function()
        local mods = import('/lua/mods.lua')
        local mod = mods.GetSelectedMods()[UID] and mods.AllMods()[UID]
        if not mod then return end
        local folder = mod.location
        if not DiskGetFileInfo(folder .. '/look/look.txt') then return end
        doscript(folder .. '/hook/lua/skins/skins.lua', import('/lua/skins/skins.lua'))
        -- (the faction's colour follows the skin: the campaign's briefing takes the chosen faction's)
        local UIUtil = import('/lua/ui/uiutil.lua')
        local SetCurrentSkinBefore = UIUtil.SetCurrentSkin
        UIUtil.SetCurrentSkin = function(skin)
            SetCurrentSkinBefore(skin)
            ConExecute("ui_InterfaceSkin " .. (skin == 'default' and 'uef' or tostring(skin or 'uef')))
        end
        State.on = folder
    end)
    if not ok then WARN("Reforged Interface: the main menu keeps the game's own look: " .. tostring(why)) end
end

-- after it: the pictures
function After()
    if State.on then
        ConExecute("ui_InterfaceLook " .. State.on .. "/look")
    else
        ConExecute("ui_InterfaceLook 0")
    end
end
