-- Reforged AI (round 19, 2026-12-28): the numbers of the rules' tables (K), set from outside for one game: ReforgedTuning's
-- r19K = { grow = { facPerOpen = 5.5 }, campaign = { bar = 1.3 } }. For the lab's search for good numbers (lab/tune.py); a
-- game without r19K never comes here.

local Paths = {
    grow = '/moho64ui/reforged/eco/grow.lua', first = '/moho64ui/reforged/eco/first.lua', parity = '/moho64ui/reforged/eco/parity.lua',
    campaign = '/moho64ui/reforged/campaign.lua',
}

function Apply(st)
    if st.r19Tuned or not st.L or not st.L.r19K then return end
    st.r19Tuned = true
    local names = {}
    for name in st.L.r19K do table.insert(names, name) end
    table.sort(names)
    for _, name in ipairs(names) do
        local path = Paths[name] or ('/moho64ui/reforged/' .. name .. '.lua')
        local M = import(path)
        local n = 0
        for k, v in st.L.r19K[name] do
            if M.K and M.K[k] ~= nil then
                M.K[k] = v
                n = n + 1
            else
                LOG('KNOB unknown: ' .. name .. '.' .. tostring(k))
            end
        end
        LOG(string.format('KNOB army %d %s: %d set', st.index, name, n))
    end
end
