-- [reforged-rules] (2026-12-11, builder fact) F-sim-374, 377 (clean-room sim.md group D), package "mobile-factories":
-- joined to the end of this unit's script in a Reforged game only. The Seraphim carrier builds through a factory of its own
-- (/lua/defaultunits.lua ReforgedExFacParent, kind 'carrier'), so it keeps moving and firing while it builds.
-- (the game's own class, XSS0303, is wrapped under its own name, so a later hook package that wraps XSS0303 builds on this one)
XSS0303 = import('/lua/defaultunits.lua').ReforgedExFacParent(XSS0303, 'carrier')
TypeClass = XSS0303
