categories = import('/moho64ui/loud/cats.lua').View() -- [ferry] the units' labels as LOUD's AI knows them
-- LOUD AI for Reforged: the "adaptive" bonus of the AI, written for this project from its description (LOUD AI by Sprouto
-- and the LOUD team; see CREDITS). It replaces two threads of LOUD's loudutilities.lua that are left out of this port.
--
-- What it does: an AI that chose "feedback" and/or "time" adaptive play has its bonus raised or lowered now and then,
-- within limits the lobby sets. Its income and build-rate bonus is brain:TotalCheat() = the lobby's strength (CheatValue,
-- never changed) + FeedbackCheat + TimeCheat; every change is handed to the army's cheat buffs by SetArmyPoolBuff.
--   Feedback: every ACTRatioInterval seconds (after ACTStartDelay) the AI's strength is compared with the average of its
--             enemies'; clearly behind raises FeedbackCheat by a step, clearly ahead lowers it (never below -0.3).
--   Time:     after ACTStartDelay seconds, every ACTTimeDelay seconds TimeCheat grows by ACTTimeAmount up to ACTTimeCap.
-- Lobby values (ScenarioInfo.Options): ACTStartDelay (s, 300), ACTRatioInterval (s, 60), ACTRatioScale (1.0, a multiplier
-- of the step 0.02), ACTTimeDelay (s, 300), ACTTimeAmount (0.05), ACTTimeCap (0.5). Missing values take those in brackets.

local function Opt(name, default)
    local v = tonumber((ScenarioInfo.Options or {})[name])
    if v then return v end
    return default
end

local function Alive(brain)
    return brain and not brain:IsDefeated() and brain.BuilderManagers ~= nil
end

-- a rough strength: fighting units, the big ones counted more
local function Strength(brain)
    local small = brain:GetCurrentUnits(categories.MOBILE * (categories.LAND + categories.AIR + categories.NAVAL) - categories.ENGINEER - categories.SCOUT)
    local big = brain:GetCurrentUnits(categories.MOBILE * (categories.TECH3 + categories.EXPERIMENTAL) - categories.ENGINEER)
    return small + 4 * big
end

local function EnemyAverage(brain)
    local total, n = 0, 0
    local me = brain:GetArmyIndex()
    for _, other in ArmyBrains do
        local i = other:GetArmyIndex()
        if i ~= me and not ArmyIsCivilian(i) and IsEnemy(me, i) and not other:IsDefeated() then
            total = total + Strength(other)
            n = n + 1
        end
    end
    if n == 0 then return nil end
    return total / n
end

local function Apply(brain)
    local SetArmyPoolBuff = import('/moho64ui/loud/ai/aiutilities.lua').SetArmyPoolBuff
    local ok, why = pcall(SetArmyPoolBuff, brain, brain:TotalCheat())
    if not ok then WARN("LOUD AI: the adaptive bonus of " .. tostring(brain.Nickname) .. " was not applied: " .. tostring(why)) end
end

function RatioAdaptiveCheatThread(brains)
    local interval = math.max(10, Opt('ACTRatioInterval', 60))
    local step = 0.02 * Opt('ACTRatioScale', 1.0)
    WaitSeconds(Opt('ACTStartDelay', 300))
    while brains[1] do
        for _, brain in brains do
            if Alive(brain) then
                local theirs = EnemyAverage(brain)
                if theirs then
                    local ratio = Strength(brain) / math.max(1, theirs)
                    local was = brain.FeedbackCheat or 0
                    local now = was
                    if ratio < 0.9 then now = was + step elseif ratio > 1.3 then now = was - step end
                    now = math.max(-0.3, math.min(now, 0.6))
                    if now ~= was then
                        brain.FeedbackCheat = now
                        Apply(brain)
                    end
                end
            end
        end
        WaitSeconds(interval)
    end
end

function TimeAdaptiveCheatThread(brains)
    local delay = math.max(10, Opt('ACTTimeDelay', 300))
    local amount = Opt('ACTTimeAmount', 0.05)
    local cap = Opt('ACTTimeCap', 0.5)
    WaitSeconds(Opt('ACTStartDelay', 300))
    while brains[1] do
        for _, brain in brains do
            if Alive(brain) then
                local was = brain.TimeCheat or 0
                local now = math.min(cap, was + amount)
                if now ~= was then
                    brain.TimeCheat = now
                    Apply(brain)
                end
            end
        end
        WaitSeconds(delay)
    end
end
