-- [campsave] (2026-12-14, players' report PR-68: saving in the campaign) A campaign mission's save continued.
--
-- A saved game is the game's replay so far (special_files.cpp InternalSaveGame); loading it plays the save's own orders as
-- fast as they go, then the game is the player's (game_session.cpp ContinueSaved). An operation's script talks to the
-- interface through the beat's Sync: camera moves (Sync.CameraRequests, the interface answers OnCameraFinish when one with a
-- Callback is done: usercamera.lua), the transmissions (Sync.PlayMFDMovie and its Sync.VideoText, answered OnMovieFinished:
-- missiontext.lua), voices (Sync.Voice) and the faction choice (Sync.RequestPlayerFaction, answered FactionSelection:
-- factionselect.lua). While the save catches up the interface would play every old one again, and its answers would be
-- dropped (the player's orders do not count then). So, while it catches up, those are held back here and no sound or voice
-- plays; once it has caught up, the ones the saved game was still waiting for when it was saved are given to the
-- interface as new: the save's own answers (moho64ui_SavedGameInfo().callbacks) tell which:
--   transmissions: each one is answered once and in turn, so the first <answers in the save> were done, the rest wait;
--   camera moves: a later one takes the place of an earlier one, so the last one with a Callback waits when no
--                 OnCameraFinish came at or after its beat;
--   the faction choice: waits when the save holds no FactionSelection.
-- The camera's own settings (no Callback: the playable area, the clock, rotation) pass at once, in their order. The
-- cinematic mode (Sync.NISMode) and the input lock (Sync.LockInput / UnlockInput) are held too, and only their last state is
-- given once the game's screen is up: shown while it caught up, the cinematic bars were made before the screen and their
-- 'off' failed (gamemain.lua HideNISBars), and that beat's objectives were lost with it.
-- Both modes (a plain fix of loading). Called first in OnSync (our hook of /lua/UserSync.lua).

local held = nil      -- (this session's record while it catches up; nil in a game that is no continued save)
local pending = nil   -- (after it has caught up: what is still to be given, one transmission a beat)

local function CatchingUp()
    return rawget(_G, 'moho64ui_SavedGameCatchingUp') and moho64ui_SavedGameCatchingUp() or false
end

local function Info()
    return rawget(_G, 'moho64ui_SavedGameInfo') and moho64ui_SavedGameInfo() or nil
end

-- (no sound or voice while it catches up: also the objectives' and the interface's own)
local quiet = false
local function Quiet(on)
    if on == quiet then return end
    quiet = on
    for _, name in {'PlaySound', 'PlayVoice'} do
        local real = rawget(_G, 'SC64CampLoadReal' .. name) or rawget(_G, name)
        if real then
            rawset(_G, 'SC64CampLoadReal' .. name, real)
            if on then rawset(_G, name, function() return nil end) else rawset(_G, name, real) end
        end
    end
end

local function Hold(tick)
    -- (TODO 265: a campaign mission with several players tells itself what was answered: coop_sim.lua)
    if Sync.ReforgedCoopAnswered then held.answered = Sync.ReforgedCoopAnswered end
    if Sync.PlayMFDMovie then
        table.insert(held.movies, {movie = Sync.PlayMFDMovie, text = Sync.VideoText, tick = tick})
        Sync.PlayMFDMovie = nil
        Sync.VideoText = nil
    end
    if Sync.Voice then Sync.Voice = {} end  -- (an empty list: the game's OnSync reads it every beat)
    if Sync.NISMode then
        held.nis = Sync.NISMode
        Sync.NISMode = nil
    end
    if Sync.LockInput then held.locked = true Sync.LockInput = nil end
    if Sync.UnlockInput then held.locked = false Sync.UnlockInput = nil end
    if Sync.CameraRequests then
        local kept = {}
        for _, r in Sync.CameraRequests do
            if type(r) == 'table' and r.Callback then
                held.camera = r
                held.cameraTick = tick
            else
                table.insert(kept, r)
            end
        end
        Sync.CameraRequests = kept
    end
    if Sync.RequestPlayerFaction then
        held.faction = Sync.RequestPlayerFaction
        Sync.RequestPlayerFaction = nil
    end
end

local function Settle(info)
    local calls = Sync.ReforgedCoopAnswered or held.answered or info and info.callbacks or {}
    local function Count(name) return calls[name] and calls[name].count or 0 end
    pending = {movies = {}}
    local done = Count('OnMovieFinished')
    for i = done + 1, table.getn(held.movies) do table.insert(pending.movies, held.movies[i]) end
    local last = calls.OnCameraFinish and calls.OnCameraFinish.last or -1
    if held.camera and held.cameraTick > last then pending.camera = held.camera end
    if held.faction and Count('FactionSelection') == 0 then pending.faction = held.faction end
    if held.nis == 'on' then pending.nis = 'on' end
    if held.locked then pending.locked = true end
    LOG(string.format("SupCom 64: the saved operation has caught up: %d transmissions (%d answered in the save, %d to play), "
        .. "a camera move %s, the faction choice %s, the cinematic mode %s, the input %s", table.getn(held.movies), done, table.getn(pending.movies),
        pending.camera and ('waiting (from beat ' .. held.cameraTick .. ', the last answer at ' .. last .. ')') or 'not waiting',
        pending.faction and 'asked again' or 'not waiting', tostring(held.nis or 'never set'), pending.locked and 'locked' or 'free'))
    held = nil
end

local function Give()
    if pending.nis then
        if not Sync.NISMode then Sync.NISMode = pending.nis end
        pending.nis = nil
    end
    if pending.locked then
        if not Sync.UnlockInput then Sync.LockInput = true end
        pending.locked = nil
    end    if pending.camera then
        local list = Sync.CameraRequests or {}
        table.insert(list, pending.camera)
        Sync.CameraRequests = list
        pending.camera = nil
    end
    if pending.faction and not Sync.RequestPlayerFaction then
        Sync.RequestPlayerFaction = pending.faction
        pending.faction = nil
    end
    if pending.movies[1] and not Sync.PlayMFDMovie then
        local m = table.remove(pending.movies, 1)
        Sync.PlayMFDMovie = m.movie
        Sync.VideoText = m.text
    end
    if not pending.movies[1] and not pending.camera and not pending.faction then pending = nil end
end

-- Called first in OnSync, with this beat's Sync.
function OnSync()
    if held == nil and pending == nil then
        if not CatchingUp() then return end
        local info = Info()
        if not info then return end
        held = {movies = {}, camera = nil, cameraTick = -1, faction = nil}
        LOG("SupCom 64: a saved operation catches up (" .. tostring(info.beats) .. " beats): its transmissions, voices and camera moves held")
    end
    if held then
        if CatchingUp() then
            Quiet(true)
            Hold(GameTick())
            return
        end
        Quiet(false)
        Settle(Info())
    end
    if pending then Give() end
end
