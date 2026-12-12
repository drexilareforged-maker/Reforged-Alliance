-- (TEST ONLY: work/ui3/checks/run_test_ui3.ps1 -SimTest vet_sim.lua joins this to a scratch copy of the fixes'
-- SimCallbacks.lua; no build has it.) [ui3] 2026-12-11, Q3-ui3: what the veterancy bar test has the armies do (cheats on).
--   UI3Vet { army, bp, x, z, key, fractions = { ... } }   a unit of the army at (x, z); for each fraction its mass for the
--                              next level (the width of the level it is on) times it is credited as the balance rules
--                              credit a kill; Sync.UI3Vet[key] = { id = its entity id as text, t = its thresholds,
--                              level, mass } when done ({ none = true } where the balance rules are not on: a Vanilla game)
do
    local DoCallbackBeforeVetTest = DoCallback
    function DoCallback(name, data, units)
        if name == 'UI3Vet' and CheatsEnabled() and type(data) == 'table' then
            local u = CreateUnitHPR(data.bp, data.army, data.x, GetTerrainHeight(data.x, data.z), data.z, 0, 0, 0)
            if not Sync.UI3Vet then Sync.UI3Vet = {} end
            if not u or not u.ReforgedAddVetMass then
                Sync.UI3Vet[data.key] = { none = true, id = u and tostring(u:GetEntityId()) }
                return
            end
            -- (the thresholds are worked out by the first credit: one small one to start with)
            u:ReforgedAddVetMass(0.001)
            local t = u.ReforgedVetLevels
            if t then
                for _, f in data.fractions or {} do
                    local level = u.VeteranLevel or 0
                    local lo = level > 0 and t[level] or 0
                    local width = level < 5 and (t[level + 1] - lo) or t[5]
                    u:ReforgedAddVetMass(width * f)
                end
            end
            Sync.UI3Vet[data.key] = { id = tostring(u:GetEntityId()), t = t, level = u.VeteranLevel, mass = u.ReforgedVetMass }
            return
        end
        return DoCallbackBeforeVetTest(name, data, units)
    end
end
