-- [rules1] (2026-12-19, players' 15.12 #14) Reforged games only. A Novax satellite whose centre dies falls from where
-- it hangs (the original's rule, kept), and its crash was the game's "Air Crash" (the DeathImpact weapon: area damage
-- in a radius of 2; 1000 here after the balance rows, 3000 in the original), so a satellite parked over an enemy base
-- was a bomb for whoever killed its centre. Now its crash is given no damage: it falls where it is (with the package's
-- drift), lies as a wreck and hurts nothing. The falling package reads the crash from this weapon's Damage; the
-- balance rows have run by now (10-balance.lua).
ReforgedBlueprintStep('rules1: the Novax satellite\'s crash does no damage', function(bps)
    local bp = bps.Unit and bps.Unit['xea0002']
    if not bp then return end
    for _, w in bp.Weapon or {} do
        if w.Label == 'DeathImpact' then w.Damage = 0 end
    end
end)
