-- Reforged's gifts of units, the interface's half (ours: [U5] bugs1, 2026-12-11; built only from the clean-room notes
-- ui.md F-ui-152 and sim.md F-sim-101, F-sim-422, F-sim-436). Our hook of /lua/ui/game/diplomacy.lua (the Diplomacy
-- panel's Units button) and /moho64ui/reforged/hud.lua (the score board's Shift+click) give through here, Reforged games
-- only. The simulation decides (our fixes' SimCallbacks.lua, the give guard): this side only asks and tells.
--   - The lobby's ReforgedGive: 'none' (the Units button off, its tooltip says why), 'nobuilders' (engineers,
--     factories, commanders and support commanders stay with the player), else every unit but the commander.
--   - The Units button asks first: "Give the selected units to <ally>?". Yes gives them at once; Yes with Shift held
--     puts the gift at the end of each unit's orders (a script order the simulation carries out when the unit gets
--     there: the give package's hook of /lua/sim/ScriptTask.lua), so an engineer can be sent somewhere and handed
--     over on arrival.
--   - "<giver> sent <receiver> N units" in the chat for the giver's team (the simulation's Sync.ReforgedGifts).

-- for the tests
State = { asked = 0, given = {}, told = {} }

local Builders = categories.ENGINEER + categories.FACTORY + categories.COMMAND + categories.SUBCOMMANDER

local function Options()
    local ok, info = pcall(function() return SessionGetScenarioInfo() end)
    return ok and type(info) == 'table' and type(info.Options) == 'table' and info.Options or {}
end

local function Nickname(army)
    local a = GetArmiesTable().armiesTable[army]
    return a and a.nickname or ('Army ' .. tostring(army))
end

local function Notice(text, color)
    local ok = pcall(function() import('/moho64ui/reforged/hud.lua').Notice(text, color or 'ffb8d8e8', 5) end)
    if not ok then LOG("Reforged gift: " .. text) end
end

-- the lobby's rule: 'all', 'nobuilders' or 'none'
function Rule()
    local r = Options().ReforgedGive
    if r == 'none' or r == 'nobuilders' then return r end
    return 'all'
end

-- Why the Units button is off, or nil
function Off()
    if Rule() == 'none' then return "Giving units is off in this game (the lobby's Players May Give Units)" end
    return nil
end

-- the units of a list that may go (commanders never; builders not with 'nobuilders'; none with 'none'), and the rest
function Giveable(units)
    local give, kept = {}, {}
    local rule = Rule()
    for _, u in units or {} do
        if rule == 'none' or EntityCategoryContains(categories.COMMAND, u) or (rule == 'nobuilders' and EntityCategoryContains(Builders, u)) then
            table.insert(kept, u)
        else
            table.insert(give, u)
        end
    end
    return give, kept
end

-- The selected units given to `army` now, or (queued) when each has done its orders. Returns how many were sent.
function Give(army, queued)
    local focus = GetFocusArmy()
    if focus == -1 or SessionIsReplay() or army == focus or not IsAlly(focus, army) then return 0 end
    local off = Off()
    if off then
        Notice(off)
        return 0
    end
    local give, kept = Giveable(GetSelectedUnits() or {})
    local n = table.getn(give)
    if n == 0 then
        Notice(Rule() == 'nobuilders' and "Select the units to give first (builders and your commander stay yours in this game)"
            or "Select the units to give first (your commander stays yours)")
        return 0
    end
    if queued then
        IssueUnitCommand(give, "UNITCOMMAND_Script", { TaskName = 'ReforgedGive', ReforgedGiveTo = army }, false)
        Notice(string.format("%d unit%s will go to %s when %s done with %s orders", n, n == 1 and '' or 's', Nickname(army),
            n == 1 and "it is" or "they are", n == 1 and "its" or "their"), 'ff8fe388')
    else
        SelectUnits(give)
        SimCallback({ Func = 'GiveUnitsToPlayer', Args = { From = focus, To = army } }, true)
        SelectUnits(kept)
        Notice(string.format("%d unit%s given to %s", n, n == 1 and '' or 's', Nickname(army)), 'ff8fe388')
    end
    local k = table.getn(kept)
    if k > 0 then Notice(string.format("%d of the selection stay%s yours", k, k == 1 and 's' or '')) end
    table.insert(State.given, { army = army, count = n, queued = queued and true or false })
    return n
end

-- The Units button: the question first. Returns the dialog (nil when the button is off).
function Ask(army)
    local off = Off()
    if off then
        Notice(off)
        return nil
    end
    State.asked = State.asked + 1
    local UIUtil = import('/lua/ui/uiutil.lua')
    return UIUtil.QuickDialog(GetFrame(0),
        string.format("Give the selected units to %s? (Hold Shift on Yes: each unit goes when it has done its orders.)", Nickname(army)),
        '<LOC _Yes>', function()
            local shift = false
            pcall(function() shift = IsKeyDown('SHIFT') end)
            Give(army, shift)
        end,
        '<LOC _No>', nil, nil, nil, nil, { worldCover = false, enterButton = 1, escapeButton = 2 })
end

-- Sync.ReforgedGifts: { from, to, count, engineers } each, for the giver's team (the simulation chose who hears)
function Told(list)
    if type(list) ~= 'table' then return end
    for _, t in list do
        if type(t) == 'table' and t.from and t.to then
            local n = tonumber(t.count) or 0
            local what = t.engineers and (n == 1 and "an engineer" or string.format("%d engineers", n))
                or (n == 1 and "a unit" or string.format("%d units", n))
            local text = string.format("sent %s %s", Nickname(t.to), what)
            table.insert(State.told, Nickname(t.from) .. " " .. text)
            local shown = pcall(function()
                import('/lua/ui/game/chat.lua').ReceiveChat(Nickname(t.from), { Chat = true, to = 'allies', text = text, ReforgedGift = 'units' })
            end)
            if not shown then Notice(Nickname(t.from) .. " " .. text, 'ff8fe388') end
        end
    end
end
