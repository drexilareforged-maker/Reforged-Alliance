-- Reforged Portraits: the holograms go on at the game's start, after the game's own hook took the last game's away (ui_UnitHolograms 0).
do
    local OnFirstUpdateBeforeReforgedPortraits = OnFirstUpdate
    function OnFirstUpdate()
        OnFirstUpdateBeforeReforgedPortraits()
        local ok, why = pcall(function()
            ConExecute("ui_UnitHolograms 1")
        end)
        if not ok then WARN("Reforged Portraits: " .. tostring(why)) end
    end
end
