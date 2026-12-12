-- [Q3-ui2] (2026-12-11) The hotbuild cycle's preview strip (ours; the community's hotbuild has one: ui.md F-ui-017 and
-- F-ui-018). After a hotbuild key, a row of the family's choices the selection can build, centred across the screen at
-- three quarters of its height: the current pick fully seen, the others at 40%. It stays for half the cycle's reset time
-- (the Options' "Cycle Reset Time (ms)"), then fades out over the other half. A factory's choosing (several units of a
-- family to pick from: hotbuild.lua's Choose) keeps it up, without fading, until the choosing ends. Off with the
-- Options' "Enable Cycle Preview for Hotbuild". Only the player's own picture: nothing is sent anywhere.

local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
local Group = import('/lua/maui/group.lua').Group
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')

local SIZE = 48   -- (an icon's side, before the interface's scale)
local GAP = 4

local strip = nil      -- the row on screen, or nil
local shownAt = 0      -- (the fading thread's own mark: a newer strip stops an older one's fading)

-- For the tests: what the strip shows now (nil when none): { ids, index, fading }
State = nil

local function IconOf(entry)
    -- (a template: its first building's icon)
    local id = entry
    if type(entry) == 'table' then id = entry.templateData and entry.templateData[3] and entry.templateData[3][1] end
    local bp = id and __blueprints[id]
    local name = bp and bp.Display and bp.Display.IconName
    local file = name and ('/textures/ui/common/icons/units/' .. name .. '_icon.dds') or nil
    if not file or DiskGetFileInfo(file) == false then file = '/textures/ui/common/icons/units/default_icon.dds' end
    return file
end

function Enabled()
    local ok, v = pcall(function() return import('/lua/user/prefs.lua').GetOption('reforged_hotbuild_preview') end)
    return not (ok and (v == 0 or v == false))
end

function Hide()
    shownAt = shownAt + 1
    if strip and not IsDestroyed(strip) then strip:Destroy() end
    strip = nil
    State = nil
end

-- The strip for `list` (blueprints, or templates), `index` the current pick; `fadeSeconds`: the reset time (nil: no
-- fading, until Hide)
function Show(list, index, fadeSeconds)
    Hide()
    if not Enabled() or not list or not list[1] then return end
    local parent = GetFrame(0)
    local n = table.getn(list)
    local g = Group(parent)
    g.Depth:Set(function() return parent.Depth() + 200 end)
    g.Width:Set(function() return (n * SIZE + (n - 1) * GAP) end)
    g.Height:Set(function() return (SIZE) end)
    g.Left:Set(function() return parent.Left() + (parent.Width() - g.Width()) / 2 end)
    g.Top:Set(function() return parent.Top() + parent.Height() * 0.75 - g.Height() / 2 end)
    g:DisableHitTest(true)
    local ids = {}
    for i, entry in list do
        local b = Bitmap(g, IconOf(entry))
        b.Width:Set(function() return (SIZE) end)
        b.Height:Set(function() return (SIZE) end)
        local at = i - 1
        b.Left:Set(function() return g.Left() + (at * (SIZE + GAP)) end)
        b.Top:Set(g.Top)
        b:DisableHitTest()
        b.full = (i == index) and 1 or 0.4
        b:SetAlpha(b.full)
        table.insert(ids, type(entry) == 'table' and (entry.name or 'template') or entry)
    end
    strip = g
    State = { ids = ids, index = index, fading = fadeSeconds ~= nil }
    if fadeSeconds then
        shownAt = shownAt + 1
        local mine = shownAt
        ForkThread(function()
            WaitSeconds(fadeSeconds / 2)
            local steps = 10
            for s = 1, steps do
                if shownAt ~= mine or not strip or IsDestroyed(g) then return end
                local k = 1 - s / steps
                g:ApplyFunction(function(c) if c.full then c:SetAlpha(c.full * k) end end)
                WaitSeconds(fadeSeconds / 2 / steps)
            end
            if shownAt == mine then Hide() end
        end)
    end
end

function Shown() return strip ~= nil and not IsDestroyed(strip) end
