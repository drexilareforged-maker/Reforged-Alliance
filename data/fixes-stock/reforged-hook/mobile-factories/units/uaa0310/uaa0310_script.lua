-- [reforged-rules] (2026-12-11, builder fact) F-sim-374, 377 (clean-room sim.md group D), package "mobile-factories":
-- joined to the end of this unit's script in a Reforged game only. The CZAR builds through a factory of its own
-- (/lua/defaultunits.lua ReforgedExFacParent, kind 'carrier'), so it keeps moving and firing while it builds.
-- (the game's own class, UAA0310, is wrapped under its own name, so a later hook package that wraps UAA0310 builds on this one)
UAA0310 = import('/lua/defaultunits.lua').ReforgedExFacParent(UAA0310, 'carrier')
TypeClass = UAA0310
