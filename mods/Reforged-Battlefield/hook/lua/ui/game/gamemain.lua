-- Reforged Battlefield: the look goes on at the game's start, after the game's own hook took the last game's away (ui_BattlefieldLook 0).
do
    local OnFirstUpdateBeforeReforgedBattlefield = OnFirstUpdate
    function OnFirstUpdate()
        OnFirstUpdateBeforeReforgedBattlefield()
        import('/lua/ui/uiutil.lua').ReforgedBattlefieldOn()
    end
end
