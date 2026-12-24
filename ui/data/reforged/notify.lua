-- [ui3] Reforged's Notify, finished (ours, 2026-12-11; Q3-ui3, F-ui-068 and F-ui-069). What the simulation tells of
-- the commanders' upgrades and of some constructions (Sync.ReforgedNotify: our fixes' hook of /lua/sim/Unit.lua, which
-- tells a player's game only of their own army and their allies'; handed here by hud.lua's Notify), shown as notices
-- near the top of the screen (hud.lua's Notice) as the player's Options allow, and as labels over a commander while it
-- upgrades. The player's own army tells them nothing; a watcher hears of every army.
-- - A commander's or support commander's upgrade started, finished (with the time it took) or stopped: the Options'
--   Notify (on at first; /notify on or off in the chat).
-- - An experimental's construction started (its name: "Mavor"), a factory's upgrade to tech 2 or 3 ("Tech 2 Land
--   Factory upgrade"), a strategic missile launcher's or a tech 3 artillery's construction: the Options' Notify
--   Experimentals, Notify Tech and Notify Other (off at first). One notice for each kind of unit from each army: a
--   second Mavor started while the first is on its way, or after it, tells nothing; one given up unfinished is taken
--   off again, so the next one started is told.
-- - Over a commander while it upgrades: the upgrade and how far along it is ("Advanced Engineering 63%"), under it how
--   long is left ("ETA 01:12", from the progress of the last few seconds), until the upgrade finishes or stops or the
--   commander is gone: the Options' Notify Labels (on at first; /notify labels on or off in the chat).
-- - ([ui3] the Notify screen, notifyscreen.lua) A master switch (reforged_notify_all, on at first) over all of it, and a
--   text of the player's own for each source (an upgrade of a faction's commanders, an experimental, a tech upgrade, a
--   strategic construction), kept in the profile (ReforgedNotifyTexts) and shown in place of the game's own name for
--   it while "Show custom texts" (reforged_notify_custom, on at first) is on. The texts are the receiver's own: nothing
--   of them goes to other players.
local UIUtil = import('/lua/ui/uiutil.lua')
local Group = import('/lua/maui/group.lua').Group
local Prefs = import('/lua/user/prefs.lua')

-- for the tests: the constructions heard of ([army][unit] = how many on their way or done), the labels shown
State = { built = {}, labels = {} }

local LabelSeconds = 6     -- the progress over this many seconds gives the ETA
local Lift = 70            -- the label's middle, this many pixels above the commander on the screen

local function Hud() return import('/moho64ui/reforged/hud.lua') end

local function Lower(s) return string.lower(tostring(s)) end

-- an option of ours, `default` while the player has not set it
local function On(key, default)
    local v = Prefs.GetOption(key)
    if v == nil then return default end
    return v == 1 or v == true or v == 'on'
end

-- ([ui3] the Notify screen) the master switch
function Master() return On('reforged_notify_all', true) end

-- the player's own texts: [source key] = text. Keys: 'c:<faction>:<enhancement>' (a faction's commander upgrade),
-- 'u:<blueprint id, lower case>' (an experimental, a factory, a strategic structure).
function CustomTexts()
    local t = Prefs.GetFromCurrentProfile('ReforgedNotifyTexts')
    return type(t) == 'table' and t or {}
end

function SetCustomTexts(t)
    Prefs.SetToCurrentProfile('ReforgedNotifyTexts', t)
    SavePreferences()
end

-- the text to show for a source: the player's own while "Show custom texts" is on, else nil
function CustomText(key)
    if not On('reforged_notify_custom', true) then return nil end
    local t = CustomTexts()[key]
    if type(t) == 'string' and t ~= '' then return t end
    return nil
end

local function Nickname(army)
    local a = GetArmiesTable().armiesTable[army]
    return a and a.nickname or ('Army ' .. tostring(army))
end

local function Blueprint(id)
    return __blueprints and id and (__blueprints[id] or __blueprints[string.lower(id)]) or nil
end

local function Has(bp, category)
    for _, c in (bp and bp.Categories or {}) do
        if c == category then return true end
    end
    return false
end

local function EnhancementName(unit, work)
    local bp = Blueprint(unit)
    local e = bp and bp.Enhancements and bp.Enhancements[work]
    local name = e and e.Name and LOC(e.Name)
    return name and name ~= '' and name or work
end

-- a unit's name ("Mavor"), else what it is ("Land Factory")
local function UnitName(unit)
    local bp = Blueprint(unit)
    local name = bp and bp.General and bp.General.UnitName and LOC(bp.General.UnitName)
    if not name or name == '' then name = bp and bp.Description and LOC(bp.Description) end
    return name and name ~= '' and name or tostring(unit)
