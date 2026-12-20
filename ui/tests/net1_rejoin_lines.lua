-- [net1] ONLINE_EXTRA of ui/tests/online_direct.lua for the J7 runs (net1_online.ps1 -Extra): in the player who stays (the host),
-- every chat line of the leaving/rejoining notes (ui/data/reforged/playerlines.lua) with the tick and the clock when it came,
-- until the run's last tick. Lua 5.0: no % operator, no # operator.
function ONLINE_EXTRA(WaitFor, check)
    if ONLINE_ROLE ~= 'host' then return end
    local P = import('/moho64ui/reforged/playerlines.lua')
    local runTo = tonumber(rawget(_G, 'ONLINE_RUN_TO')) or 400
    local shown = 0
    local t0 = moho64ui_WallSeconds()
    WaitFor(function()
        while shown < table.getn(P.Lines) do
            shown = shown + 1
            local l = P.Lines[shown]
            LOG(string.format("TEST note: LINE tick=%d at=%.1f s | %s %s", GameTick(), moho64ui_WallSeconds() - t0, tostring(l.name), tostring(l.text)))
        end
        return GameTick() >= runTo - 3
    end, runTo)
end
