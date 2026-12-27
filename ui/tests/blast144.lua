-- (ours, 2026-12-27; TODO 144) pictures of explosions by day, Reforged look and original look, moment by moment:
-- <dir>/<look>-<kind>-<n>.png. The folder from the game option Blast144Dir; Blast144Only: kinds to do (numbers, commas).
local KINDS = {
    { 'shell', 'ual0304', 18 }, { 'shell', 'url0304', 18 }, { 'shell', 'uel0304', 12 }, { 'shell', 'xsl0304', 18 }, { 'shell', 'url0103', 12 },
    { 'fall', 'uea0304', 6 }, { 'fall', 'uaa0203', 6 }, { 'die', 'uel0201', 4 }, { 'die', 'url0303', 4 }, { 'die', 'ueb1202', 4 },
}
ForkThread(function()
    WaitSeconds(4)
    local items = {}
    for _, tab in import('/lua/options/options.lua').options do for _, it in tab.items or {} do if it.key then items[it.key] = it end end end
    local o = SessionGetScenarioInfo().Options or {}
    local dir = "D:/sc64-build/round99/blast/" .. (o.Blast144Dir or "now") .. "/"
    local only = o.Blast144Only and (',' .. string.gsub(o.Blast144Only, '%.', ',') .. ',')
    local got, before = nil, _G.OnSync
    _G.OnSync = function() if Sync.Blast144 then got = Sync.Blast144 end return before() end
    for _, look in { o.Blast144Look or 'remastered' } do
        items.remaster_look.set('remaster_look', look, false)
        if o.Blast144Hour then ConExecute('remaster_time_of_day ' .. o.Blast144Hour) WaitSeconds(2) end
        WaitSeconds(1)
        for i, k in KINDS do
            if not only or string.find(only, ',' .. i .. ',', 1, true) then
                got = nil
                SimCallback({ Func = 'Blast144', Args = { a = GetFocusArmy(), b = 3, how = k[1], bp = k[2], n = i } }, false)
                local w = GetSystemTimeSeconds() while not got do WaitSeconds(0.05) if GetSystemTimeSeconds() - w > 10 then LOG('TEST FAIL no answer of the simulation') ExitApplication() return end end
                GetCamera('WorldCamera'):SnapTo(got, { 3.1415927, 1.05, 0 }, 55)
                local t0, n = GetSystemTimeSeconds(), 0
                while GetSystemTimeSeconds() - t0 < k[3] do
                    n = n + 1
                    moho64ui_CaptureForTests(string.format('%s%s-%02d-%03d.png', dir, look, i, n))
                    WaitSeconds(0.1)
                end
                LOG('TEST note ' .. look .. ' ' .. k[2] .. ' pictures ' .. n)
            end
        end
    end
    LOG('TEST done') ExitApplication()
end)
