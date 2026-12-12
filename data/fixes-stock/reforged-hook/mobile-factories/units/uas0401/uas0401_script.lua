-- [reforged-rules] (2026-12-11, builder fact) F-sim-374, 378 (clean-room sim.md group D), package "mobile-factories":
-- joined to the end of this unit's script in a Reforged game only. The Tempest builds through a factory of its own
-- (/lua/defaultunits.lua ReforgedExFacParent, kind 'tempest'), so it keeps moving and firing while it builds.
-- (the game's own class, UAS0401, is wrapped under its own name, so a later hook package that wraps UAS0401 builds on this one)
UAS0401 = import('/lua/defaultunits.lua').ReforgedExFacParent(UAS0401, 'tempest')
TypeClass = UAS0401
