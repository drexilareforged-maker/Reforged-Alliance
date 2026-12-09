-- [supcom-fork] The Reforged AI is out of this build (2026-12-08, the user: "our reforged ai is broken and causing the
-- game to crash after sometime ... remove the reforged AI for now. We will bring it back once fixed").
-- This file's presence is the switch: data/fixes-stock/hook/lua/aibrain.lua then plays the game's own AI for every
-- Reforged key and lets no AI take over a player who leaves, and ui/data/stock/hook/lua/ui/lobby/aitypes.lua lists only
-- the game's own AIs. Only release snapshots carry it; the development source does not. Delete it to bring the AI back.
Out = true
