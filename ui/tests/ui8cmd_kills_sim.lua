-- (TEST ONLY: run_test60.ps1 -SimTest ui8cmd_kills_sim.lua joins this to a scratch copy of the fixes' SimCallbacks.lua; no build
-- has it.) [ui8cmd] 2026-12-19: what the kills and radar tests have the armies do (cheats on).
--   CmdKills { army, bp, x, z, key, kills, safe }   a unit of the army at (x, z) whose KILLS statistic is `kills` (`safe`: it takes no
--                              damage, so that the player's commander does not shoot it);
--                              Sync.CmdKills[key] = { id = its entity id as text }
--   CmdMove { key, x, z }      the unit made as `key` is ordered to move to (x, z) (a move order in its queue for the order lines)
do
    local DoCallbackBeforeCmdKills = DoCallback
    local made = {}
    function DoCallback(name, data, units)
        if name == 'CmdKills' and CheatsEnabled() and type(data) == 'table' then
            local u = CreateUnitHPR(data.bp, data.army, data.x, GetTerrainHeight(data.x, data.z), data.z, 0, 0, 0)
            if not Sync.CmdKills then Sync.CmdKills = {} end
            if u and (data.kills or 0) > 0 then u:SetStat('KILLS', data.kills) end
            if u and data.safe then u:SetCanTakeDamage(false) end
            made[data.key] = u
            Sync.CmdKills[data.key] = { id = u and tostring(u:GetEntityId()) }
            return
        elseif name == 'CmdMove' and CheatsEnabled() and type(data) == 'table' then
            local u = made[data.key]
            if u and not u.Dead then IssueMove({ u }, { data.x, GetTerrainHeight(data.x, data.z), data.z }) end
            return
        end
        return DoCallbackBeforeCmdKills(name, data, units)
    end
end
