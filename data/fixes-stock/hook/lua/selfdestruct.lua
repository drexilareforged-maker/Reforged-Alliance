-- [cmd] Reforged's self-destruct (ours, 2026-12-11; task AQ item 3, built from the plain-words description in
-- the clean-room notes sim-p1.md, F-sim-019 and F-sim-020). Joined to the end of the original game's
-- /lua/selfdestruct.lua with the engine's script fixes; the game's own ToggleSelfDestruct above stays as it is and is
-- what a Vanilla game uses. A Reforged game's interface sends ReforgedSelfDestruct { instant = bool } with the
-- selection instead (our hook of /lua/ui/game/confirmunitdestroy.lua, /moho64ui/reforged/selfdestruct.lua); the
-- callback is taken in data/fixes-stock/hook/lua/SimCallbacks.lua, never in a Vanilla game.
--
-- What changes from the game's own:
--   - the units are the command's own selection (those its sender may command), not a list of ids in the message;
--   - the countdown (5 s, the game's own on-screen counter) checks that the unit is still there before killing it;
--   - a few units have no countdown: the key kills them at once (DiesAtOnce below);
--   - instant: every unit of the selection dies in the same tick, no countdown, no toggle;
--   - when a defeated army's units go to a teammate (the lobby's Share on Defeat, 'allies') and the selection holds a
--     commander, only the commanders are destroyed and the rest of the selection is left alone: the army's units then
--     go to the teammate as that option says, instead of being blown up together with the commander.
-- Every other player sees "<player> self-destructed N units" (Sync.ReforgedSelfDestructed; our hook of
-- /lua/UserSync.lua): for the instant key, and for countdowns started (not for countdowns called off).
-- The toggle is the game's: when any unit of the selection counts down already, every countdown of the selection is
-- called off and nothing new starts; otherwise every unit starts. Tutorials have none (as the game's own).
-- Everything here depends only on the simulation's state: every player's simulation and every replay does the same.
do
    -- units the key kills at once instead of counting down, by blueprint id: the Cybran Fire Beetle (its own blast is
    -- what it is for)
    local DiesAtOnce = { xrl0302 = true }
    local CountdownSeconds = 5

    local function Alive(u)
        return u and not u.Dead and not u:BeenDestroyed()
    end

    -- the selection as the order may touch it: units still there, of an army the sender may command
    local function Usable(units)
        local out = {}
        for _, u in (type(units) == 'table' and units or {}) do
            if type(u) == 'table' and u.BeenDestroyed and Alive(u) and OkayToMessWithArmy(u:GetArmy()) then
                table.insert(out, u)
            end
        end
        return out
    end

    local function Countdown(u)
        local id = u:GetEntityId()
        StartCountdown(id)
        u.SelfDestructThread = ForkThread(function()
            WaitSeconds(CountdownSeconds)
            if Alive(u) then u:Kill() end
        end)
    end

    -- what the other players are told: { army, count, instant }
    local function Report(list, instant)
        if not list[1] then return end
        if not Sync.ReforgedSelfDestructed then Sync.ReforgedSelfDestructed = {} end
        table.insert(Sync.ReforgedSelfDestructed, { army = list[1]:GetArmy(), count = table.getn(list), instant = instant })
    end

    local function CallOff(u)
        if u.SelfDestructThread then
            KillThread(u.SelfDestructThread)
            u.SelfDestructThread = false
            CancelCountdown(u:GetEntityId())
        end
    end

    -- data = { instant = bool }; units: the command's selection
    function ReforgedSelfDestruct(data, units)
        if ScenarioInfo.tutorial == true then return end
        local list = Usable(units)
        if not list[1] then return end
        if (ScenarioInfo.Options or {}).ReforgedShare == 'allies' then
            local commanders = EntityCategoryFilterDown(categories.COMMAND, list)
            if commanders[1] then list = commanders end
        end
        if type(data) == 'table' and data.instant then
            -- (a unit counting down dies too; its countdown then finds it gone)
            Report(list, true)
            for _, u in list do
                if Alive(u) then u:Kill() end
            end
            return
        end
        local any = false
        for _, u in list do
            if u.SelfDestructThread then any = true break end
        end
        if any then
            for _, u in list do CallOff(u) end
            return
        end
        Report(list, false)
        for _, u in list do
            if DiesAtOnce[u:GetUnitId()] then
                if Alive(u) then u:Kill() end
            else
                Countdown(u)
            end
        end
    end
end
