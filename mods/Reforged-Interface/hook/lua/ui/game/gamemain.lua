-- Reforged Interface: the look goes on at the game's start, after the game's own hook took the last game's away (ui_InterfaceLook 0); the one score table
-- in the mod's form (/moho64ui/reforged/scoretable.lua, UseWide).
do
    local CreateUIBeforeReforgedInterface = CreateUI
    function CreateUI(isReplay)
        local ok, why = pcall(function()
            import('/moho64ui/reforged/scoretable.lua').UseWide('/mods/Reforged-Interface/textures/ui/common/signs/', import('/lua/ui/uiutil.lua').bodyColor())
            import('/moho64ui/reforged/hud.lua').UseOwnEconomyPanel()
        end)
        if not ok then WARN("Reforged Interface: the score table: " .. tostring(why)) end
        CreateUIBeforeReforgedInterface(isReplay)
    end

    local OnFirstUpdateBeforeReforgedInterface = OnFirstUpdate
    function OnFirstUpdate()
        OnFirstUpdateBeforeReforgedInterface()
        import('/lua/ui/uiutil.lua').ReforgedInterfaceOn()
    end
end
