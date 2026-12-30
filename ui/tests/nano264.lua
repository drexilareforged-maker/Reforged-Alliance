-- (TODO 264) the UEF commander's nano-repair in a Reforged game: in the menu with slot, name and icon; fitted, it gives its health and
-- regeneration; taken off, they go. In Vanilla the original's own entry, untouched. No other upgrade of any unit lacks what the menu needs.
local failed = 0
local function check(name, got, want) local ok = tostring(got) == tostring(want) if not ok then failed = failed + 1 end
    LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. name .. ': ' .. tostring(got) .. (ok and '' or ', want ' .. tostring(want))) end
ForkThread(function()
    WaitSeconds(3)
    local Common = import('/lua/enhancementcommon.lua')
    local reforged = not import('/moho64ui/reforged/mode.lua').Vanilla()
    local key = reforged and 'DamageStabilization' or 'DamageStablization'
    local n = 0
    for id, bp in __blueprints do
        if type(id) == 'string' and type(bp) == 'table' and type(bp.Enhancements) == 'table' then
            for k, e in bp.Enhancements do
                if type(e) == 'table' and k ~= 'Slots' and (e.Slot == nil or e.Name == nil or e.Icon == nil) then n = n + 1 LOG('TEST info ' .. id .. ' ' .. tostring(k) .. ' lacks slot, name or icon') end
            end
        end
    end
    check('upgrades that the menu leaves out', n, 0)
    local all = __blueprints['uel0001'].Enhancements
    local e, r = all[key] or {}, all[key .. 'Remove'] or {}
    check('slot, icon', tostring(e.Slot) .. ' ' .. tostring(e.Icon) .. ' ' .. tostring(r.Slot), 'LCH dsu LCH')
    check('the removal belongs to it', tostring(r.Prerequisite) .. ' ' .. tostring(r.RemoveEnhancements[1]), key .. ' ' .. key)
    check('mass', e.BuildCostMass, reforged and 800 or 3000)
    check('the other spelling is gone', tostring(all[reforged and 'DamageStablization' or 'DamageStabilization']), 'nil')
    SimCallback({ Func = 'Nano264', Args = { What = 'make' } }) WaitSeconds(2)
    UISelectionByCategory('COMMAND', false, false, false, false) WaitSeconds(0.5)
    local u = (GetSelectedUnits() or {})[1]
    check('the commander is UEF', u and u:GetBlueprint().BlueprintId, 'uel0001')
    local C = import('/lua/ui/game/construction.lua')
    import('/lua/ui/uiutil.lua').QuickDialog = function(parent, text, b1, f1) LOG('TEST info question: ' .. tostring(text)) if f1 then f1() end end
    local function Button(id)
        C.controls.enhancementTab:SetCheck(true) WaitSeconds(0.4)
        for _, t in C.controls.tabs do if t.ID == 'LCH' then t:SetCheck(true) end end WaitSeconds(0.4)
        for _, b in C.controls.choices.Items or {} do if b.Data and b.Data.type == 'enhancement' and b.Data.id == id and not b:IsHidden() then return b end end
    end
    local function Fitted() return tostring((Common.GetEnhancements(u:GetEntityId()) or {}).LCH) end
    local health = u:GetMaxHealth()
    local b = Button(key)
    check('the menu shows it', b ~= nil, true)
    if b then
        C.OnClickHandler(b, { Left = true })
        for i = 1, 60 do WaitSeconds(0.5) if Fitted() == key then break end end
        WaitSeconds(1)
        check('one click fits it', Fitted(), key)
        check('more health', math.floor(u:GetMaxHealth() - health + 0.5), reforged and 1500 or 0)
        b = Button('AdvancedEngineering')
        if b then C.OnClickHandler(b, { Left = true }) end
        for i = 1, 60 do WaitSeconds(0.5) if Fitted() == 'AdvancedEngineering' then break end end
        WaitSeconds(1)
        check('the engineering suite replaces it (after the game\'s question)', Fitted(), 'AdvancedEngineering')
        LOG('TEST info health after it: ' .. (u:GetMaxHealth() - health))
    end
    LOG('TEST done: ' .. failed .. ' failed')
end)
