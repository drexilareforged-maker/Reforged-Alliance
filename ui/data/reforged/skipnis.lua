-- [skipnis] (ours, TODO 265, 2026-12-30) Skipping a cinematic of a campaign mission; the original has no way to. With several
-- players only the leading one may (coop_sim.lua), for everybody; the others read who can. Reforged games only.
--
-- A mission's script does its work between the camera moves: it makes units, gives orders, changes alliances, starts timers, and
-- what fights meanwhile goes on fighting. So nothing is left out: the game runs the cinematic at ten times the speed behind a black
-- screen. What the mission's script finds afterwards is what a watcher's finds.
--   the camera moves on the game's clock (UseGameClock), so its moves end at the same place in the script;
--   the transmissions are not shown, but answered only when their film would have ended in game time: some missions wait for that
--   (X1CA_004 and X1CA_006 start their next step with it);
--   the game's own NISMode('off') brings the speed back.
-- The faction choice (X1CA_001) ends the skipping: the choice is shown, and what follows can be skipped again.
-- The speed is no part of the simulation: a skipped cinematic keeps every PC equal, also when one is slow.
-- Called around the game's OnSync (our hook of /lua/UserSync.lua).

local SPEED = 10
local on = false        -- (a cinematic is running)
local skipping = false
local hint = false      -- (the line and the key)
local cover = false
local film = nil        -- (the transmission on screen: {name, due = the tick its film ends})
local waits = {}        -- (transmissions not shown, to be answered: {name, due})
local asked = -100

local function Allowed()
    if SessionIsReplay() then return false end
    if rawget(_G, 'moho64ui_SavedGameCatchingUp') and moho64ui_SavedGameCatchingUp() then return false end
    local ok, info = pcall(SessionGetScenarioInfo)
    return ok and info and info.type == 'campaign' and not import('/moho64ui/reforged/mode.lua').Vanilla() or false
end

-- (the ticks a transmission is on the screen: its film, and the second and a half its frame takes to open and to close)
local function Length(name)
    local ok, seconds = pcall(GetMovieDuration, name)
    return math.ceil(((ok and tonumber(seconds) or 0) + 1.5) * 10)
end

local function HintAway()
    if hint then
        RemoveInputCapture(hint)
        hint:Destroy()
        hint = false
    end
end

local function Ask()
    -- (the cinematic mode asks every PC for the normal speed as it begins: not before that has come)
    if skipping or GameTick() < asked + 5 then return end
    asked = GameTick()
    SimCallback({Func = 'ReforgedSkipCinematic', Args = {}})
end

local function Hint()
    HintAway()
    local UIUtil = import('/lua/ui/uiutil.lua')
    local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
    local Coop = import('/moho64ui/reforged/coop_ui.lua')
    local mine = not Coop.On() or Coop.IsLeader()
    local text = not Coop.On() and LOC('Esc: skip the cinematic')
        or mine and LOC('Esc: skip the cinematic for everybody')
        or string.format(LOC('%s can skip the cinematic'), Coop.LeaderName())
    hint = UIUtil.CreateText(GetFrame(0), text, 14, UIUtil.bodyFont)
    hint:SetColor('ffb0b0b0')
    hint:DisableHitTest()
    LayoutHelpers.AtHorizontalCenterIn(hint, GetFrame(0))
    LayoutHelpers.AtBottomIn(hint, GetFrame(0), 16)
    hint.Depth:Set(GetFrame(0):GetTopmostDepth() + 10)
    -- (the cinematic locks the input behind a modal window: worldview.LockInput. This one is in front of it)
    hint.HandleEvent = function(self, event)
        if event.Type == 'KeyDown' and event.KeyCode == UIUtil.VK_ESCAPE and mine then Ask() end
        return true
    end
    AddInputCapture(hint)
end

local function Cover()
    local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
    local UIUtil = import('/lua/ui/uiutil.lua')
    local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
    cover = Bitmap(GetFrame(0))
    cover:SetSolidColor('ff000000')
    LayoutHelpers.FillParent(cover, GetFrame(0))
    cover.Depth:Set(GetFrame(0):GetTopmostDepth() + 20)
    cover:DisableHitTest()
    local text = UIUtil.CreateText(cover, LOC('Skipping the cinematic'), 18, UIUtil.titleFont)
    text:DisableHitTest()
    LayoutHelpers.AtCenterIn(text, GetFrame(0))
end

local function Answers()
    while waits[1] do
        while GameTick() < waits[1].due do WaitFrames(1) end
        local name = table.remove(waits, 1).name
        SimCallback({Func = 'OnMovieFinished', Args = name})
    end
end

local function Later(name, due)
    table.insert(waits, {name = name, due = due})
    if table.getn(waits) == 1 then ForkThread(Answers) end
end

local function Stop()
    if not skipping then return end
    skipping = false
    if cover then cover:Destroy() cover = false end
    LOG('Reforged: the cinematic skipped at tick ' .. GameTick())
end

local function Start()
    if skipping or not on then return end
    skipping = true
    LOG('Reforged: skipping the cinematic from tick ' .. GameTick())
    HintAway()
    Cover()
    -- the transmission on the screen goes; the mission gets its answer when the film would have ended
    local mfd = import('/lua/ui/game/missiontext.lua').controls
    if film and mfd.movieBrackets then
        local movie = mfd.movieBrackets.movie
        if movie and movie.sound then pcall(StopSound, movie.sound, true) end
        mfd.movieBrackets:Destroy()
        mfd.movieBrackets = false
        Later(film.name, film.due)
        film = nil
    end
end

function IsSkipping()
    return skipping
end

-- Before the game's own OnSync
function Before()
    if skipping then
        if Sync.PlayMFDMovie then
            Later(Sync.PlayMFDMovie[1], GameTick() + Length(Sync.PlayMFDMovie[1]))
            Sync.PlayMFDMovie = nil
            Sync.VideoText = nil
        end
        if Sync.Voice then Sync.Voice = {} end  -- (an empty list: the game's OnSync reads it every beat)
    end
    -- (NISMode('off') asks for the speed from before the cinematic, after this)
    if Sync.NISMode == 'off' or Sync.RequestPlayerFaction or Sync.OperationComplete then
        if skipping and Sync.NISMode ~= 'off' then SetGameSpeed(0) end
        Stop()
        HintAway()
        if Sync.NISMode == 'off' or Sync.OperationComplete then on = false end
    end
end

-- After it
function After()
    if Sync.PlayMFDMovie then film = {name = Sync.PlayMFDMovie[1], due = GameTick() + Length(Sync.PlayMFDMovie[1])} end
    if Sync.NISMode == 'on' and Allowed() then
        on = true
        Hint()
    elseif Sync.ReforgedSkipCinematic then
        Start()
    elseif on and not skipping and Sync.ReforgedCoopLeader then
        Hint()
    elseif on and not skipping and not hint and not Sync.RequestPlayerFaction and Sync.CameraRequests and table.getn(Sync.CameraRequests) > 0 then
        Hint()  -- (the faction is chosen, the cinematic goes on)
    end
    if skipping and GetGameSpeed() < SPEED and import('/moho64ui/reforged/coop_ui.lua').Leads() then SetGameSpeed(SPEED) end
end
