-- Reforged teleport cost tag (ours, 2026-12-11; task Q3-sim area "Teleport", built from the plain-words descriptions in
-- the clean-room notes clarifications.md section 5 and sim.md F-sim-215). While the teleport order's cursor is on
-- (the command mode 'order' with RULEUCC_Teleport; our hook of /lua/ui/game/commandmode.lua starts and stops this), a
-- small tag follows the mouse with two lines:
--   - the energy icon, the energy all the selected units that can teleport would pay to go there, and in brackets the
--     drain per second as a negative number (that energy over the longest time);
--   - the clock icon, the longest charge time among them, to one decimal.
-- Off the map (the cursor beyond the map less a border of 1, as the simulation's guard) both lines show two dashes.
-- Each unit's distance is the straight line in three dimensions (height counts), from where it stands; with Shift held, from the point of the last Move or Teleport in its
-- queue (when it has one). The simulation itself measures from where the unit is when its charge starts.
-- The cost is the simulation's (the balance package's ReforgedTeleportCost, data/fixes-stock/reforged-hook/balance/
-- lua/sim/Unit.lua): units whose blueprint has Reforged.TeleportByDistance pay by distance (flat energy plus half the
-- distance to the power 2.1, at most 2,500,000; the delay plus 0.00001 times the distance to the power 2.1, at most
-- 50 s), the others the game's own mass-and-energy cost. Kept the same by hand: a change there is a change here.
-- The game's own icons (the unit view's energy and time icons). A Vanilla game has none of this (mode.lua).

local UIUtil = import('/lua/ui/uiutil.lua')
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
local Group = import('/lua/maui/group.lua').Group

EnergyColor = 'fff7c70f'   -- the economy panel's stored-energy text
TimeColor = 'ffffffff'
EnergyIcon = '/textures/ui/common/game/unit_view_icons/energy.dds'
TimeIcon = '/textures/ui/common/game/unit_view_icons/time.dds'

-- For the tests: whether the tag is up, and its two lines as last written.
State = { shown = false, energy = '', time = '' }

local tag = false
local teleporters = {}
local frames = 0

local function Vanilla()
    return import('/moho64ui/reforged/mode.lua').Vanilla()
end

--- energy, seconds: a teleport of a unit of blueprint `bp` from `from` to `to` (the simulation's cost, see above)
function Cost(bp, from, to)
    local eco, own = bp.Economy or {}, bp.Reforged or {}
    if own.TeleportByDistance then
        local dx, dy, dz = to[1] - from[1], (to[2] or from[2]) - from[2], to[3] - from[3]
        local p = math.pow(math.sqrt(dx * dx + dy * dy + dz * dz), 2.1)
        return math.min(2500000, (own.TeleportFlatEnergy or 75000) + 0.5 * p),
               math.min(50, (own.TeleportDelay or 0) + 0.00001 * p)
    end
    local energy = (eco.BuildCostMass or 0) * (eco.TeleportMassMod or 0.01)
                 + (eco.BuildCostEnergy or 0) * (eco.TeleportEnergyMod or 0.01)
    local time = energy * (eco.TeleportTimeMod or 0.01)
    local delay = own.TeleportDelay
    if delay and delay > 0 and time > 0 then
        energy = energy * (time + delay) / time
        time = time + delay
    end
    return energy, time
end

--- Where a unit's teleport would start from: where it stands, or with `queued` the last Move or Teleport point in
--- its queue (when it has one).
function StartOf(unit, queued)
    local from = unit:GetPosition()
    if queued then
        for _, c in unit:GetCommandQueue() or {} do
            if (c.type == 'Move' or c.type == 'Teleport') and c.position then from = c.position end
        end
    end
    return from
end

--- Of these units, those that have the teleport order now.
function Teleporters(units)
    local out = {}
    for _, u in units or {} do
        if not u:IsDead() then
            local orders = GetUnitCommandData({ u }) or {}
            for _, name in orders do
                if name == 'RULEUCC_Teleport' then
                    table.insert(out, u)
                    break
                end
            end
        end
    end
    return out
end

--- The tag's two lines for those units teleporting to `to` (nil: off the map): energy text, time text, and the
--- numbers (total energy, longest time; nil off the map).
function Preview(units, to, queued)
    local size = SessionGetScenarioInfo().size or { 1024, 1024 }
    if not to or not to[1] or not to[3] or to[1] < 1 or to[3] < 1 or to[1] > size[1] - 1 or to[3] > size[2] - 1 then
        return '--', '--'
    end
    local total, longest = 0, 0
    for _, u in units do
        local energy, time = Cost(u:GetBlueprint() or {}, StartOf(u, queued), to)
        total = total + energy
        if time > longest then longest = time end
    end
    local rate = longest > 0 and total / longest or 0
    return string.format('%d (-%d)', math.floor(total + 0.5), math.floor(rate + 0.5)),
           string.format('%.1f', longest), total, longest
end

local function Line(parent, icon, color)
    local b = Bitmap(parent, icon)
    b.Width:Set(16)
    b.Height:Set(16)
    b:DisableHitTest()
    local t = UIUtil.CreateText(parent, '', 12, UIUtil.bodyFont)
    t:SetColor(color)
    t:SetDropShadow(true)
    t:DisableHitTest()
    return { icon = b, text = t }
end

local function Place(line, x, y)
    line.icon.Left:Set(x)
    line.icon.Top:Set(y)
    line.text.Left:Set(x + 19)
    line.text.Top:Set(y + 1)
end

local function Update()
    frames = frames + 1
    if math.mod(frames, 10) == 0 then teleporters = Teleporters(GetSelectedUnits()) end
    local e, t = Preview(teleporters, GetMouseWorldPos(), IsKeyDown('Shift'))
    State.energy, State.time = e, t
    tag.energy.text:SetText(e)
    tag.time.text:SetText(t)
    local at = GetMouseScreenPos()
    Place(tag.energy, at[1] + 20, at[2] + 18)
    Place(tag.time, at[1] + 20, at[2] + 36)
end

--- The teleport order's cursor is on.
function Start()
    if Vanilla() or SessionIsReplay() then return end
    if not tag then
        tag = Group(GetFrame(0))
        tag.Left:Set(0)
        tag.Top:Set(0)
        tag.Width:Set(0)
        tag.Height:Set(0)
        tag:DisableHitTest()
        tag.Depth:Set(function() return GetFrame(0):GetTopmostDepth() + 1 end)
        tag.energy = Line(tag, EnergyIcon, EnergyColor)
        tag.time = Line(tag, TimeIcon, TimeColor)
        tag.OnFrame = function(self, delta)
            local ok, why = pcall(Update)
            if not ok then
                WARN('Reforged teleport cost: ' .. tostring(why))
                Stop()
            end
        end
    end
    teleporters = Teleporters(GetSelectedUnits())
    frames = 0
    tag:Show()
    tag:SetNeedsFrameUpdate(true)
    State.shown = true
    Update()
end

--- The cursor is off (any command mode's end).
function Stop()
    if not tag or not State.shown then return end
    tag:SetNeedsFrameUpdate(false)
    tag:Hide()
    State.shown = false
    teleporters = {}
end
