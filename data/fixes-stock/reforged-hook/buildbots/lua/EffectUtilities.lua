-- [supcom-fork] (2026-12-12, builder fact) Cybran build drones are kept by their builder (the clean-room notes
-- F-sim-312). A Reforged hook (package "buildbots": joined to the end of /lua/EffectUtilities.lua, in its chunk, only in
-- a Reforged game). The small drones (ura0001) a Cybran builder shows while it builds are made once and kept on the
-- builder (builder.ReforgedBuildBots), not put in its build effects bag:
--   * SpawnBuildBots makes only the drones missing from the number asked, and sends them all to guard the new job;
--     they cannot be hurt or killed, are not targets and cannot be selected.
--   * A builder with no job and no order waiting calls them back; each one that reaches it (within 2) is gone.
--     If it is moved meanwhile they are called to its new place; when a transport takes it up they are gone at once
--     (TODO 106, 2026-12-26: they hung where it had stood).
--   * The job they were sent to is finished or gone: they are called back whatever order waits (TODO 341, 2027-01-01: the
--     drones of an engineer that went on to assist, patrol or help another ran after the finished experimental for good).
--     A job only stopped with an order waiting, such as the next one it walks to, keeps them out.
--   * When the builder dies or is removed they blow up one after another over about a second.
--   * CreateCybranEngineerBuildEffects joins a beam to every drone, the builder's build bones taken in turn when there
--     are more drones than bones.
-- (The count rule for engineers and engineering stations is in the package's /lua/cybranunits.lua; a commander's own
--  count, given by its script, is kept.)
do
    local function Live(u) return u and not u.Dead and not u:BeenDestroyed() end

    local function Watch(builder)
        if builder.ReforgedBotWatch then return end
        builder.ReforgedBotWatch = true
        ForkThread(function()
            while true do
                WaitTicks(5)
                local bots = {}
                for _, b in builder.ReforgedBuildBots or {} do
                    if not b:BeenDestroyed() then table.insert(bots, b) end
                end
                builder.ReforgedBuildBots = bots
                if builder.Dead or builder:BeenDestroyed() then
                    local n = table.getn(bots)
                    for _, b in bots do
                        if not b:BeenDestroyed() then
                            b:SetCanBeKilled(true)
                            b:Kill()
                        end
                        WaitTicks(math.max(1, math.floor(10 / math.max(n, 1))))
                    end
                    return
                end
                if not bots[1] then
                    builder.ReforgedBotWatch = nil
                    return
                end
                if builder:IsUnitState('Attached') and not builder:IsUnitState('Building') then
                    for _, b in bots do b:Destroy() end
                    builder.ReforgedBuildBots = {}
                    builder.ReforgedBotsCalled = nil
                    builder.ReforgedBotWatch = nil
                    return
                end
                -- (a builder with an order waiting, such as the next job it is walking to, is not idle: its drones stay,
                -- but only while their own job is not done)
                local job = builder.ReforgedBotsJob
                local over = not job or job.Dead or job:BeenDestroyed() or job:GetFractionComplete() >= 1
                local focus = builder:GetFocusUnit()
                local busy = builder:IsUnitState('Building') or builder:IsUnitState('Repairing')
                if busy or (focus and not (over and focus == job)) or (not over and (builder:GetCommandQueue() or {})[1]) then
                    builder.ReforgedBotsCalled = nil
                else
                    local p = builder:GetPosition()
                    local c = builder.ReforgedBotsCalled
                    if not c or VDist2(p[1], p[3], c[1], c[3]) >= 2 then
                        builder.ReforgedBotsCalled = { p[1], p[2], p[3] }
                        IssueClearCommands(bots)
                        IssueMove(bots, p)
                    end
                    for _, b in bots do
                        local q = b:GetPosition()
                        if VDist2(p[1], p[3], q[1], q[3]) < 2 then b:Destroy() end
                    end
                end
            end
        end)
    end

    function SpawnBuildBots(builder, unitBeingBuilt, numBots, BuildEffectsBag)
        local army = builder:GetArmy()
        local bots = {}
        for _, b in builder.ReforgedBuildBots or {} do
            if Live(b) then
                if table.getn(bots) < numBots then table.insert(bots, b) else b:Destroy() end
            end
        end
        local x, y, z = unpack(builder:GetPosition())
        local qx, qy, qz, qw = unpack(builder:GetOrientation())
        local angle = (2 * math.pi) / math.max(numBots, 1)
        local yVec = (builder:GetBlueprint().SizeY or 1) * 0.5
        for i = table.getn(bots), numBots - 1 do
            local xVec = math.sin(180 + i * angle) * 0.5
            local zVec = math.cos(180 + i * angle) * 0.5
            local bot = CreateUnit('ura0001', army, x + xVec, y + yVec, z + zVec, qx, qy, qz, qw, 'Air')
            if bot then
                bot:SetCanTakeDamage(false)
                bot:SetCanBeKilled(false)
                bot:SetDoNotTarget(true)
                bot:SetUnSelectable(true)
                bot.ReforgedBotOf = builder
                table.insert(bots, bot)
            end
        end
        builder.ReforgedBuildBots = bots
        builder.ReforgedBotsCalled = nil
        builder.ReforgedBotsJob = unitBeingBuilt
        if bots[1] then
            IssueClearCommands(bots)
            if unitBeingBuilt and not unitBeingBuilt:BeenDestroyed() then IssueGuard(bots, unitBeingBuilt) end
            Watch(builder)
        end
        return bots
    end

    function CreateCybranEngineerBuildEffects(builder, BuildBones, BuildBots, BuildEffectsBag)
        if not BuildBones or not BuildBones[1] then return end
        local army = builder:GetArmy()
        for _, vBone in BuildBones do
            for _, vEffect in EffectTemplate.CybranBuildUnitBlink01 do
                BuildEffectsBag:Add(CreateAttachedEmitter(builder, vBone, army, vEffect))
            end
            WaitSeconds(util.GetRandomFloat(0.2, 1))
        end
        if builder:BeenDestroyed() then return end
        local n, i = table.getn(BuildBones), 0
        for _, vBot in BuildBots or {} do
            if vBot and not vBot:BeenDestroyed() then
                BuildEffectsBag:Add(AttachBeamEntityToEntity(builder, BuildBones[math.mod(i, n) + 1], vBot, -1, army,
                    '/effects/emitters/build_beam_03_emit.bp'))
                i = i + 1
            end
        end
    end
end
