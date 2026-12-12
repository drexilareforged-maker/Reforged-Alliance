-- [ui3] Factories start on repeat build (ours, 2026-12-11; Q3-ui3, ui.md F-ui-076). With the Options' "Factories Default To
-- Repeat Build" on, the first time each factory of the player's own is selected its repeat build is switched on (the
-- game's own switch of the build panel's repeat box); after that the player's own choice stands. A factory never
-- selected stays as it is. Reforged games only: a Vanilla game's factories start off. Called from our hook of
-- /lua/ui/game/rallypoint.lua (OnSelectionChanged, which the game's own selection change calls).
local Prefs = import('/lua/user/prefs.lua')

-- for the tests: the factories dealt with (by entity id as text)
State = { seen = {}, count = 0 }
local MostKept = 5000

function Enabled()
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    if not ok or vanilla then return false end
    local v = Prefs.GetOption('reforged_factory_repeat')
    return v == 1 or v == true or v == 'on'
end

-- the newly selected units of the player's that are factories not dealt with yet get their repeat build on
function Selected(selection)
    if type(selection) ~= 'table' or not Enabled() then return end
    local focus = GetFocusArmy()
    local turned = false
    for _, u in selection do
        if u and not u:IsDead() and u:GetArmy() == focus and u:IsInCategory('FACTORY') then
            local id = tostring(u:GetEntityId())
            if not State.seen[id] then
                if State.count > MostKept then State.seen, State.count = {}, 0 end
                State.seen[id] = true
                State.count = State.count + 1
                if not u:IsRepeatQueue() then
                    u:ProcessInfo('SetRepeatQueue', 'true')
                    turned = true
                end
            end
        end
    end
    if turned then
        -- the build panel's repeat box shows it at once
        ForkThread(function()
            WaitSeconds(0.2)
            pcall(function()
                local C = import('/lua/ui/game/construction.lua')
                if C.controls and C.controls.constructionTab and C.controls.constructionTab:IsChecked() and C.controls.extraBtn1 then
                    C.controls.extraBtn1:SetCheck(true, true)
                end
            end)
        end)
    end
end
