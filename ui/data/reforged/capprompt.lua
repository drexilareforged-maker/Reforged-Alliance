-- Storages after an assisted extractor upgrade (ours, ui8sacu, 2026-12-19; PR-71, J12). Engineers told to assist one of the
-- player's mass extractors while it upgrades are remembered (our hook of /lua/ui/game/commandmode.lua hands each assist order
-- here). When the upgrade is finished and those engineers stand idle, a small button appears under the notices:
-- "Build storages round the upgraded extractor". One click puts the four mass storages round the new extractor in those
-- engineers' queues: the simulation's own ring order (ReforgedRing, kind 'storages': what the cap key and Assist to Cap
-- order; it works for the engineers of the selection, so they are selected for the moment of the click and the player's own
-- selection comes back at once). Several extractors finished together make one button for all of them.
--   - the offer lasts 30 seconds; an engineer given another order drops out of it; none left, the offer goes;
--   - an upgrade that stops (cancelled, the extractor lost) is forgotten;
--   - the Options' "Offer Storages After an Upgrade" (ring.lua's rows; on at first) turns it off;
--   - Reforged games only (mode.lua); the simulation takes ReforgedRing in no Vanilla game either.
-- (for the tests) Watching, Offers, Last and Button() are readable; Poll() runs one look.

local UIUtil = import('/lua/ui/uiutil.lua')
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
local Prefs = import('/lua/user/prefs.lua')

Key = 'reforged_storage_offer'

Lifetime = 30      -- seconds an offer stays
IdleWait = 4       -- seconds the engineers get to stand idle after the upgrade

