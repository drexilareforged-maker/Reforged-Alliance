-- Reforged Interface: the pictures all factions share take the colour of the player's faction (ui_InterfaceSkin), and the look is on from the first
-- screen of the game on.
do
    local SetCurrentSkinBeforeReforgedInterface = SetCurrentSkin
    function SetCurrentSkin(skin)
        SetCurrentSkinBeforeReforgedInterface(skin)
        ReforgedInterfaceOn()
    end

    function ReforgedInterfaceOn()
        local ok, why = pcall(function()
            ConExecute("ui_InterfaceSkin " .. tostring(currentSkin() or 'uef'))
            ConExecute("ui_InterfaceLook /mods/Reforged-Interface/look")
        end)
        if not ok then WARN("Reforged Interface: " .. tostring(why)) end
    end
end
