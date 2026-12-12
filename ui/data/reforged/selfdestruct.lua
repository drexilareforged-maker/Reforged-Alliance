-- Reforged's self-destruct keys (ours, 2026-12-11; task AQ item 3, from the plain-words description in
-- the clean-room notes sim-p1.md, F-sim-019 and F-sim-020). Two keys:
--   - the game's own Self-Destruct key (Ctrl-K, the key action 'suicide'): a 5 second countdown on the selected units,
--     pressed again: called off (our hook of /lua/ui/game/confirmunitdestroy.lua sends it here in a Reforged game);
--   - Self-Destruct at Once (the key action 'reforged_self_destruct_instant'): the selected units die at once.
-- The simulation's half is ReforgedSelfDestruct (data/fixes-stock/hook/lua/selfdestruct.lua): it takes the units from
-- the order's own selection, and with Share on Defeat 'allies' only the commanders of a selection holding one.
-- In a campaign operation commanders cannot self-destruct (the game's own message), as in the original game. An
-- observer has no units to destroy. A Vanilla game keeps the game's own countdown and has no instant key.

local function Vanilla()
    return import('/moho64ui/reforged/mode.lua').Vanilla()
end

-- (for the tests) what the last press sent: { instant = bool, units = n } or a reason it sent nothing
Last = nil

local function Send(instant)
    local selection = GetSelectedUnits()
    if not selection or not selection[1] then
        Last = 'nothing selected'
        return
    end
    if GetFocusArmy() < 0 then
        Last = 'observer'
        return
    end
    local campaign = false
    pcall(function() campaign = import('/lua/ui/campaign/campaignmanager.lua').campaignMode and true or false end)
    if campaign and table.getn(EntityCategoryFilterDown(categories.COMMAND, selection)) > 0 then
        local UIUtil = import('/lua/ui/uiutil.lua')
        UIUtil.QuickDialog(GetFrame(0), '<LOC confirm_0001>You cannot self destruct during an operation!', '<LOC _Ok>', nil,
            nil, nil, nil, nil, true, { worldCover = false, enterButton = 1, escapeButton = 1 })
        Last = 'campaign commander'
        return
    end
    SimCallback({ Func = 'ReforgedSelfDestruct', Args = { instant = instant and true or false } }, true)
    Last = { instant = instant and true or false, units = table.getn(selection) }
end

-- the countdown key (the game's own, in a Reforged game)
function Countdown()
    Send(false)
end

-- the instant key (a Reforged game only)
function Instant()
    if Vanilla() then
        Last = 'vanilla'
        return
    end
    Send(true)
end

-- Sync.ReforgedSelfDestructed of a beat (our hook of /lua/UserSync.lua): { { army, count, instant } }, shown to every
-- player but the one who did it, and to observers, in the notices (/moho64ui/reforged/hud.lua)
Shown = {}  -- (for the tests: every line shown)
function Told(list)
    if type(list) ~= 'table' then return end
    local focus = GetFocusArmy()
    for _, t in list do
        if type(t) == 'table' and t.army and t.army ~= focus then
            local a = GetArmiesTable().armiesTable[t.army]
            local who = a and a.nickname or ('Army ' .. tostring(t.army))
            local n = tonumber(t.count) or 0
            local text = string.format("%s self-destructed %d unit%s", who, n, n == 1 and '' or 's')
            table.insert(Shown, text)
            import('/moho64ui/reforged/hud.lua').Notice(text, 'ffe0a060')
        end
    end
end
