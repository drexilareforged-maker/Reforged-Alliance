-- [cmd] Reforged's self-destruct (ours, 2026-12-11; task AQ item 3). This file is a hook: the program reads it after
-- the game's /lua/ui/game/confirmunitdestroy.lua, which stays as it is. In a Reforged game the Self-Destruct key's
-- countdown goes through /moho64ui/reforged/selfdestruct.lua (the order's own selection, the countdown's checks,
-- Share on Defeat's commander rule; the simulation's half data/fixes-stock/hook/lua/selfdestruct.lua). A Vanilla game
-- keeps the game's own.
do
    local ConfirmUnitDestructionBeforeReforged = ConfirmUnitDestruction
    function ConfirmUnitDestruction()
        if import('/moho64ui/reforged/mode.lua').Vanilla() then
            return ConfirmUnitDestructionBeforeReforged()
        end
        return import('/moho64ui/reforged/selfdestruct.lua').Countdown()
    end
end
