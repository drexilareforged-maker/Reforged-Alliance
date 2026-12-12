-- [reforged-weapons] (2026-12-11, builder tgt) TIFMissileNukeCDR: the tactical missile flight, kind 'nuke' (the UEF commander's tactical nuke; clean-room
-- sim.md F-sim-359), a Reforged hook (package "flight": joined to the end of /projectiles/TIFMissileNukeCDR/TIFMissileNukeCDR_Script.lua, only in
-- a Reforged game). The flight is the package's Projectile.lua.
TypeClass = import('/lua/sim/Projectile.lua').ReforgedTacticalFlight(TypeClass, 'nuke')
