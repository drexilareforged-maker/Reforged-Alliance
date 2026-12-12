-- The interface's side of the Reforged engineering checks that need the interface to act (builder fact, 2026-12-11;
-- clean-room sim.md group D). TEST ONLY. As ui/tests/reforged_q3.lua (it sends TestQ3 and waits for the sim's 'done'
-- phase), and besides it does what the sim's checks ask of the player through Sync.TestQ3Do: a list of requests,
-- each with a number n, done once each, in order:
--   { kind = 'build', id = <unit>, bp = <blueprint>, count = n }  select the unit, order n of bp (the build menu's way)
--   { kind = 'repeat', id = <unit>, on = true | false }             the repeat-build button's way
--   { kind = 'autodeploy', ids = { ... } }                          the deploy button's right click
--   { kind = 'callback', func = <name>, args = { ... } }            a sim callback, as the player
--   { kind = 'factoryof', id = <unit>, want = <entity id or ''> }   checks the interface's factory of the unit
--   { kind = 'others', id = <unit>, want = <its factory's id> }    the order panel's select button, there and back
--   { kind = 'autodeploystate', id = <unit>, want = true | false }   what the interface was told of its auto-deploy
--   { kind = 'icon', bp = <blueprint> }                             its build icon is there
-- Run: work/fact/tools/fact_area.ps1 -Test reforged_q3_ui.lua -SimTest reforged_q3_kit_sim.lua,<area>_sim.lua
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end

local MF = '/moho64ui/reforged/mobilefactories.lua'
local done = 0
local pending = {}

local function Perform(r)
    if r.kind == 'build' then
        local u = GetUnitById(r.id)
        if u then
            SelectUnits({ u })
            local sel = GetSelectedUnits() or {}
            local f = import(MF).FactoryOf(u)
            LOG('TEST note build ' .. r.bp .. ' at tick ' .. GameTick() .. ': ' .. table.getn(sel) .. ' selected, its factory '
                .. tostring(f and f:GetEntityId()))
            IssueBlueprintCommand('UNITCOMMAND_BuildFactory', r.bp, r.count or 1)
        else
            check('the unit ' .. tostring(r.id) .. ' to build with is there', false, true)
        end
    elseif r.kind == 'repeat' then
        local u = GetUnitById(r.id)
        if u then u:ProcessInfo('SetRepeatQueue', r.on and 'true' or 'false') end
    elseif r.kind == 'autodeploy' then
        local list = {}
        for _, id in r.ids or {} do
            local u = GetUnitById(id)
            if u then table.insert(list, u) end
        end
        import(MF).ToggleAutoDeploy(list)
    elseif r.kind == 'callback' then
        SimCallback({ Func = r.func, Args = r.args })
    elseif r.kind == 'factoryof' then
        local u = GetUnitById(r.id)
        local f = u and import(MF).FactoryOf(u)
        check("the interface's factory of " .. tostring(r.id), f and f:GetEntityId() or '', r.want)
    elseif r.kind == 'autodeploystate' then
        check("the interface was told the auto-deploy of " .. tostring(r.id), import(MF).AutoDeployTold(r.id), r.want)
    elseif r.kind == 'icon' then
        local path = '/textures/ui/common/icons/units/' .. r.bp .. '_icon.dds'
        local info = DiskGetFileInfo(path)
        check("the build icon of " .. r.bp .. " is there", info ~= nil and info ~= false, true)
    elseif r.kind == 'others' then
        -- (its own thread: the panel is made again a frame after the selection changes)
        ForkThread(function()
            local orders = import('/lua/ui/game/orders.lua')
            local u = GetUnitById(r.id)
            if not u then
                check('the unit ' .. tostring(r.id) .. ' is there', false, true)
                return
            end
            SelectUnits({ u })
            WaitSeconds(0.5)
            local button = orders.ReforgedSelectOtherButton()
            check("the select button is on the mobile factory's panel", button ~= nil, true)
            local others = import(MF).Others({ u })
            check("the select button's units: its factory", others and others[1] and others[1]:GetEntityId() or '', r.want)
            if not button then return end
            button:OnClick({})
            WaitSeconds(0.5)
            local sel = GetSelectedUnits() or {}
            check('the select button selects the factory', table.getn(sel) == 1 and sel[1]:GetEntityId() or '', r.want)
            button = orders.ReforgedSelectOtherButton()
            check("the select button is on the factory's panel", button ~= nil, true)
            if not button then return end
            button:OnClick({})
            WaitSeconds(0.5)
            sel = GetSelectedUnits() or {}
            check('and back: it selects the unit', table.getn(sel) == 1 and sel[1]:GetEntityId() or '', r.id)
            SelectUnits({})
        end)
    end
end

ForkThread(function()
    WaitSeconds(5)
    local phase = nil
    local onSync = OnSync
    OnSync = function()
        onSync()
        if Sync.TestQ3 then phase = Sync.TestQ3 end
        for _, r in Sync.TestQ3Do or {} do
            if type(r) == 'table' and type(r.n) == 'number' and r.n > done then
                done = r.n
                table.insert(pending, r)
            end
        end
    end
    SimCallback({ Func = 'TestQ3', Args = {} })
    local waited = 0
    while phase ~= 'done' and waited < 900 do
        while pending[1] do
            local r = table.remove(pending, 1)
            local ok, why = pcall(Perform, r)
            if not ok then check('request ' .. tostring(r.kind) .. ' done', tostring(why), 'ok') end
        end
        WaitSeconds(0.1)
        waited = waited + 0.1
    end
    check("the sim's checks reach the end", phase, 'done')
    LOG("TEST done: " .. failed .. " failed")
end)