end

local function Faction(bp)
    local f = bp and bp.General and bp.General.FactionName
    return f and tostring(f) or 'Other'
end

local function CommanderKey(unit, work)
    return 'c:' .. Faction(Blueprint(unit)) .. ':' .. work
end

-- every source the Notify screen lists, as { { title, items = { { key, default } ... } } ... }: the commander upgrades of
-- each faction (commander and support commander), the experimentals, the factory upgrades, the strategic structures
local FactionOrder = { 'UEF', 'Aeon', 'Cybran', 'Seraphim' }
function Sources()
    local byFaction, exp, tech, other = {}, {}, {}, {}
    local seen = {}
    for id, bp in __blueprints or {} do
        local cats = bp and bp.Categories
        local bid = bp and bp.BlueprintId and Lower(bp.BlueprintId)
        if type(cats) == 'table' and bid and not seen[bid] and bp.General then
            seen[bid] = true
            local isStruct = Has(bp, 'STRUCTURE')
            if (Has(bp, 'COMMAND') or Has(bp, 'SUBCOMMANDER')) and type(bp.Enhancements) == 'table' then
                local fac = Faction(bp)
                byFaction[fac] = byFaction[fac] or {}
                for work, e in bp.Enhancements do
                    if type(e) == 'table' and work ~= 'Slots' and not string.find(work, 'Remove$') then
                        local key = 'c:' .. fac .. ':' .. work
                        byFaction[fac][key] = { key = key, default = EnhancementName(bp.BlueprintId, work) }
                    end
                end
            elseif Has(bp, 'EXPERIMENTAL') then
                table.insert(exp, { key = 'u:' .. bid, default = UnitName(bid), faction = Faction(bp) })
            elseif isStruct and Has(bp, 'FACTORY') and (Has(bp, 'TECH2') or Has(bp, 'TECH3')) then
                local tier = Has(bp, 'TECH3') and 3 or 2
                table.insert(tech, { key = 'u:' .. bid, default = string.format('Tech %d %s upgrade', tier, UnitName(bid)),
                                     faction = Faction(bp) })
            elseif isStruct and Has(bp, 'STRATEGIC') and Has(bp, 'TECH3') and (Has(bp, 'NUKE') or Has(bp, 'ARTILLERY')) then
                table.insert(other, { key = 'u:' .. bid, default = UnitName(bid) .. ' construction', faction = Faction(bp) })
            end
        end
    end
    local function Sorted(list)
        table.sort(list, function(a, b)
            if (a.faction or '') ~= (b.faction or '') then return (a.faction or '') < (b.faction or '') end
            return a.default < b.default
        end)
        return list
    end
    local out = {}
    for _, fac in FactionOrder do
        local items = {}
        for _, v in byFaction[fac] or {} do table.insert(items, v) end
        table.sort(items, function(a, b) return a.default < b.default end)
        table.insert(out, { title = fac .. ' commanders', items = items })
    end
    table.insert(out, { title = 'Experimentals', items = Sorted(exp) })
    table.insert(out, { title = 'Tech upgrades', items = Sorted(tech) })
    table.insert(out, { title = 'Other', items = Sorted(other) })
    return out
end

local function Heard(army)
    local focus = GetFocusArmy()
    return army ~= focus and (focus == -1 or IsAlly(focus, army))
end

-- ---- the labels over the commanders ------------------------------------------------------------------------------

local layer = nil
local tracked = {}   -- [entity id] = { army, name, samples = { { seconds, progress } ... }, text, eta }

local function Clock(seconds)
    seconds = math.max(0, math.floor(seconds + 0.5))
    return string.format('%02d:%02d', math.floor(seconds / 60), math.mod(seconds, 60))
end

local function Drop(id)
    local t = tracked[id]
    if not t then return end
    tracked[id] = nil
    State.labels[id] = nil
    if t.text then t.text:Destroy() end
    if t.eta then t.eta:Destroy() end
end

