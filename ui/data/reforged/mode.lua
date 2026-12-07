-- [supcom-fork] Reforged or Vanilla (ours, 2026-12-06; the user: "add a toggle into multiplayer and skirmish to play vanilla
-- FA without my additional scripts. So it will be reforged or vanilla"). The lobby's option ReforgedMode, 'reforged' (the
-- default) or 'vanilla'. In a Vanilla game Reforged's own additions to the interface are not made (the score board and
-- economy panel, reclaim labels, area reclaim, map painting, the attack-move and drone buttons, hotbuild, a queued unit's
-- orders, commander upgrades on one bar, the real game speed); the simulation's side takes none of their orders
-- (data/fixes-stock/hook/lua/SimCallbacks.lua) and plays the game's own AI, sharing and victory. FA Remastered's own
-- features (the new looks, the timeline, Report a Problem, the radial ping) and the online game's moderation stay.

-- Whether the game being played is a Vanilla one (false outside a game, and when its options don't say).
function Vanilla()
    local ok, info = pcall(function() return SessionGetScenarioInfo() end)
    return ok and type(info) == 'table' and type(info.Options) == 'table' and info.Options.ReforgedMode == 'vanilla' or false
end
