-- [U3] (bugs1, 2026-12-11; F-sim-401) Reforged's share hook of /lua/SimUtils.lua, Reforged games only (a Vanilla game
-- never reads reforged-hook). The game's own UpdateUnitCap, which the game's AIBrain.OnDefeat calls once a defeated army
-- is out, sets every army still in the game back to the starting unit cap (or, with the single-player switch
-- DoNotShareUnitCap, leaves them): so caps never grew, and a cap shared out before would be taken back at the next
-- defeat. Here it does nothing: the defeated army's cap is shared out as the lobby's ReforgedCapShare says by our
-- fixes' aibrain.lua (part 3), before its units are handed over.
do
    function UpdateUnitCap()
    end
end
