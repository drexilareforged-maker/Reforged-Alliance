-- Economy: mass fabricators switch themselves on and off with the army's energy (builder fact, 2026-12-11; clean-room
-- F-sim-328). TEST ONLY, appended after ui/tests/reforged_q3_kit_sim.lua.
local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end

-- on: its upkeep runs (the script's own record of it)
local function On(u) return Alive(u) and u.MaintenanceConsumption == true end

local function CountOn(list)
    local n = 0
    for _, u in list do
        if On(u) then n = n + 1 end
    end
    return n
end

-- every tick for `ticks`: the number on; the biggest fall and rise from one tick to the next
local function Watch(list, ticks)
    local seen, fall, rise, last = {}, 0, 0, CountOn(list)
    for i = 1, ticks do
        WaitTicks(1)
        local n = CountOn(list)
        fall = math.max(fall, last - n)
        rise = math.max(rise, n - last)
        table.insert(seen, n)
        last = n
    end
    return seen, fall, rise, last
end

local function Line(seen)
    local s = ''
    for i, n in seen do s = s .. (i > 1 and ' ' or '') .. tostring(n) end
    return s
end

local function Changes(seen)
    local n = 0
    for i = 2, table.getn(seen) do
        if seen[i] ~= seen[i - 1] then n = n + 1 end
    end
    return n
end

Q3Tests['economy 1 fabricators follow the energy'] = function(T)
    local brain = ArmyBrains[T.army]
    local mode = 'give'
    brain:GiveStorage('ENERGY', 20000)
    ForkThread(function()
        while mode ~= 'stop' do
            if mode == 'give' then
                brain:GiveResource('ENERGY', 3000)
            elseif mode == 'drain' then
                brain:TakeResource('ENERGY', 1000000)
            end
            WaitTicks(1)
        end
    end)
    local fabs = {}
    for i = 1, 10 do table.insert(fabs, T.spawn('ueb1104', -30 + (i - 1) * 6, 44)) end
    WaitTicks(30)
    T.check('10 tech 2 fabricators on with the storage full', CountOn(fabs), 10)
    -- a big drain: the storage emptied every tick
    mode = 'drain'
    local seen, fall, rise, last = Watch(fabs, 25)
    T.note('on, tick by tick, under the drain: ' .. Line(seen))
    if T.reforged then
        T.check('under the drain: never more than one switched off in a tick', fall <= 1, true)
        T.check('under the drain: one a tick (10 changes)', Changes(seen) >= 9, true)
        T.check('under the drain: all off', last, 0)
        T.check('their production toggles are not touched', fabs[1]:GetScriptBit('RULEUTC_ProductionToggle'), false)
    else
        T.check('Vanilla: no fabricator switches itself off', last, 10)
    end
    -- the storage recovers
    mode = 'give'
    seen, fall, rise, last = Watch(fabs, 40)
    T.note('on, tick by tick, as the storage recovers: ' .. Line(seen))
    if T.reforged then
        T.check('recovering: never more than one switched on in a tick', rise <= 1, true)
        T.check('recovering: one a tick (10 changes)', Changes(seen) >= 9, true)
    end
    T.check('recovered: all on', last, 10)
    -- the player's own switch
    fabs[1]:SetScriptBit('RULEUTC_ProductionToggle', true)
    WaitTicks(1)
    T.check('switched off by the player: off', On(fabs[1]), false)
    WaitTicks(20)
    T.check('switched off by the player: still off with the storage full', On(fabs[1]), false)
    fabs[1]:SetScriptBit('RULEUTC_ProductionToggle', false)
    if T.reforged then
        T.check('switched on by the player: back in the list as off', On(fabs[1]), false)
        T.waitFor(function() return On(fabs[1]) end, 2)
        T.check('then switched on by the rule with the storage full', On(fabs[1]), true)
    else
        T.check('Vanilla: switched on by the player: on', On(fabs[1]), true)
    end
    -- one the player switched off is not switched on, also after a drain and a recovery
    fabs[2]:SetScriptBit('RULEUTC_ProductionToggle', true)
    mode = 'drain'
    WaitTicks(20)
    mode = 'give'
    WaitTicks(40)
    T.check('a fabricator the player switched off stays off through a drain and a recovery', On(fabs[2]), false)
    T.check('the others are back on', CountOn(fabs), 9)
    mode = 'stop'
    T.clear(fabs)
    brain:GiveStorage('ENERGY', 0)
end
