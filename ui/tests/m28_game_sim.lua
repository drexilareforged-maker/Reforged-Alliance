
-- (for m28_game.lua, M28 built in, 2026-12-29) joined to the end of the game's simInit.lua. The game option TestM28 says what the setup was:
--   'in'        an army has an M28 key, on a skirmish map, and the folder is there: the mod is in the game, last, its options typed
--   'fallback'  an M28 key without the folder: another AI plays
--   'out'       no M28 key: nothing of M28 is in the game, whatever the setup held
--   'own'       no M28 key, a player's own copy (its uid begins fnewm028-) in the mod list: left as it is, with its options
-- TestM28Options 'key=type value;...': what the simulation must have got. TestM28Restricted 'id=true;id=nil;...'.
do
    local OURS = '7b0d2c54-1f7e-4c1b-9a35-m28reforged332'
    local failed = 0
    local function check(what, got, want)
        local ok = tostring(got) == tostring(want)
        if not ok then failed = failed + 1 end
        LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(got) .. (ok and '' or ', want ' .. tostring(want)))
    end
    local BeginSessionBeforeTest = BeginSession
    function BeginSession()
        BeginSessionBeforeTest()
        local o = ScenarioInfo.Options
        local expect = o.TestM28
        if not expect then return end
        local ours, own, last = 0, 0, false
        for _, m in __active_mods do
            last = m.uid
            if m.uid == OURS then
                ours = ours + 1
                check('the entry', m.name .. ' ' .. type(m.version) .. ' ' .. tostring(m.version) .. ' ' .. m.author .. ' ' .. m.location .. ' ' .. tostring(m.enabled) .. ' ' .. tostring(m.ui_only),
                    'M28AI number 332 maudlin27 /mods/M28AI-Reforged true false')
            elseif string.sub(m.uid, 1, 8) == 'fnewm028' then own = own + 1 end
        end
        check('our mod in the game', ours, expect == 'in' and 1 or 0)
        check('the player\'s own copy in the game', own, expect == 'own' and 1 or 0)
        if expect == 'in' then check('our mod is the last', last, OURS) end
        for key, want in string.gfind(o.TestM28Options or '', '([%w]+)=([^;]+)') do check('option ' .. key, type(o[key]) .. ' ' .. tostring(o[key]), want) end
        if expect == 'out' or expect == 'fallback' then
            local left = {}
            for k in o do if string.sub(k, 1, 3) == 'M28' then table.insert(left, k) end end
            check('no M28 option in the game', table.concat(left, ' '), '')
        end
        if expect ~= 'own' then
            check('the list of forbidden units is there', type(ScenarioInfo.M28Restricted), expect == 'in' and 'table' or 'nil')
            for id, want in string.gfind(o.TestM28Restricted or '', '([%w_]+)=([^;]+)') do check('forbidden ' .. id, (ScenarioInfo.M28Restricted or {})[id], want) end
        end
        local reforged = o.ReforgedMode ~= 'vanilla'
        for _, w in __blueprints.uab4201.Weapon do
            if w.Label == 'AntiMissile' then check('range category of the Aeon missile defence', w.RangeCategory, (expect == 'in' or not reforged) and 'UWRC_Countermeasure' or 'UWRC_Undefined') end
        end
        if reforged then
            for id, want in { uel0401f = 'LAND', uaa0310f = 'AIR', uas0303f = 'NAVALCARRIER', urs0303f = 'NAVALCARRIER', xss0303f = 'NAVALCARRIER' } do
                local has = {}
                for _, c in __blueprints[id].Categories do if c == 'LAND' or c == 'AIR' or c == 'NAVALCARRIER' then table.insert(has, c) end end
                check('the module ' .. id, table.concat(has, ' '), expect == 'in' and want or '')
                if expect == 'in' then check('the category itself', EntityCategoryContains(categories[want] * categories.EXTERNALFACTORYUNIT, id), true) end
            end
            local e = __blueprints.uel0001.Enhancements
            check('UEF nano-repair', tostring(e.DamageStabilization.Slot) .. ' ' .. tostring(e.DamageStabilization.Icon) .. ' ' .. tostring(e.DamageStabilization.Name ~= nil) .. ' '
                .. tostring(e.DamageStabilizationRemove.Prerequisite) .. ' ' .. table.getn(e.DamageStabilization.ShowBones or {}) .. ' ' .. table.getn(e.DamageStabilization.UpgradeEffectBones or {}) .. ' '
                .. table.getn(e.DamageStabilization.UpgradeUnitAmbientBones or {}) .. ' ' .. table.getn(e.DamageStabilizationRemove.HideBones or {}), 'LCH dsu true DamageStabilization 1 4 1 1')
        end
        ForkThread(function()
            WaitSeconds(12)
            for i, b in ArmyBrains do
                local setup = ScenarioInfo.ArmySetup[b.Name]
                local units = b:GetListOfUnits(categories.ALLUNITS, false) or {}
                local u = units[1]
                LOG('TEST info army ' .. i .. ' ' .. tostring(b.Nickname) .. ' key ' .. tostring(setup and setup.AIPersonality) .. ' cheat ' .. tostring(b.CheatEnabled) .. ' reforged AI ' .. tostring(b.SC64Reforged) .. ' units ' .. table.getn(units)
                    .. ' UnitId ' .. type(u and u.UnitId) .. ' ' .. tostring(u and u.UnitId) .. ' EntityId ' .. type(u and u.EntityId) .. ' ' .. tostring(u and u.EntityId) .. ' of ' .. type(u and u:GetEntityId()))
                if expect == 'fallback' and setup and not setup.Human and not setup.Civilian then
                    check('army ' .. i .. ' is played by', setup.AIPersonality .. ' ' .. tostring(b.SC64Reforged), reforged and 'reforged_advanced true' or 'adaptive nil')
                end
                if expect == 'in' and u then check('its ids', tostring(u.UnitId) .. ' ' .. tostring(u.EntityId), u:GetBlueprint().BlueprintId .. ' ' .. tostring(u:GetEntityId())) end
            end
            if expect == 'in' and reforged then
                local b = ArmyBrains[2]
                local x, z = b:GetArmyStartPos()
                for _, id in { 'uel0401', 'uaa0310' } do
                    local u = CreateUnitHPR(id, 2, x + 12, GetTerrainHeight(x + 12, z), z, 0, 0, 0)
                    WaitTicks(5)
                    local f = u.ReforgedExternalFactory
                    check('the module of ' .. id .. ' names its unit', f and f.Parent == u and f.ReforgedParent == u, true)
                    u:Destroy()
                end
            end
            -- (paused before they ever built: the original's scripts stopped on an error in the first three; read the log for it)
            if expect == 'in' then
                local x, z = ArmyBrains[2]:GetArmyStartPos()
                for _, id in { 'urb0103', 'urb0203', 'urb0303' } do
                    local u = CreateUnitHPR(id, 2, x - 20, GetTerrainHeight(x - 20, z), z, 0, 0, 0)
                    check(id .. ' stops its arms without having any', pcall(function() u:StopArmsMoving() end), true)
                    u:Destroy()
                end
            end
            -- what every PC gets the same: words for all, for army 1's team, for army 2's team, for army 1 alone, for army 2's enemies
            if expect == 'in' then
                Sync.AIChat = Sync.AIChat or {}
                local me = ArmyBrains[2].Nickname
                for _, g in { 'all', 'allies', 'enemies', 1, 2 } do table.insert(Sync.AIChat, { group = g, text = '<LOC tooltipui0098>x test ' .. g, sender = me }) end
                -- (the taunts by the army's number, as M28 sends its lines)
                for _, t in { 28, 81 } do table.insert(Sync.AIChat, { group = 'all', text = '/' .. t, sender = 2 }) end
                Sync.Voice = Sync.Voice or {}
                for _, r in { { Cue = 'T_all', Bank = 'XGG' }, { Cue = 'T_one', Bank = 'XGG', Army = 1 }, { Cue = 'T_two', Bank = 'XGG', Army = 2 } } do table.insert(Sync.Voice, r) end
            end
            WaitTicks(5)
            LOG('TEST sim done: ' .. failed .. ' failed')
        end)
    end
end
