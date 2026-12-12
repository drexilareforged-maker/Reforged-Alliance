-- [supcom-fork] (2026-12-11, builder fact) HQ and support factories (a Reforged hook, package "factories": joined to the
-- end of /lua/simInit.lua only in a Reforged game; the sim's half is the package's /lua/sim/Unit.lua). Before anything of
-- the session's begins, the game's AddBuildRestriction and RemoveBuildRestriction are kept track of (so the lobby's and
-- the map's restrictions stay as they are, and a lifted one never lifts the HQ rule); once it has begun, every army's
-- support factories are restricted as its HQs allow.
do
    local BeginSessionBeforeFactories = BeginSession
    function BeginSession()
        local UnitModule = import('/lua/sim/Unit.lua')
        UnitModule.ReforgedFactoriesInstall()
        BeginSessionBeforeFactories()
        UnitModule.ReforgedFactoriesBegin()
    end
end