-- [extractor's entity id] = { engineers = { entity ids }, focus = the entity being built, born, lost = when it stopped }
Watching = {}
-- { { target = entity id of the new extractor, engineers = { entity ids }, born } ... }
Offers = {}
-- (for the tests) what the last click did: { offers = n, engineers = n }
Last = nil

local running = false
local button = nil

local function Vanilla()
    return import('/moho64ui/reforged/mode.lua').Vanilla()
end

function On()
    local v = nil
    pcall(function() v = Prefs.GetOption(Key) end)
    return v == nil or v == 1 or v == true
end

local function Alive(u)
    return u and not u:IsDead()
end

-- the unit stands complete (the interface's own copy of a unit has no fraction; the host's moho64ui_UnitBuilt tells it)
local function Finished(u)
    if not Alive(u) then return false end
    local told = rawget(_G, 'moho64ui_UnitBuilt')
    if told then
        local ok, r = pcall(told, u:GetEntityId())
        if ok and type(r) == 'table' and type(r.fraction) == 'number' then return r.fraction >= 1 end
    end
    return true
end

local function Has(list, x)
    for _, v in list do
        if v == x then return true end
    end
    return false
end

local function Idle(u)
    local q = u:GetCommandQueue()
    return not q or not q[1]
end

-- ---- the assists -------------------------------------------------------------------------------------------------------

-- an assist order was issued (our commandmode.lua hook): engineers on one of the player's extractors that is upgrading
function OnAssist(command)
    if Vanilla() or not On() then return end
    if type(command) ~= 'table' or command.CommandType ~= 'Guard' then return end
    local target = command.Target
    if type(target) ~= 'table' or target.Type ~= 'Entity' or not target.EntityId then return end
    local u = GetUnitById(target.EntityId)
    if not Alive(u) or u:GetArmy() ~= GetFocusArmy() then return end
    if not (u:IsInCategory('MASSEXTRACTION') and u:IsInCategory('STRUCTURE')) then return end
    local focus = nil
    pcall(function() focus = u:GetFocus() end)
    if not Alive(focus) then return end
    local ids = {}
    for _, e in command.Units or {} do
        if Alive(e) and e:IsInCategory('ENGINEER') and e:GetArmy() == GetFocusArmy() then table.insert(ids, e:GetEntityId()) end
    end
    if not ids[1] then return end
    local id = u:GetEntityId()
    local w = Watching[id] or { engineers = {}, born = CurrentTime() }
    w.focus = focus:GetEntityId()
    w.bp = u:GetBlueprint().BlueprintId
    w.lost = nil
    for _, e in ids do
        if not Has(w.engineers, e) then table.insert(w.engineers, e) end
    end
    Watching[id] = w
    Start()
end

-- ---- looking ---------------------------------------------------------------------------------------------------------

local function Living(ids)
    local out = {}
    for _, e in ids do
        local u = GetUnitById(e)
        if Alive(u) then table.insert(out, e) end
    end
    return out
end

local function IdleOnes(ids)
    local out = {}
    for _, e in ids do
        local u = GetUnitById(e)
        if Alive(u) and Idle(u) then table.insert(out, e) end
    end
    return out
end

local function Count(t)
    local n = 0
    for _ in t do n = n + 1 end
    return n
end

-- the offer for this finished extractor (one per extractor)
local function Offer(target, engineers)
    for _, o in Offers do
        if o.target == target then
            for _, e in engineers do
                if not Has(o.engineers, e) then table.insert(o.engineers, e) end
            end
            return
        end
    end
    table.insert(Offers, { target = target, engineers = engineers, born = CurrentTime() })
end

-- one look at what is watched and what is offered
function Poll()
    local now = CurrentTime()
    for id, w in Watching do
        local u = GetUnitById(id)
        local focus = nil
        if Alive(u) then pcall(function() focus = u:GetFocus() end) end
        if Alive(focus) then
            w.focus = focus:GetEntityId()
            w.lost = nil
        else
            -- the upgrade is not under way: finished (the new extractor stands, complete) or stopped
            local done = nil
            local new = w.focus and GetUnitById(w.focus)
            if Finished(new) then
                done = w.focus
            elseif Alive(u) and w.bp and u:GetBlueprint().BlueprintId ~= w.bp and Finished(u) then
                done = id
            end
            if done then
                w.finished = w.finished or now
                w.engineers = Living(w.engineers)
                local idle = IdleOnes(w.engineers)
                if idle[1] and (table.getn(idle) == table.getn(w.engineers) or now - w.finished >= IdleWait) then
                    Offer(done, idle)
                    Watching[id] = nil
                elseif now - w.finished >= IdleWait then
                    Watching[id] = nil
                end
            else
                w.lost = w.lost or now
                if now - w.lost >= IdleWait then Watching[id] = nil end
            end
        end
    end
    -- the offers: the engineers still idle, the extractor still there, in time
    for i = table.getn(Offers), 1, -1 do
        local o = Offers[i]
        local target = GetUnitById(o.target)
        o.engineers = IdleOnes(o.engineers)
        if not Alive(target) or not o.engineers[1] or now - o.born > Lifetime or not On() then
            table.remove(Offers, i)
        end
    end
    Refresh()
end

function Start()
    if running then return end
    running = true
    ForkThread(function()
        while Count(Watching) > 0 or Offers[1] do
            WaitSeconds(0.5)
            local ok, why = pcall(Poll)
            if not ok then WARN("Reforged storages offer: " .. tostring(why)) end
        end
        running = false
        pcall(Refresh)
    end)
end

-- ---- the button ----------------------------------------------------------------------------------------------------

local function Text()
    local n = table.getn(Offers)
    if n > 1 then return string.format(LOC("Build storages round %d upgraded extractors"), n) end
    return LOC("Build storages round the upgraded extractor")
end

local function MakeButton()
    local frame = GetFrame(0)
    local b = Bitmap(frame)
    b:SetSolidColor('dd1c2a33')
    b.Depth:Set(1001)
    b.label = UIUtil.CreateText(b, '', 13, UIUtil.bodyFont)
    b.label:SetColor('ffd8e6ee')
    b.label:SetDropShadow(true)
    b.label:DisableHitTest()
    LayoutHelpers.AtCenterIn(b.label, b)
    b.Width:Set(function() return b.label.Width() + 24 end)
    b.Height:Set(24)
    LayoutHelpers.AtHorizontalCenterIn(b, frame)
    LayoutHelpers.AtTopIn(b, frame, 236)
    b.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            self:SetSolidColor('ee2e4757')
        elseif event.Type == 'MouseExit' then
            self:SetSolidColor('dd1c2a33')
        elseif event.Type == 'ButtonPress' then
            PlaySound(Sound({ Cue = 'UI_Economy_Click', Bank = 'Interface' }))
            Accept()
            return true
        end
        return false
    end
    pcall(function()
        import('/lua/ui/game/tooltip.lua').AddControlTooltip(b, { text = LOC("Storages after the upgrade"),
            body = LOC("Your engineers that helped with the upgrade build the four mass storages round the upgraded extractor. The offer goes by itself after 30 seconds.") })
    end)
    b:Hide()
    return b
end

-- the button shown, hidden or its words changed to fit the offers
function Refresh()
    if not Offers[1] or Vanilla() then
        if button then button:Hide() end
        return
    end
    if not button then button = MakeButton() end
    button.label:SetText(Text())
    button:Show()
end

-- (for the tests) the button, or nil before the first offer
function Button() return button end

-- a click on the button: every offer's engineers build the storages (selected for the moment, the player's selection back)
function Accept()
    if Vanilla() then return end
    local offers = Offers
    Offers = {}
    Last = { offers = 0, engineers = 0 }
    local previous = GetSelectedUnits()
    for _, o in offers do
        local units = {}
        for _, e in o.engineers do
            local u = GetUnitById(e)
            if Alive(u) then table.insert(units, u) end
        end
        local target = GetUnitById(o.target)
        if units[1] and Alive(target) then
            SelectUnits(units)
            SimCallback({ Func = 'ReforgedRing', Args = { target = o.target, kind = 'storages', clear = false } }, true)
            Last.offers = Last.offers + 1
            Last.engineers = Last.engineers + table.getn(units)
        end
    end
    SelectUnits(previous)
    pcall(function() import('/moho64ui/reforged/hud.lua').Notice(LOC("Cap with storages"), 'ffb8e0ff', 3) end)
    Refresh()
end

-- the Options' row (ring.lua adds it to its rows)
function OptionRow()
    return {
        title = "Offer Storages After an Upgrade", key = Key, type = 'toggle', default = 1,
        tip = "After your engineers helped an extractor upgrade and it is finished, a button offers the four mass storages round it for those engineers: one click and they build them.",
        set = function(key, value, startup) end,
        custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
    }
end
