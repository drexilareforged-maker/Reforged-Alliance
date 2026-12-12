-- [reforged-rules] (2026-12-11, builder fact) F-sim-374, 377 (clean-room sim.md group D), package "mobile-factories":
-- joined to the end of this unit's script in a Reforged game only. The Atlantis builds through a factory of its own
-- (/lua/defaultunits.lua ReforgedExFacParent, kind 'carrier'), so it keeps moving and firing while it builds.
-- (the game's own class, UES0401, is wrapped under its own name, so a later hook package that wraps UES0401 builds on this one)
UES0401 = import('/lua/defaultunits.lua').ReforgedExFacParent(UES0401, 'carrier')
TypeClass = UES0401
