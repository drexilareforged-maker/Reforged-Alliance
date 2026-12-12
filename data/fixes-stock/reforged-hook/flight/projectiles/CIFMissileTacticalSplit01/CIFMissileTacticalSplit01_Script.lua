-- [reforged-weapons] (2026-12-11, builder tgt) CIFMissileTacticalSplit01: the children of a Cybran tactical missile shot down (clean-room
-- sim.md F-sim-360), a Reforged hook (package "flight": joined to the end of /projectiles/CIFMissileTacticalSplit01/CIFMissileTacticalSplit01_Script.lua, only
-- in a Reforged game). The split itself and the children's flight are the package's Projectile.lua.
TypeClass = import('/lua/sim/Projectile.lua').ReforgedSplitChild(TypeClass)
