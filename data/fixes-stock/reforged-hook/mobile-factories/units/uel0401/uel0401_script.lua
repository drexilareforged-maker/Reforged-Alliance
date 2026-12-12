-- [reforged-rules] (2026-12-11, builder fact) F-sim-374, 376 (clean-room sim.md group D), package "mobile-factories":
-- joined to the end of this unit's script in a Reforged game only. The Fatboy builds through a factory of its own
-- (/lua/defaultunits.lua ReforgedExFacParent, kind 'fatboy'), so it keeps moving and firing while it builds.
-- (the game's own class, UEL0401, is wrapped under its own name, so a later hook package that wraps UEL0401 builds on this one)
UEL0401 = import('/lua/defaultunits.lua').ReforgedExFacParent(UEL0401, 'fatboy')
TypeClass = UEL0401
