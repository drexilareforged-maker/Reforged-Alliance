-- Reforged's team recall vote, the interface's half (ours: [U5] bugs1, 2026-12-11; built only from the clean-room notes
-- ui.md F-ui-151, F-ui-152 and sim.md F-sim-442). Every rule is the simulation's (/moho64ui/reforged/recall_sim.lua);
-- this side shows them and asks. Reforged games only.
--   - The Diplomacy panel's Recall section (our hook of /lua/ui/game/diplomacy.lua): the Recall button, off with the
--     reason under it when the player may not ask (an observer or a defeated player, not a team game or teams not
--     locked, a campaign, an AI on the team, the first 5 minutes, 3 minutes after the player's own request failed, a
--     minute after the team's last vote, a vote open).
--   - The button, or "/recall" in the chat, asks first: "this sends a request to your team" (alone: you leave at once).
--     "/recall" while the team's vote is open votes yes.
--   - The vote panel, for every teammate while the vote is open: "Ready for recall?", Yes and No, who asked, the
--     votes so far and the seconds left; the result stays 5 seconds.
--   - The result as a notice: "The recall vote passed" / "did not pass"; everyone else sees "Team N has recalled from
--     battle".
-- Fed by our hook of /lua/UserSync.lua with Sync.ReforgedRecall (the simulation sends a player their own team's alone).
local UIUtil = import('/lua/ui/uiutil.lua')
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap

-- for the tests
State = { asked = 0, sent = {}, notices = {}, results = {}, refused = {}, panel = false }

local Data = { rules = { Start = 300, Mine = 180, Team = 60, Open = 30 }, armies = {} }
local panel = false
local resultUntil = 0

local function Notice(text, color, seconds)
    table.insert(State.notices, text)
    local ok = pcall(function() import('/moho64ui/reforged/hud.lua').Notice(text, color or 'ffe8d890', seconds or 8) end)
    if not ok then LOG("Reforged recall: " .. text) end
end

local function Nickname(army)
    local a = GetArmiesTable().armiesTable[army]
    return a and a.nickname or ('Army ' .. tostring(army))
end

local function Minutes(seconds)
    seconds = math.max(0, math.ceil(seconds))
    return string.format("%d:%02d", math.floor(seconds / 60), math.mod(seconds, 60))
end

local Reasons = {
    watcher = "Only a player in the game can ask for a recall",
    out = "You are out of the game",
    campaign = "No recall in a campaign",
    teams = "Recall is for team games with locked teams",
    ai = "An AI is on your team: no recall",
    open = "Your team's recall vote is open",
}

-- the focus army's living teammates (itself left out), and whether one of them is an AI
local function Teammates()
    local focus = GetFocusArmy()
    local list, ai = {}, false
    for i, a in GetArmiesTable().armiesTable do
        if i ~= focus and not a.civilian and not a.outOfGame and IsAlly(focus, i) then
            table.insert(list, i)
            if not a.human then ai = true end
        end
    end
    return list, ai
end

-- Why the player may not ask now (words for the button and the notice), or nil.
function Why()
    local focus = GetFocusArmy()
    if focus == -1 or SessionIsReplay() then return Reasons.watcher end
    local me = GetArmiesTable().armiesTable[focus]
    local row = Data.armies[focus] or {}
    if not me or me.outOfGame or row.recalled then return Reasons.out end
    local info = SessionGetScenarioInfo() or {}
    if string.find(tostring(info.type or ''), 'campaign') then return Reasons.campaign end
    local teamGame = false
    for i, a in GetArmiesTable().armiesTable do
        if i ~= focus and not a.civilian and IsAlly(focus, i) then teamGame = true end
    end
    if (info.Options or {}).TeamLock ~= 'locked' or not teamGame then return Reasons.teams end
    local _, ai = Teammates()
    if ai then return Reasons.ai end
    if row.vote then return Reasons.open end
    local now, r = GetGameTimeSeconds(), Data.rules
    if now < r.Start then return string.format("No recall in the first %s (%s left)", Minutes(r.Start), Minutes(r.Start - now)) end
    if row.asked and now - row.asked < r.Mine then
        return string.format("Your last request failed: ask again in %s", Minutes(r.Mine - (now - row.asked)))
    end
    if row.voted and now - row.voted < r.Team then
        return string.format("Your team just voted: ask again in %s", Minutes(r.Team - (now - row.voted)))
    end
    return nil
end

local function Send(yes)
    table.insert(State.sent, yes)
    SimCallback({ Func = 'ReforgedRecall', Args = { Army = GetFocusArmy(), Vote = yes } })
end

-- The Recall button and "/recall": the question first. Returns the dialog (nil when the player may not ask).
function Ask()
    local why = Why()
    if why then
        Notice(why, 'ffb8d8e8', 5)
        return nil
    end
    State.asked = State.asked + 1
    local alone = not Teammates()[1]
    return UIUtil.QuickDialog(GetFrame(0),
        alone and "Recall from battle? You have no teammate left: you leave the battle at once, as a defeat."
            or "Ask your team to recall from battle? This sends a request to your team. If it passes, your whole team leaves the battle, as a defeat.",
        '<LOC _Yes>', function() Send(true) end,
        '<LOC _No>', nil, nil, nil, nil, { worldCover = false, enterButton = 1, escapeButton = 2 })
end

-- "/recall" in the chat: yes to the team's open vote, else the question
function Command()
    local row = Data.armies[GetFocusArmy()] or {}
    if row.vote and not row.vote.mine then return Vote(true) end
    if row.vote then return Notice("You have voted already", 'ffb8d8e8', 4) end
    return Ask()
end

function Vote(yes)
    local row = Data.armies[GetFocusArmy()] or {}
    if not row.vote or row.vote.mine then return end
    Send(yes and true or false)
end

-- ---- the vote panel ------------------------------------------------------------------------------------------------

local function Button(parent, text, yes)
    local b = UIUtil.CreateButtonStd(parent, '/scx_menu/small-btn/small', text, 14, 2)
    b.OnClick = function() Vote(yes) end
    return b
end

local function CreatePanel()
    local frame = GetFrame(0)
    panel = Bitmap(frame)
    panel:SetSolidColor('e0101820')
    panel.Width:Set(400)
    panel.Height:Set(132)
    panel.Depth:Set(1100)
    LayoutHelpers.AtHorizontalCenterIn(panel, frame)
    LayoutHelpers.AtTopIn(panel, frame, 240)
    panel.title = UIUtil.CreateText(panel, "Ready for recall?", 18, UIUtil.titleFont)
    LayoutHelpers.AtHorizontalCenterIn(panel.title, panel)
    LayoutHelpers.AtTopIn(panel.title, panel, 8)
    panel.info = UIUtil.CreateText(panel, "", 14, UIUtil.bodyFont)
    LayoutHelpers.Below(panel.info, panel.title, 4)  -- (Below sets the left side too, so the middle comes after it)
    LayoutHelpers.AtHorizontalCenterIn(panel.info, panel)
    panel.count = UIUtil.CreateText(panel, "", 14, UIUtil.bodyFont)
    LayoutHelpers.Below(panel.count, panel.info, 2)
    LayoutHelpers.AtHorizontalCenterIn(panel.count, panel)
    panel.yes = Button(panel, "Yes", true)
    panel.no = Button(panel, "No", false)
    LayoutHelpers.AtBottomIn(panel.yes, panel, 4)
    LayoutHelpers.AtBottomIn(panel.no, panel, 4)
    LayoutHelpers.AtLeftIn(panel.yes, panel, 12)
    LayoutHelpers.AtRightIn(panel.no, panel, 12)
    panel.Width:Set(function() return math.max(panel.yes.Width() + panel.no.Width() + 32, panel.info.Width() + 32, panel.count.Width() + 32, panel.title.Width() + 32) end)
    panel.OnDestroy = function() panel = false end
    State.panel = true
end

local function ClosePanel()
    if panel then panel:Destroy() end
    panel = false
    State.panel = false
end

local function UpdatePanel()
    if resultUntil > CurrentTime() then return end
    local row = Data.armies[GetFocusArmy()] or {}
    local v = row.vote
    if not v then return ClosePanel() end
    if not panel then CreatePanel() end
    panel.title:SetText(v.mine and (v.mine == 'yes' and "You voted yes" or "You voted no") or "Ready for recall?")
    panel.info:SetText(string.format("%s asks the team to leave the battle", Nickname(v.by)))
    panel.count:SetText(string.format("Yes %d, no %d of %d (%d needed) - %d s left", v.yes or 0, v.no or 0, v.size or 0,
        v.need or 0, math.max(0, math.ceil((v.ends or 0) - GetGameTimeSeconds()))))
    if v.mine then
        panel.yes:Disable()
        panel.no:Disable()
    end
end

local function ShowResult(text)
    if not panel then CreatePanel() end
    panel.title:SetText(text)
    panel.info:SetText("")
    panel.count:SetText("")
    panel.yes:Hide()
    panel.no:Hide()
    resultUntil = CurrentTime() + 5
    ForkThread(function()
        WaitSeconds(5.1)
        if resultUntil <= CurrentTime() then
            ClosePanel()
            UpdatePanel()
        end
    end)
end

local function Result(r)
    local focus = GetFocusArmy()
    local mine = false
    for _, a in r.armies or {} do
        if a == focus then mine = true end
    end
    local team = r.team and ("Team " .. r.team) or "A team"
    local text
    if mine then
        text = r.passed and "The recall vote passed" or r.cancelled and "The recall vote was called off" or "The recall vote did not pass"
        ShowResult(text)
    elseif r.passed then
        text = team .. " has recalled from battle"
    else
        text = team .. (r.cancelled and "'s recall vote was called off" or "'s recall vote did not pass")
    end
    table.insert(State.results, text)
    Notice(text, r.passed and 'ffe8d890' or 'ffb8d8e8', 8)
end

local Refused = {
    out = Reasons.out, campaign = Reasons.campaign, teams = Reasons.teams, ai = Reasons.ai, open = Reasons.open,
    early = "No recall in the first minutes of the game", mine = "Your last request failed: wait before asking again",
    team = "Your team just voted: wait before asking again",
}

-- Sync.ReforgedRecall of a beat
function OnSync(s)
    if type(s) ~= 'table' then return end
    if type(s.rules) == 'table' then Data.rules = s.rules end
    if type(s.armies) == 'table' then Data.armies = s.armies end
    for _, r in s.results or {} do Result(r) end
    if type(s.refused) == 'table' and s.refused.army == GetFocusArmy() then
        table.insert(State.refused, s.refused.why)
        Notice(Refused[s.refused.why] or "The recall can't be asked for now", 'ffb8d8e8', 5)
    end
    UpdatePanel()
end

-- for the tests: what the interface knows
function Known() return Data end