-- every frame: each label over its commander, its figures every quarter second
local function Frame()
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local now = GameTime()
    local shown = Master() and On('reforged_notify_overlay', true)
    for id, t in tracked do
        local u = GetUnitById(tostring(id))
        if not u or u:IsDead() then
            Drop(id)
        else
            if not t.text then
                t.text = UIUtil.CreateText(layer, '', 12, UIUtil.bodyFont)
                t.eta = UIUtil.CreateText(layer, '', 11, UIUtil.bodyFont)
                for _, x in { t.text, t.eta } do
                    x:SetDropShadow(true)
                    x:DisableHitTest()
                end
                t.text:SetColor('ffffe08a')
                t.eta:SetColor('ffe8eef2')
            end
            if not t.at or now - t.at >= 0.25 then
                t.at = now
                local p = u:GetWorkProgress() or 0
                table.insert(t.samples, { now, p })
                while table.getn(t.samples) > 2 and now - t.samples[2][1] >= LabelSeconds do table.remove(t.samples, 1) end
                local first = t.samples[1]
                local eta = nil
                if p > first[2] and now > first[1] then eta = (1 - p) * (now - first[1]) / (p - first[2]) end
                t.text:SetText(string.format('%s %d%%', t.name, math.floor(p * 100)))
                t.eta:SetText('ETA ' .. (eta and Clock(eta) or '--:--'))
                State.labels[id] = { army = t.army, text = t.text:GetText(), eta = t.eta:GetText() }
            end
            local at = view and shown and not import('/moho64ui/reforged/hud.lua').PanelsAway() and u:GetPosition()  -- ([panelsaway])
            local s = at and view:Project(at)
            if s and s.x >= 0 and s.x <= view.Width() and s.y >= 0 and s.y <= view.Height() then
                local x, y = view.Left() + s.x, view.Top() + s.y - Lift
                t.text.Left:Set(math.floor(x - t.text.Width() / 2 + 0.5))
                t.text.Top:Set(math.floor(y - t.text.Height() + 0.5))
                t.eta.Left:Set(math.floor(x - t.eta.Width() / 2 + 0.5))
                t.eta.Top:Set(math.floor(y + 0.5))
                t.text:Show()
                t.eta:Show()
                State.labels[id].shown = true
            else
                t.text:Hide()
                t.eta:Hide()
                State.labels[id].shown = false
            end
        end
    end
end

local function Track(n)
    if not n.id then return end
    if not layer then
        layer = Group(GetFrame(0))
        layer.Left:Set(0) layer.Top:Set(0) layer.Width:Set(1) layer.Height:Set(1)
        layer.Depth:Set(90)
        layer:DisableHitTest()
        layer.OnFrame = function(self, delta)
            local ok, why = pcall(Frame)
            if not ok then WARN("Reforged notify labels: " .. tostring(why)) end
        end
        layer:SetNeedsFrameUpdate(true)
    end
    Drop(n.id)
    tracked[n.id] = { army = n.army, name = CustomText(CommanderKey(n.unit, n.work)) or EnhancementName(n.unit, n.work), samples = {} }
end

-- ---- the notices -------------------------------------------------------------------------------------------------

local Kinds = { experimental = 'reforged_notify_experimentals', tech = 'reforged_notify_tech', other = 'reforged_notify_other' }

local function Construction(n)
    local built = State.built
    built[n.army] = built[n.army] or {}
    local before = built[n.army][n.unit] or 0
    if n.what == 'cancelled' then
        built[n.army][n.unit] = math.max(0, before - 1)
        return
    end
    built[n.army][n.unit] = before + 1
    if before > 0 or not Master() or not On(Kinds[n.kind], false) then return end
    local text
    local own = CustomText('u:' .. Lower(n.unit))
    if own then
        text = string.format("%s: %s started", Nickname(n.army), own)
    elseif n.kind == 'experimental' then
        text = string.format("%s: %s started", Nickname(n.army), UnitName(n.unit))
    elseif n.kind == 'tech' then
        local bp = Blueprint(n.unit)
        local tier = Has(bp, 'TECH3') and 3 or 2
        text = string.format("%s: Tech %d %s upgrade started", Nickname(n.army), tier, UnitName(n.unit))
    else
        text = string.format("%s: %s construction started", Nickname(n.army), UnitName(n.unit))
    end
    Hud().Notice(text, 'ffe8c070')
end

local function Upgrade(n)
    if n.what == 'start' then Track(n) else Drop(n.id) end
    if not Master() or not On('reforged_notify', true) then return end
    local who = Has(Blueprint(n.unit), 'SUBCOMMANDER') and 'support commander' or 'commander'
    local what = n.what == 'start' and 'started' or n.what == 'done' and 'finished' or 'stopped'
    if n.what == 'done' and type(n.took) == 'number' then what = what .. string.format(' (%.1f s)', n.took) end
    local color = n.what == 'done' and 'ff8fe388' or n.what == 'stopped' and 'ffe0a060' or 'ffe8eef2'
    Hud().Notice(string.format("%s's %s: %s upgrade %s", Nickname(n.army), who, CustomText(CommanderKey(n.unit, n.work)) or EnhancementName(n.unit, n.work), what), color)
end

-- Sync.ReforgedNotify of a beat
function Notify(list)
    if type(list) ~= 'table' then return end
    for _, n in list do
        if type(n) == 'table' and n.army and Heard(n.army) then
            if n.kind then Construction(n) else Upgrade(n) end
        end
    end
end
