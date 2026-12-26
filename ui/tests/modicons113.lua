-- TODO 113: the units of two or more unit mods show their own pictures in the build menu and their own strategic icons.
-- Started with at least two unit mods on (mods3-brewlan/tools/runmod.ps1 -Mods BrewLAN,fa-total-mayhem -Human). For every unit of
-- a mod the picture is looked up as the interface does (UIUtil.UIFile, then DiskGetFileInfo).
local failed = 0
local function check(what, ok) LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what) if not ok then failed = failed + 1 end end
ForkThread(function()
    WaitSeconds(2)
    local UIUtil = import('/lua/ui/uiutil.lua')
    local mods = {}
    for id, bp in __blueprints do
        local source = type(id) == 'string' and type(bp) == 'table' and bp.Source and string.lower(bp.Source)
        local _, _, mod = string.find(source or '', '^/mods/([^/]+)/')
        if mod and bp.Categories and bp.Display and not string.find(id, '/', 1, true) then
            local m = mods[mod] or { units = 0, pictures = 0, symbols = 0, named = 0, without = '' }
            mods[mod] = m
            m.units = m.units + 1
            local file = UIUtil.UIFile('/icons/units/' .. id .. '_icon.dds')
            if file and DiskGetFileInfo(file) then m.pictures = m.pictures + 1 elseif string.len(m.without) < 400 then m.without = m.without .. id .. ' ' end
            if bp.StrategicIconName then
                m.named = m.named + 1
                if DiskGetFileInfo('/textures/ui/common/game/strategicicons/' .. bp.StrategicIconName .. '_rest.dds') then m.symbols = m.symbols + 1 end
            end
        end
    end
    local n = 0
    for mod, m in mods do
        n = n + 1
        LOG(string.format('TEST note: %s: %d units, %d with a picture, strategic icons %d of %d; without: %s', mod, m.units, m.pictures, m.symbols, m.named, m.without))
        check(mod .. ': at least 95 of 100 units have their picture', m.pictures >= 0.95 * m.units)
        check(mod .. ': at least 95 of 100 strategic icons are found', m.symbols >= 0.95 * m.named)
    end
    check('two unit mods are on', n >= 2)
    LOG('TEST done: ' .. failed .. ' failed')
    ExitApplication()
end)
