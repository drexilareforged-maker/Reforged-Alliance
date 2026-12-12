-- Reforged's team recall vote, the simulation's half (ours: [U5] bugs1, 2026-12-11; built only from the clean-room notes
-- sim.md F-sim-442 and ui.md F-ui-151). The interface's half is /moho64ui/reforged/recall.lua (the Diplomacy panel's
-- Recall section, the vote panel, the chat's /recall); the order comes through our hook of /lua/SimCallbacks.lua:
--   ReforgedRecall { Army = the army the sender plays, Vote = true (yes; a request when no vote is open) | false (no) }
-- Reforged games only (the hook ignores the order in a Vanilla game).
--
-- A team may leave the battle together. Who may ask, and when (game time):
--   - a living player of a team game (an army with an ally that is not a civilian one) whose teams are locked (the
--     lobby's TeamLock), not in a campaign, and the sender must command that army (OkayToMessWithArmy);
--   - not while a living teammate is an AI;
--   - not before 5:00; not within 3 minutes of the player's own request that failed; not within a minute of the end of
--     the team's last vote; not while the team's vote is open.
-- The first yes starts a vote, as the requester's yes. A player with no living teammate leaves at once. The vote is open
-- 30 seconds and closes as soon as its outcome can't change. The team: the living allies that are not civilian ones, the
-- requester included. Up to 3 of them, every one must vote yes; more, all but one. No vote counts as no. A vote ends
-- without a result (and no waiting for the requester) when an alliance in the team breaks. A defeated player's vote is
-- refused and logged.
-- When the vote passes, every army of the team is marked recalled (ReforgedRecalled, and ReforgedTeamOut, so Share on
-- Defeat hands nothing to a teammate on the way out) and its commanders and support commanders leave the battle: they
-- can't be harmed, stop, charge for 2 seconds (the game's teleport charge and the commander's gate sound), go with the
-- game's teleport-out effect and vanish a second later, without dying (no wreck, no blast, no kill for anyone). Then
-- each army is defeated (AIBrain.OnDefeat: the unit cap shared, and its units handled by our aibrain.lua's recall rule:
-- to the enemies with Defectors, to the civilians with Civilian Desertion, otherwise the game's own end of a defeated
-- army; walls, commanders and support commanders are never handed over). Everybody is told that the team recalled.
-- When it fails, the requester waits (Rules.Mine).
--
-- What the interface hears (Sync.ReforgedRecall, our hook of /lua/UserSync.lua):
--   rules    = Rules
--   armies   = { [army] = { asked = seconds of its last failed request, voted = seconds its team's last vote ended,
--                 recalled = true, vote = { by, ends, size, need, yes, no, mine = 'yes' | 'no' } } }
--   results  = { { by, team, armies = { ... }, passed = bool, cancelled = bool } }
--   refused  = { army, why }
-- A player hears of their own team alone while the game goes on (ReforgedSeenHere: a watcher, a replay and, once the
-- game is over, every player hear of all); a recall that passed is told to everybody. GetFocusArmy is this client's own
-- and no part of the game: the Sync table goes to this client's interface alone, so every client's simulation stays the
-- same. Everything else depends only on the order's data and the simulation's state.

-- game seconds (the tests make them shorter)
Rules = { Start = 300, Mine = 180, Team = 60, Open = 30 }

local Votes = {}   -- the open votes: { by, members = { army = true }, ends, yes = {}, no = {} }
local Asked = {}   -- [army] = when its last request failed
local Voted = {}   -- [army] = when its team's last vote ended

-- for the tests: what happened, in order
State = { log = {} }
local function Note(text)
    table.insert(State.log, text)
    LOG("Reforged: recall: " .. text)
end

local function Number(a)
    return type(a) == 'number' and a == math.floor(a) and a >= 1 and a <= table.getn(ArmyBrains) and a or nil
end
local function Living(a)
    local brain = ArmyBrains[a]
    return brain and not brain:IsDefeated() and not brain.ReforgedRecalled and not ArmyIsCivilian(a)
end
-- the army's living team, itself first, then by army number
local function Team(a)
    local out = { a }
    for i in ArmyBrains do
        if i ~= a and Living(i) and IsAlly(a, i) then table.insert(out, i) end
    end
    return out
end
local function TeamGame(a)
    for i in ArmyBrains do
        if i ~= a and not ArmyIsCivilian(i) and IsAlly(a, i) then return true end
    end
    return false
end
local function TeamNumber(a)
    local setup = ScenarioInfo.ArmySetup and ScenarioInfo.ArmySetup[ArmyBrains[a].Name]
    local t = setup and tonumber(setup.Team)
    return t and t >= 2 and t - 1 or nil
end
local function VoteOf(a)
    for _, v in Votes do
        if v.members[a] then return v end
    end
    return nil
end
local function Count(set, members)
    local n = 0
    for a in set do
        if members[a] and Living(a) then n = n + 1 end
    end
    return n
end
-- the vote's team now: its members still in the game
local function Members(v)
    local list = {}
    for a in v.members do
        if Living(a) then table.insert(list, a) end
    end
    table.sort(list)
    return list
end
local function Need(size) return size <= 3 and size or size - 1 end
-- army numbers as words (table.concat takes strings alone)
local function Join(list)
    local out = {}
    for k, v in list do out[k] = tostring(v) end
    return table.concat(out, ', ')
end

-- Why the army may not ask now (a word the interface turns into words), or nil.
function Why(a)
    local options = ScenarioInfo.Options or {}
    if not Living(a) then return 'out' end
    if string.find(tostring(ScenarioInfo.type or ''), 'campaign') then return 'campaign' end
    if options.TeamLock ~= 'locked' or not TeamGame(a) then return 'teams' end
    for _, i in Team(a) do
        if ArmyBrains[i].BrainType ~= 'Human' then return 'ai' end
    end
    if VoteOf(a) then return 'open' end
    local now = GetGameTimeSeconds()
    if now < Rules.Start then return 'early' end
    if Asked[a] and now - Asked[a] < Rules.Mine then return 'mine' end
    if Voted[a] and now - Voted[a] < Rules.Team then return 'team' end
    return nil
end

local Results = {}
local function Send(refused)
    local all = {}
    for a in ArmyBrains do
        if not ArmyIsCivilian(a) then
            local row = { asked = Asked[a], voted = Voted[a], recalled = ArmyBrains[a].ReforgedRecalled or nil }
            local v = VoteOf(a)
            if v then
                local members = Members(v)
                local set = {}
                for _, m in members do set[m] = true end
                row.vote = { by = v.by, ends = v.ends, size = table.getn(members), need = Need(table.getn(members)),
                    yes = Count(v.yes, set), no = Count(v.no, set), mine = v.yes[a] and 'yes' or v.no[a] and 'no' or nil }
            end
            all[a] = row
        end
    end
    local out = Sync.ReforgedRecall or {}
    out.rules = Rules
    out.armies = ReforgedSeenHere(all)
    for _, r in Results do
        if r.passed or ReforgedSeenHere({ [r.by] = true })[r.by] then
            out.results = out.results or {}
            table.insert(out.results, r)
        end
    end
    Results = {}
    if refused and ReforgedSeenHere({ [refused.army] = true })[refused.army] then out.refused = refused end
    Sync.ReforgedRecall = out
end

-- a commander or support commander leaves the battle
local function GoHome(u)
    if not u or u.Dead or u:BeenDestroyed() then return end
    u:SetCanTakeDamage(false)
    u:SetCanBeKilled(false)
    IssueClearCommands({ u })
    u:SetImmobile(true)
    u.ReforgedRecalling = true
    u:ForkThread(function(self)
        self:PlayUnitSound('CommanderArrival')
        self:PlayTeleportChargeEffects()
        WaitSeconds(2)
        if self:BeenDestroyed() then return end
        self:PlayTeleportOutEffects()
        self:CleanupTeleportChargeEffects()
        WaitSeconds(1)
        if not self:BeenDestroyed() then self:Destroy() end
    end)
end

local function Recall(members, by)
    for _, a in members do
        ArmyBrains[a].ReforgedRecalled = true
        ArmyBrains[a].ReforgedTeamOut = true
    end
    local names = {}
    for _, a in members do
        table.insert(names, tostring(ArmyBrains[a].Nickname or a))
        for _, u in ArmyBrains[a]:GetListOfUnits(categories.COMMAND + categories.SUBCOMMANDER, false) or {} do GoHome(u) end
    end
    Note(string.format("armies %s (%s) leave the battle at %.1f s", Join(members), Join(names), GetGameTimeSeconds()))
    table.insert(Results, { by = by, team = TeamNumber(by), armies = members, passed = true })
    ForkThread(function()
        WaitSeconds(3.2)
        for _, a in members do
            local brain = ArmyBrains[a]
            if not brain:IsDefeated() then
                Note(string.format("army %d is defeated (recalled) at %.1f s", a, GetGameTimeSeconds()))
                brain:OnDefeat()
            end
        end
        import('/lua/victory.lua').CallEndGame(false, true)
        Send()
    end)
end

local function Close(v, outcome)
    for k, x in Votes do
        if x == v then
            table.remove(Votes, k)
            break
        end
    end
    local now = GetGameTimeSeconds()
    for a in v.members do Voted[a] = now end
    local members = Members(v)
    if outcome == 'passed' then
        Note(string.format("the vote of army %d passed (%d yes of %d)", v.by, Count(v.yes, v.members), table.getn(members)))
        Recall(members, v.by)
    else
        if outcome == 'failed' then Asked[v.by] = now end
        Note(string.format("the vote of army %d %s (%d yes, %d no of %d)", v.by, outcome == 'failed' and "did not pass" or "was called off",
            Count(v.yes, v.members), Count(v.no, v.members), table.getn(members)))
        table.insert(Results, { by = v.by, team = TeamNumber(v.by), armies = members, passed = false, cancelled = outcome == 'cancelled' or nil })
    end
    Send()
end

-- the outcome when it can't change any more, else nil
local function Outcome(v, timeUp)
    for a in v.members do
        for b in v.members do
            if a ~= b and Living(a) and Living(b) and not IsAlly(a, b) then return 'cancelled' end
        end
    end
    local members = Members(v)
    local set = {}
    for _, m in members do set[m] = true end
    local size = table.getn(members)
    if size == 0 then return 'cancelled' end
    local need, yes, no = Need(size), Count(v.yes, set), Count(v.no, set)
    if yes >= need then return 'passed' end
    if size - no < need or yes + no >= size or timeUp then return 'failed' end
    return nil
end

local function Watch(v)
    while VoteOf(v.by) == v do
        local outcome = Outcome(v, GetGameTimeSeconds() >= v.ends)
        if outcome then return Close(v, outcome) end
        Send()
        WaitSeconds(1)
    end
end

-- the order (our hook of /lua/SimCallbacks.lua)
function Order(data)
    if type(data) ~= 'table' then return end
    local a = Number(data.Army)
    if not a or ArmyIsCivilian(a) then return end
    -- (out of the game first: a defeated player's command of their army is taken away, and the log should say why)
    if not Living(a) then
        Note(string.format("army %d is out of the game: its vote is refused", a))
        return
    end
    if not OkayToMessWithArmy(a) then
        Note(string.format("a vote for army %d from a sender that does not command it: refused", a))
        return
    end
    local yes = data.Vote ~= false
    local v = VoteOf(a)
    if v then
        if v.yes[a] or v.no[a] then return end
        if yes then v.yes[a] = true else v.no[a] = true end
        Note(string.format("army %d votes %s", a, yes and "yes" or "no"))
        local outcome = Outcome(v, false)
        if outcome then return Close(v, outcome) end
        return Send()
    end
    if not yes then return end
    local why = Why(a)
    if why then
        Note(string.format("army %d may not ask now (%s)", a, why))
        return Send({ army = a, why = why })
    end
    local team = Team(a)
    if table.getn(team) == 1 then
        Note(string.format("army %d has no teammate left: recalled at once", a))
        Voted[a] = GetGameTimeSeconds()
        Recall(team, a)
        return Send()
    end
    v = { by = a, members = {}, ends = GetGameTimeSeconds() + Rules.Open, yes = { [a] = true }, no = {} }
    for _, m in team do v.members[m] = true end
    table.insert(Votes, v)
    Note(string.format("army %d asks its team (%s) to recall", a, Join(team)))
    ForkThread(Watch, v)
    Send()
end
