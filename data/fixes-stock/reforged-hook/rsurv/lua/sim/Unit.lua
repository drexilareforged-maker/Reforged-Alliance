-- Reforged Survival (ours, 2026-12-20; builder rsurv1): no radar of any kind. In a game with the lobby's option ReforgedRSurvival
-- 'on', every unit has its radar, sonar and omni switched off for good, whatever turns intel on or off later (the reason 'rsurv'
-- is never cleared: the intel package's reasons, reforged-hook/intel). Plain sight stays. Package "rsurv", joined to the end of
-- /lua/sim/Unit.lua in a Reforged game only, after the intel package; the mode off: nothing changes.
do
    local UnitBeforeRSurv = Unit
    local Banned = { 'Radar', 'Sonar', 'Omni' }

    Unit = Class(UnitBeforeRSurv) {
        SetupIntel = function(self)
            local ok = UnitBeforeRSurv.SetupIntel(self)
            local info = rawget(_G, 'ScenarioInfo')
            if info and info.Options and info.Options.ReforgedRSurvival == 'on' and self.ReforgedIntelOff then
                for _, k in Banned do self:DisableUnitIntel(k, 'rsurv') end
            end
            return ok
        end,
    }
end
