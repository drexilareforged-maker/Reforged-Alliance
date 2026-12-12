-- [ui3] Pause and resume rules in a multiplayer game (ours, 2026-12-11; Q3-ui3, ui.md F-ui-089). Reforged games only.
-- The player who paused can resume at any time. Anyone else can resume only after the pause has lasted 10 seconds; before
-- that, pressing resume posts to everyone in the chat "wants to resume the game but has to wait N seconds" and nothing
-- else happens (the game stays paused, the pause button shows it). A pause asked for while the game is paused is
-- ignored by the program already. In a single-player game, in a replay and once the game is over a resume is
-- immediate and nothing is posted. The rule is the interface's (the program's own pause is in its command stream
-- and takes any player's resume); it is applied to the global SessionResume, so every button and key that resumes
-- goes through it. Called from our hook of /lua/ui/game/gamemain.lua.
local WaitSeconds_ = 10      -- how long the pause must have lasted before another player may resume
local PostEvery = 1          -- a note in the chat at most this often

-- for the tests: who paused (the command source's number), when (the clock's seconds), what was last posted
State = { by = nil, since = nil, posted = nil, postedAt = nil, denied = 0, resumedBy = nil, resumedAt = nil, named = 0 }

function Reforged()
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and not vanilla
end

-- a game with other players in it that is still going: the rule is on
function Applies()
    if not Reforged() or SessionIsReplay() or SessionIsGameOver() then return false end
    local names = SessionGetCommandSourceNames and SessionGetCommandSourceNames() or {}
    return table.getn(names) > 1
end

-- the program has told the interface the game is paused by command source `by`
function Paused(by)
    State.by = by
    State.since = GetSystemTimeSeconds()
end

function Resumed()
    State.by, State.since = nil, nil
end

-- [ui3] (2026-12-12; F-ui-089, the resume banner) who resumed: the program's Sync.ResumedBy (engine batch 4, Reforged only:
-- the command source's number, once, in the Sync after the Resume that ended the pause) comes here from our hook of
-- /lua/UserSync.lua; the Game Resumed banner (our hook of /lua/ui/game/tabs.lua) takes it and names that player under
-- "Game Resumed", as the pause banner names who paused ("By <name>"; not for the player's own resume).
function ResumedBy(source)
    if type(source) ~= 'number' then return end
    State.resumedBy = source
    State.resumedAt = GetSystemTimeSeconds()
end

-- the source the banner names now: told in the last two seconds and not taken yet; nil when none
function Resumer()
    if State.resumedBy and State.resumedAt and GetSystemTimeSeconds() - State.resumedAt < 2 then return State.resumedBy end
    return nil
end

-- the same, taken: the next banner does not name them again
function TakeResumer()
    local by = Resumer()
    State.resumedBy, State.resumedAt = nil, nil
    return by
end

-- true when this player may resume now; else false and the seconds still to wait
function MayResume()
    if not Applies() or not State.by or not State.since then return true end
    if State.by == SessionGetLocalCommandSource() then return true end
    local left = WaitSeconds_ - (GetSystemTimeSeconds() - State.since)
    if left <= 0 then return true end
    return false, math.ceil(left)
end

-- a resume was refused with `left` seconds to wait: the chat is told, the pause button put back
function Denied(left)
    State.denied = State.denied + 1
    local now = GetSystemTimeSeconds()
    if not State.postedAt or now - State.postedAt >= PostEvery then
        State.postedAt = now
        State.posted = string.format("wants to resume the game but has to wait %d second%s", left, left == 1 and '' or 's')
        SessionSendChatMessage({ to = 'all', Chat = true, text = State.posted })
    end
    -- (the pause button went up as it was pressed: shown down again, as the program's own pause does it)
    pcall(function() import('/lua/ui/game/tabs.lua').OnPause(true, State.by, nil, false) end)
end
