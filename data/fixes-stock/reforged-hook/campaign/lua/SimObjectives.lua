-- [camp3] (2026-12-18, builder camp3; players' report PR-89) A Reforged hook (package "campaign": joined to the end of
-- /lua/SimObjectives.lua only in a Reforged game). Each mobile factory of a Reforged game (the carriers, the Fatboy, the
-- Atlantis, the Tempest, the CZAR; rules/53-mobile-factories.lua) has a hidden factory structure of its own, the
-- EXTERNALFACTORYUNIT helper, which the unit's death destroys (it is not killed). A mission that lists the enemy's
-- FACTORY * STRUCTURE units for a KillOrCapture objective (X1CA_003 mission 1: the Seraphim naval base, listed with
-- GetListOfUnits) took in the two helpers of the Seraphim carriers: the objective's arrow hung over the carriers' sterns,
-- and the two targets were never counted, as a destroyed unit does not fire its death trigger, so the objective could
-- not be finished. The helpers are not part of what the mission's author listed (Vanilla has none): they are taken out
-- of the target list, and the count (Target.total) with them.
do
    local KillOrCaptureOfGame = KillOrCapture

    function KillOrCapture(Type, Complete, Title, Description, Target)
        if type(Target) == 'table' and type(Target.Units) == 'table' then
            local keep = {}
            for _, unit in Target.Units do
                if not (unit and not unit:BeenDestroyed() and EntityCategoryContains(categories.EXTERNALFACTORYUNIT, unit)) then
                    table.insert(keep, unit)
                end
            end
            Target.Units = keep
        end
        return KillOrCaptureOfGame(Type, Complete, Title, Description, Target)
    end
end
