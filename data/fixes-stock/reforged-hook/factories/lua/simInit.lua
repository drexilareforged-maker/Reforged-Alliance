-- [supcom-fork] (2026-12-11, builder fact) HQ and support factories (a Reforged hook, package "factories": joined to the
-- end of /lua/simInit.lua only in a Reforged game; the sim's half is the package's /lua/sim/Unit.lua). Before anything of
-- the session's begins, the game's AddBuildRestriction and RemoveBuildRestriction are kept track of (so the lobby's and
-- the map's restrictions stay as they are, and a lifted one never lifts the HQ rule); once it has begun, every army's
-- support factories are restricted as its HQs allow.
--
-- (TODO 214) Every second the interface is told which of the units a commander's engineering suites add its own army may not
-- build now (Sync.ReforgedArmyRestricted, the ids in one text), so that the build menu of a commander with a suite under
-- way does not offer them (/moho64ui/reforged/futurebuild.lua). Only read, never changed; GetFocusArmy is this client's
-- own, and the Sync table goes to this client's interface alone. Told each time, so that a loaded game has it too.
do
    local function TellRestricted()
        local ids = EntityCategoryGetUnitList(categories.BUILTBYTIER2COMMANDER + categories.BUILTBYTIER3COMMANDER) or {}
        table.sort(ids)
        while true do
            WaitSeconds(1)
            local focus = GetFocusArmy()
            if focus > 0 then
                local no = {}
                for _, id in ids do
                    if IsBuildRestricted(focus, id) then table.insert(no, id) end
                end
                Sync.ReforgedArmyRestricted = table.concat(no, ' ')
            end
        end
    end

    local BeginSessionBeforeFactories = BeginSession
    function BeginSession()
        local UnitModule = import('/lua/sim/Unit.lua')
        UnitModule.ReforgedFactoriesInstall()
        BeginSessionBeforeFactories()
        UnitModule.ReforgedFactoriesBegin()
        ForkThread(TellRestricted)
    end
end
