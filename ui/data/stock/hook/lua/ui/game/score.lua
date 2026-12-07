-- [supcom-fork] Reforged (ours, 2026-12-01; the user: "add a count for the real game speed and not just what you adjust
-- the game speed to. So if I set it to twenty as an example, it should be likely less than that and I need it to
-- reflect that"). This file is a hook: the program reads it after the game's /lua/ui/game/score.lua, which stays as it
-- is. The score panel's clock says the speed asked for, as the original does ("12:34 (+20)"), and now the speed the
-- game really keeps: "12:34 (+20, real +13)". The real one is measured, game time against the PC's clock over the last
-- three seconds, on the game's own scale (each +10 ten times as fast: the engine's rate is 10^(speed/10)). A game whose
-- speed isn't adjustable says its real speed only when it falls behind ("12:34 (real -3)"). Paused: the original's
-- line alone.
ReforgedRealSpeed = { samples = {}, real = nil }

local function ReforgedMeasure()
    local s = ReforgedRealSpeed.samples
    local now, game = CurrentTime(), GetGameTimeSeconds()
    table.insert(s, { now, game })
    while table.getn(s) > 2 and now - s[1][1] > 3 do table.remove(s, 1) end
    local first = s[1]
    local dt = now - first[1]
    if dt < 1 then return ReforgedRealSpeed.real end
    local m = (game - first[2]) / dt
    if m <= 0.01 then
        ReforgedRealSpeed.real = nil  -- (paused)
    else
        ReforgedRealSpeed.real = 10 * math.log10(m)
    end
    return ReforgedRealSpeed.real
end

-- The clock's line written again with the real speed (after the original's own: its No Rush count down is left alone)
function ReforgedClock()
    if not (controls and controls.time) then return end
    local real = ReforgedMeasure()
    local options = (SessionGetScenarioInfo() or {}).Options or {}
    if options.ReforgedMode == 'vanilla' then return end  -- (a Vanilla game: the game's own clock)
    local noRush = options.NoRushOption and options.NoRushOption ~= 'Off' and tonumber(options.NoRushOption)
    if noRush and noRush * 60 > GetGameTimeSeconds() then return end
    if real == nil then return end
    local shown = math.floor(real + 0.5)
    local text
    if options.GameSpeed == 'adjustable' then
        text = string.format("%s (%+d, real %+d)", GetGameTime(), GetGameSpeed(), shown)
    elseif shown < 0 then
        text = string.format("%s (real %+d)", GetGameTime(), shown)
    end
    if text then
        ReforgedRealSpeed.text = text
        controls.time:SetText(text)
    end
end

local ReforgedGameOnBeat = _OnBeat
function _OnBeat()
    ReforgedGameOnBeat()
    ReforgedClock()
end

local ReforgedGameSpeedChanged = NoteGameSpeedChanged
function NoteGameSpeedChanged(newSpeed)
    ReforgedGameSpeedChanged(newSpeed)
    ReforgedClock()
end
