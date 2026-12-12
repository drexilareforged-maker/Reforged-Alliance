

-- (TEST ONLY: work/ui3/checks/run_test_ui3.ps1 -SimTest notify_sim.lua joins this to a scratch copy of the fixes'
-- SimCallbacks.lua; no build has it.) [ui3] 2026-12-11, Q3-ui3: what the Notify test has the armies do (cheats on).
--   UI3Enhance { army, enh, seconds }   the army's commander starts the upgrade `enh`, at a build rate that finishes it
--                                       in about `seconds`, with its mass and energy kept full meanwhile
--   UI3Build { army, bp, upgrade, key } on dry, flat ground near the army's start (its trees and rocks taken away), a tech 3 engineer of the army
--                                       starts `bp` (or, with `upgrade`, a tech 1 land factory starts its upgrade to
--                                       `bp`); tells Sync.UI3Notify[key] = { x, z } or { none = true }
--   UI3Cancel { army, bp }              the army's unfinished `bp`s destroyed (their builders stopped first)
do
    local spots = {}  -- where the builds stand, kept apart
    local function Spot(army, r)
        local sx, sz = ArmyBrains[army]:GetArmyStartPos()
        local size = ScenarioInfo.size or { 1024, 1024 }
        for ring = 2, 30 do
            local n = ring * 6
            for k = 0, n - 1 do
                local a = k * 2 * math.pi / n
                local x, z = sx + math.cos(a) * ring * 12, sz + math.sin(a) * ring * 12
                local ok = x > r + 8 and z > r + 8 and x < size[1] - r - 8 and z < size[2] - r - 8
                for _, p in spots do
                    if ok and (x - p[1]) * (x - p[1]) + (z - p[2]) * (z - p[2]) < (r + p[3] + 6) * (r + p[3] + 6) then ok = false end
                end
                if ok then
                    local h = GetTerrainHeight(x, z)
                    for xx = x - r, x + r, 3 do
                        for zz = z - r, z + r, 3 do
                            local t = GetTerrainHeight(xx, zz)
                            if GetSurfaceHeight(xx, zz) > t + 0.01 or math.abs(t - h) > 1.5 then ok = false end
                        end
                    end
                end
                if ok then
                    -- (the trees and rocks there taken away: Seton's Clutch has few clear spots this big)
                    for _, p in GetReclaimablesInRect(Rect(x - r - 2, z - r - 2, x + r + 2, z + r + 2)) or {} do
                        if IsProp(p) and not p:BeenDestroyed() then p:Destroy() end
                    end
                    table.insert(spots, { x, z, r })
                    return x, z
                end
            end
        end
    end

    local DoCallbackBeforeNotifyTest = DoCallback
    function DoCallback(name, data, units)
        if not CheatsEnabled() or type(data) ~= 'table' then return DoCallbackBeforeNotifyTest(name, data, units) end
        if name == 'UI3Enhance' then
            local brain = ArmyBrains[data.army]
            local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
            if not cdr then return end
            local e = cdr:GetBlueprint().Enhancements[data.enh]
            if e and e.BuildTime then cdr:SetBuildRate(e.BuildTime / (data.seconds or 30)) end
            IssueClearCommands({ cdr })
            IssueScript({ cdr }, { TaskName = 'EnhanceTask', Enhancement = data.enh })
            ForkThread(function()
                for i = 1, 10 * ((data.seconds or 30) + 20) do
                    if cdr:BeenDestroyed() then return end
                    brain:GiveResource('MASS', 2000)
                    brain:GiveResource('ENERGY', 20000)
                    WaitTicks(1)
                end
            end)
            return
        elseif name == 'UI3Build' then
            Sync.UI3Notify = Sync.UI3Notify or {}
            local x, z = Spot(data.army, data.upgrade and 10 or 16)
            if not x then
                Sync.UI3Notify[data.key] = { none = true }
                return
            end
            if data.upgrade then
                local f = CreateUnitHPR('ueb0101', data.army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
                IssueUpgrade({ f }, data.bp)
            else
                local eng = CreateUnitHPR('uel0309', data.army, x - 14, GetTerrainHeight(x - 14, z), z, 0, 0, 0)
                IssueBuildMobile({ eng }, { x, GetTerrainHeight(x, z), z }, data.bp, {})
            end
            Sync.UI3Notify[data.key] = { x = x, z = z }
            return
        elseif name == 'UI3Cancel' then
            local list = ArmyBrains[data.army]:GetListOfUnits(categories.ALLUNITS, false) or {}
            local doomed = {}
            for _, u in list do
                if not u:BeenDestroyed() and u:GetBlueprint().BlueprintId == data.bp and u:GetFractionComplete() < 1 then
                    table.insert(doomed, u)
                end
            end
            local builders = {}
            for _, u in list do
                if not u:BeenDestroyed() and u.GetFocusUnit then
                    local f = u:GetFocusUnit()
                    for _, d in doomed do
                        if f == d then table.insert(builders, u) end
                    end
                end
            end
            if table.getn(builders) > 0 then IssueClearCommands(builders) end
            for _, d in doomed do d:Destroy() end
            return
        end
        return DoCallbackBeforeNotifyTest(name, data, units)
    end
end
