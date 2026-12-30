local file_exists = function(name)
    local file = DiskGetFileInfo(name)
    if file == false or file == nil then
        return false
    else
        return true
    end
end

local SimPing = import("/lua/simping.lua")
local M28UnitInfo = import('/mods/M28AI-Reforged/lua/AI/M28UnitInfo.lua')
local M28Utilities = import('/mods/M28AI-Reforged/lua/AI/M28Utilities.lua')
local M28Team = import('/mods/M28AI-Reforged/lua/AI/M28Team.lua')
local M28Overseer = import('/mods/M28AI-Reforged/lua/AI/M28Overseer.lua')
local M28Profiler = import('/mods/M28AI-Reforged/lua/AI/M28Profiler.lua')
local M28Economy = import('/mods/M28AI-Reforged/lua/AI/M28Economy.lua')
local M28Map = import('/mods/M28AI-Reforged/lua/AI/M28Map.lua')
local M28Conditions = import('/mods/M28AI-Reforged/lua/AI/M28Conditions.lua')
local Compat = import('/mods/M28AI-Reforged/reforged/compat.lua') --Reforged: chat and voice

--Reforged: the simulation holds the same text on every PC, whatever its language. A line of the game's stays its tag (the interface puts in the
--words); with text behind the tag, as in a unit's blueprint, it is that text
function LOC(sText)
    if type(sText) == 'string' and string.sub(sText, 1, 5) == '<LOC ' then
        local iTagEnd = string.find(sText, '>', 1, true)
        if iTagEnd and iTagEnd < string.len(sText) then return string.sub(sText, iTagEnd + 1) end
    end
    return sText
end

tiM28VoiceTauntByType = {} --[x] = string for the type of voice taunt (functionref), returns gametimeseconds it was last issued
bConsideredSpecificMessage = false --set to true by any AI, e.g. for start of game messages (not implemented, see M27 for example implementation)
bSentSpecificMessage = false
bSentCheatMessage = false --true if we have sent message about forcing cheat to be enabled
reftiPersonalMessages = 'PersMessgs' --against aiBrains, used to track how long since we sent a personal message to this brain

iTimeOfLastAudioMessage = -100 --Time of last audio message being sent, used to avoid multiple audio messages playing at the same time
tbAssignedPersonalities = {} --M28 brains assigned a particular 'personality' for purposes of voice taunts
refiAssignedPersonality = 'M28ChatPers' --Assigned against the brain, indicates characters pecific voice taunts to consider
refiFletcher = 1
refiHall = 2
refiCelene = 3
refiRhiza = 4
refiVendetta = 5
refiAmalia = 6 --Only 1 voice message so want to be very low likelihood - doesnt get included with the other aeon by default but instead used as a backup once all other Aeon are used
refiKael = 7
refiGari = 8
refiDostya = 9
refiHex5 = 10
refiBrackman = 11
refiQAI = 12
refiThelUuthow = 13
refiOumEoshi = 14 --will also use SethIavow
tiPersonalitiesByFaction = {} --Will be set by AssignAIPersonalityAndRating
tsPersonalityNames = {[refiFletcher] = 'Fletcher', [refiHall] = 'Hall', [refiCelene] = 'Celene', [refiRhiza] = 'Rhiza', [refiVendetta] = 'Vendetta', [refiAmalia] = 'Amalisa', [refiKael] = 'Kael', [refiGari] = 'Gari', [refiDostya] = 'Dostya', [refiHex5]='Hex5', [refiBrackman] = 'Brackman', [refiQAI]='QAI', [refiThelUuthow]='ThelUuthow', [refiOumEoshi]='OumEoshi'}

--Against specific unit
refbGivenUnitRelatedMessage = 'M28ChtUnitMs' --true if given unitspecific message involving this (used e.g. for ondamaged trigger for an experimental)

--Against brain
refiTimeSentCustomEndOfGameMessage = 'M28ChtEOGCs' --Gametimeseconds if given custom end of game message so ignore normal message

--Other global variables
iNukeGloatingMessagesSent = 0

function SendSuicideMessage(aiBrain)
    --See the taunt.lua for a full list of taunts; recommended to manually use these via soundcue and bank info so can avoid voice audio overlapping
    --Below was based on M27 - not actually used so commented out
    M28Utilities.ErrorHandler('Old code, usage should be reviewed', true)
    --[[
    local sFunctionRef = 'SendSuicideMessage'
    if GetGameTimeSeconds() - (tiM28VoiceTauntByType[sFunctionRef] or -10000) > 60 then

        aiBrain.LastVocTaunt = GetGameTimeSeconds()
        local iFactionIndex = aiBrain:GetFactionIndex()
        local tTauntsByFaction = {
            [M28UnitInfo.refFactionUEF] = {7,22},
            [M28UnitInfo.refFactionAeon] = {28, 38},
            [M28UnitInfo.refFactionCybran] = {82, 84},
            [M28UnitInfo.refFactionSeraphim] = {82, 94},
            [M28UnitInfo.refFactionNomads] = {82}
        }
        local iTauntOptions
        local iTauntTableRef
        local sTauntChatCode = 82
        if M28Utilities.IsTableEmpty(tTauntsByFaction[iFactionIndex]) == false then
            iTauntOptions = table.getn(tTauntsByFaction[iFactionIndex])
            iTauntTableRef = math.random(1, iTauntOptions)
            sTauntChatCode = tTauntsByFaction[iFactionIndex][iTauntTableRef]
        end

        LOG(sFunctionRef..': Sent chat message '..sTauntChatCode) --Log so in replays can see if this triggers since chat doesnt show properly
        Compat.SendAIChat('all', aiBrain:GetArmyIndex(), '/'..sTauntChatCode) --QAI I cannot be defeated.
        tiM28VoiceTauntByType[sFunctionRef] = GetGameTimeSeconds()
    end--]]
end

function SendForkedGloatingMessage(aiBrain, iOptionalDelay, iOptionalTimeBetweenTaunts)
    --Call via sendgloatingmessage
    --Sends a taunt message after waiting iOptionalDelay, provided we havent sent one within 60s or iOptionalTimeBetweenTaunts
    local sFunctionRef = 'SendForkedGloatingMessage'
    local bDebugMessages = false if M28Profiler.bGlobalDebugOverride == true then   bDebugMessages = true end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)

    if iOptionalDelay then
        M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)
        WaitSeconds(iOptionalDelay)
        M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)
    end
    if bDebugMessages == true then LOG(sFunctionRef..': iOptionalTimeBetweenTaunts='..(iOptionalTimeBetweenTaunts or 'nil')..'; tiM28VoiceTauntByType[sFunctionRef]='..(tiM28VoiceTauntByType[sFunctionRef] or 'nil')..'; Cur game time='..GetGameTimeSeconds()) end

    if GetGameTimeSeconds() - (tiM28VoiceTauntByType[sFunctionRef] or -10000) > (iOptionalTimeBetweenTaunts or 60) then
        local iFactionIndex = aiBrain:GetFactionIndex()
        local tTauntsByFaction = {
            [M28UnitInfo.refFactionUEF] = {1,4,7,16},
            [M28UnitInfo.refFactionAeon] = {26, 28, 30,39,40,41},
            [M28UnitInfo.refFactionCybran] = {58, 59, 60, 62, 74, 77, 78, 79, 81},
            [M28UnitInfo.refFactionSeraphim] = {94,97,98},
            [M28UnitInfo.refFactionNomads] = {81}
        }
        local iTauntOptions
        local iTauntTableRef
        local sTauntChatCode = 81
        if M28Utilities.IsTableEmpty(tTauntsByFaction[iFactionIndex]) == false then
            iTauntOptions = table.getn(tTauntsByFaction[iFactionIndex])
            iTauntTableRef = math.random(1, iTauntOptions)
            sTauntChatCode = tTauntsByFaction[iFactionIndex][iTauntTableRef]
        end
        if bDebugMessages == true then LOG(sFunctionRef..': Will send chat with taunt code '..sTauntChatCode) end

        LOG(sFunctionRef..': Sent chat message '..sTauntChatCode) --Log so in replays can see if this triggers since chat doesnt show properly
        Compat.SendAIChat('all', aiBrain:GetArmyIndex(), '/'..sTauntChatCode)

        tiM28VoiceTauntByType[sFunctionRef] = GetGameTimeSeconds()
    end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)
end

function SendGenericGloatingMessage(aiBrain, iOptionalDelayInSeconds, iOptionalTimeBetweenTaunts)
    --Note: Not recommended to use generally since it risks voice taunts overlapping
    ForkThread(SendForkedGloatingMessage, aiBrain, iOptionalDelayInSeconds, iOptionalTimeBetweenTaunts)
end

function SendGloatingMessage(aiBrain, iDelayBeforeSending, iMinDelayBetweenSimilarMessages)
    local sFunctionRef = 'SendGloatingMessage'
    local bDebugMessages = false if M28Profiler.bGlobalDebugOverride == true then   bDebugMessages = true end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)
    if not(aiBrain[refiAssignedPersonality]) or (aiBrain[refiAssignedPersonality] == refiQAI and (not(aiBrain:GetFactionIndex() == M28UnitInfo.refFactionCybran) or (M28Map.bIsCampaignMap and not(aiBrain.Nickname == 'QAI') and not(aiBrain.Name == 'QAI')))) then
        SendGenericGloatingMessage(aiBrain, iDelayBeforeSending, iMinDelayBetweenSimilarMessages)
    else
        local tsPotentialMessages = {}
        local tsCueByMessageIndex = {}
        local tsBankBymessageIndex = {}
        local oBrainToSendMessage = aiBrain

        local tsPotentialTeamMessages = {}
        local tsTeamCueIndex = {}
        local tsTeamBankIndex = {}

        function AddPotentialMessage(sMessage, sOptionalCue, sOptionalBank, bIsTeamMessage)
            if bIsTeamMessage then
                table.insert(tsPotentialTeamMessages, sMessage)
                if sOptionalCue and sOptionalBank then
                    local iRef = table.getn(tsPotentialTeamMessages)
                    tsTeamCueIndex[iRef] = sOptionalCue
                    tsTeamBankIndex[iRef] = sOptionalBank
                end

            else
                table.insert(tsPotentialMessages, sMessage)
                if sOptionalCue and sOptionalBank then
                    local iRef = table.getn(tsPotentialMessages)
                    tsCueByMessageIndex[iRef] = sOptionalCue
                    tsBankBymessageIndex[iRef] = sOptionalBank
                end
            end
        end

        if oBrainToSendMessage[refiAssignedPersonality] == refiFletcher then
            AddPotentialMessage(LOC('<LOC X06_T01_860_010>'), 'X06_Fletcher_T01_03047', 'X06_VO')
            AddPotentialMessage(LOC('<LOC XGG_MP1_100_010>'), 'XGG_Fletcher_MP1_04575', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_110_010>'), 'XGG_Fletcher_MP1_04576', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_120_010>'), 'XGG_Fletcher_MP1_04577', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_140_010>'), 'XGG_Fletcher_MP1_04579', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_150_010>'), 'XGG_Fletcher_MP1_04580', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_160_010>'), 'XGG_Fletcher_MP1_04581', 'XGG')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiHall then
            AddPotentialMessage(LOC('<LOC XGG_MP1_030_010>'), 'XGG_Hall__04568', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_040_010>'), 'XGG_Hall__04569', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_050_010>'), 'XGG_Hall__04570', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_080_010>'), 'XGG_Hall__04573', 'XGG')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiGari then
            AddPotentialMessage(LOC('<LOC X01_M02_161_010>'), 'X01_Gari_M02_04245', 'X01_VO')
            AddPotentialMessage(LOC('<LOC X01_T01_040_010>'), 'X01_Gari_T01_04514', 'X01_VO')
            AddPotentialMessage(LOC('<LOC X01_T01_060_010>'), 'X01_Gari_T01_04516', 'X01_VO')
            AddPotentialMessage(LOC('<LOC X01_T01_070_010>'), 'X01_Gari_T01_04517', 'X01_VO')
            AddPotentialMessage(LOC('<LOC X01_T01_110_010>'), 'X01_Gari_T01_04521', 'X01_VO')

            --Does enemy have UEF and we dont?
            local bHaveUEFOnTeam = false
            local bEnemyHasUEF = false
            local bEnemyHasAeon = false
            for iBrain, oBrain in ArmyBrains do
                if not(oBrain.M28IsDefeated) and not(M28Conditions.IsCivilianBrain(aiBrain)) and not(oBrain:IsDefeated()) then
                    if oBrain.M28Team == oBrainToSendMessage.M28Team and not(oBrain == aiBrain) then
                        if oBrain:GetFactionIndex() == M28UnitInfo.refFactionUEF then
                            bHaveUEFOnTeam = true
                        end
                    elseif IsEnemy(oBrain:GetArmyIndex(), aiBrain:GetArmyIndex()) then
                        if oBrain:GetFactionIndex() == M28UnitInfo.refFactionUEF then
                            bEnemyHasUEF = true
                        elseif oBrain:GetFactionIndex() == M28UnitInfo.refFactionAeon then
                            bEnemyHasAeon = true
                        end
                    end
                end
            end
            if not(bHaveUEFOnTeam) and bEnemyHasUEF then
                AddPotentialMessage(LOC('<LOC X01_M02_250_010>'), 'X01_Gari_M02_03664', 'X01_VO')
            end
            --Does enemy have Aeon and we dont?
            if bEnemyHasAeon then
                AddPotentialMessage(LOC('<LOC X01_M02_270_010>'), 'X01_Gari_M02_03668', 'X01_VO')
            end
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiRhiza then
            --Does enemy have UEF and we dont?
            local bEnemyHasAeon = false
            for iBrain, oBrain in ArmyBrains do
                if not(oBrain.M28IsDefeated) and not(M28Conditions.IsCivilianBrain(aiBrain)) and not(oBrain:IsDefeated()) then
                    if not(oBrain.M28Team == oBrainToSendMessage.M28Team) and IsEnemy(oBrain:GetArmyIndex(), aiBrain:GetArmyIndex()) then
                        if oBrain:GetFactionIndex() == M28UnitInfo.refFactionAeon then
                            bEnemyHasAeon = true
                            break
                        end
                    end
                end
            end

            if bEnemyHasAeon then
                AddPotentialMessage(LOC('<LOC X01_M02_270_020>'), 'X01_Rhiza_M02_03669', 'X01_VO')
            end
            AddPotentialMessage(LOC('<LOC X06_T01_900_010>'), 'X06_Rhiza_T01_03050', 'X06_VO')
            AddPotentialMessage(LOC('<LOC X06_T01_910_010>'), 'X06_Rhiza_T01_03051', 'X06_VO')
            AddPotentialMessage(LOC('<LOC X06_T01_920_010>'), 'X06_Rhiza_T01_03052', 'X06_VO')
            AddPotentialMessage(LOC('<LOC X06_T01_930_010>'), 'X06_Rhiza_T01_03053', 'X06_VO')
            AddPotentialMessage(LOC('<LOC XGG_MP1_170_010>'), 'XGG_Rhiza_MP1_04582', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_180_010>'), 'XGG_Rhiza_MP1_04583', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_190_010>'), 'XGG_Rhiza_MP1_04584', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_220_010>'), 'XGG_Rhiza_MP1_04587', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_240_010>'), 'XGG_Rhiza_MP1_04589', 'XGG')
            if IsTeamCoalition(aiBrain.M28Team) then AddPotentialMessage(LOC('<LOC X06_T01_950_010>'), 'X06_Rhiza_T01_03055', 'X06_VO') end
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiKael then
            AddPotentialMessage(LOC('<LOC X03_M02_115_020>'), 'X03_Kael_M02_04368', 'X03_VO')
            AddPotentialMessage(LOC('<LOC XGG_MP1_280_010>'), 'XGG_Kael_MP1_04593', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_290_010>'), 'XGG_Kael_MP1_04594', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_310_010>'), 'XGG_Kael_MP1_04596', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_320_010>'), 'XGG_Kael_MP1_04597', 'XGG')

        elseif oBrainToSendMessage[refiAssignedPersonality] == refiCelene then
            AddPotentialMessage(LOC('<LOC X02_T01_090_010>'), 'X02_Celene_T01_04544', 'X02_VO')
            AddPotentialMessage(LOC('<LOC X02_T01_095_010>'), 'X02_Celene_T01_04545', 'X02_VO')
            AddPotentialMessage(LOC('<LOC X02_T01_070_010>'), 'X02_Celene_T01_04542', 'X02_VO')
            AddPotentialMessage(LOC('<LOC X02_T01_090_010>'), 'X02_Celene_T01_04544', 'X02_VO')

        elseif oBrainToSendMessage[refiAssignedPersonality] == refiVendetta then
            local bHaveTeammates = false
            for iBrain, oBrain in ArmyBrains do
                if oBrain.M28Team == oBrainToSendMessage.M28Team and not(oBrain==oBrainToSendMessage) and not(oBrain.M28IsDefeated) and not(oBrain:IsDefeated()) then
                    bHaveTeammates = true
                    break
                end
            end
            local bEnemyHasAeon = false
            local bEnemyHasCybran = false
            for iBrain, oBrain in ArmyBrains do
                if not(oBrain.M28IsDefeated) and not(M28Conditions.IsCivilianBrain(aiBrain)) and not(oBrain:IsDefeated()) then
                    if not(oBrain.M28Team == oBrainToSendMessage.M28Team) and IsEnemy(oBrain:GetArmyIndex(), aiBrain:GetArmyIndex()) then
                        if oBrain:GetFactionIndex() == M28UnitInfo.refFactionAeon then
                            bEnemyHasAeon = true
                        elseif oBrain:GetFactionIndex() == M28UnitInfo.refFactionCybran then
                            bEnemyHasCybran = true
                        end
                    end
                end
            end

            if bHaveTeammates then
                AddPotentialMessage(LOC('<LOC X06_T01_500_010>'), 'X06_Vedetta_T01_03012', 'X06_VO')
            end

            if bEnemyHasCybran then
                AddPotentialMessage(LOC('<LOC X06_T01_520_010>'), 'X06_Vedetta_T01_03014', 'X06_VO')
            end
            if bEnemyHasAeon then
                AddPotentialMessage(LOC('<LOC X06_T01_540_010>'), 'X06_Vedetta_T01_03016', 'X06_VO')
            end
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiDostya then
            AddPotentialMessage(LOC('<LOC XGG_MP1_340_010>'), 'XGG_Dostya_MP1_04599', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_370_010>'), 'XGG_Dostya_MP1_04602', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_380_010>'), 'XGG_Dostya_MP1_04603', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_390_010>'), 'XGG_Dostya_MP1_04604', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_400_010>'), 'XGG_Dostya_MP1_04605', 'XGG')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiBrackman then
            AddPotentialMessage(LOC('<LOC XGG_MP1_410_010>'), 'XGG_Brackman_MP1_04606', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_420_010>'), 'XGG_Brackman_MP1_04607', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_430_010>'), 'XGG_Brackman_MP1_04608', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_450_010>'), 'XGG_Brackman_MP1_04610', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_460_010>'), 'XGG_Brackman_MP1_04611', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_470_010>'), 'XGG_Brackman_MP1_04612', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_480_010>'), 'XGG_Brackman_MP1_04613', 'XGG')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiHex5 then
            AddPotentialMessage(LOC('<LOC X05_T01_150_010>'), 'X05_Hex5_T01_04429', 'X05_VO')
            AddPotentialMessage(LOC('<LOC XGG_MP1_580_010>'), 'XGG_Hex5_MP1_04623', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_610_010>'), 'XGG_Hex5_MP1_04626', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_620_010>'), 'XGG_Hex5_MP1_04627', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_640_010>'), 'XGG_Hex5_MP1_04629', 'XGG')

        elseif oBrainToSendMessage[refiAssignedPersonality] == refiQAI then
            AddPotentialMessage(LOC('<LOC X02_T01_210_010>'), 'X02_QAI_T01_04557', 'X02_VO')
            AddPotentialMessage(LOC('<LOC X02_T01_220_010>'), 'X02_QAI_T01_04558', 'X02_VO')

            local bNoUEFOrAeonTeammate = true
            local bEnemyHasHuman = false
            for iBrain, oBrain in ArmyBrains do
                if not(oBrain.M28IsDefeated) and not(M28Conditions.IsCivilianBrain(aiBrain)) and not(oBrain:IsDefeated()) then
                    if oBrain.M28Team == oBrainToSendMessage.M28Team and not(oBrain == aiBrain) then
                        if oBrain:GetFactionIndex() == M28UnitInfo.refFactionUEF then
                            bNoUEFOrAeonTeammate = false
                        elseif oBrain:GetFactionIndex() == M28UnitInfo.refFactionAeon then
                            bNoUEFOrAeonTeammate = false
                        end
                    elseif IsEnemy(oBrain:GetArmyIndex(), aiBrain:GetArmyIndex()) then
                        if oBrain:GetFactionIndex() == M28UnitInfo.refFactionUEF then
                            bEnemyHasHuman = true
                        elseif oBrain:GetFactionIndex() == M28UnitInfo.refFactionAeon then
                            bEnemyHasHuman = true
                        end
                    end
                end
            end
            if bEnemyHasHuman and bNoUEFOrAeonTeammate then
                AddPotentialMessage(LOC('<LOC X02_T01_180_010>'), 'X02_QAI_T01_04554', 'X02_VO')
            end
            AddPotentialMessage(LOC('<LOC XGG_MP1_550_010>'), 'XGG_QAI_MP1_04620', 'XGG')

        elseif oBrainToSendMessage[refiAssignedPersonality] == refiOumEoshi then
            AddPotentialMessage(LOC('<LOC X04_M03_055_010>'), 'X04_Oum-Eoshi_M03_04402', 'X04_VO')
            AddPotentialMessage(LOC('<LOC X04_T01_030_010>'), 'X04_Oum-Eoshi_T01_04385', 'X04_VO')
            --If against non-Seraphim
            local bEnemyHasNoSeraphim = true
            local bWeHaveNoUEF = true
            local bEnemyHasUEF = false
            for iBrain, oBrain in ArmyBrains do
                if not(oBrain.M28IsDefeated) and not(M28Conditions.IsCivilianBrain(aiBrain)) and not(oBrain:IsDefeated()) then
                    if oBrain.M28Team == oBrainToSendMessage.M28Team and not(oBrain == aiBrain) then
                        if oBrain:GetFactionIndex() == M28UnitInfo.refFactionUEF then
                            bWeHaveNoUEF = false
                        elseif oBrain:GetFactionIndex() == M28UnitInfo.refFactionAeon then
                            bWeHaveNoUEF = false
                        end
                    elseif IsEnemy(oBrain:GetArmyIndex(), aiBrain:GetArmyIndex()) then
                        if oBrain:GetFactionIndex() == M28UnitInfo.refFactionSeraphim then
                            bEnemyHasNoSeraphim = false
                        elseif oBrain:GetFactionIndex() == M28UnitInfo.refFactionUEF then
                            bEnemyHasUEF = true
                        end
                    end
                end
            end

            if bEnemyHasNoSeraphim and bWeHaveNoUEF then
                AddPotentialMessage(LOC('<LOC X04_M03_057_010>'), 'X04_Oum-Eoshi_M03_04404', 'X04_VO')
            end
            if bEnemyHasUEF and bWeHaveNoUEF then
                AddPotentialMessage(LOC('<LOC X04_M03_090_010>'), 'X04_Oum-Eoshi_M03_03767', 'X04_VO')
            end
            AddPotentialMessage(LOC('<LOC X01_T01_250_010>'), 'X01_seraphim_T01_05123', 'X01_VO')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiThelUuthow then
            AddPotentialMessage(LOC('<LOC X06_T01_240_010>'), 'X06_Thel-Uuthow_T01_02976', 'X06_VO')

            local bEnemyHasNoSeraphim = true
            local bEnemyHasCybran = false
            local bWeHaveNoUEF = true
            local bWeHaveNoCybran = true
            for iBrain, oBrain in ArmyBrains do
                if not(oBrain.M28IsDefeated) and not(M28Conditions.IsCivilianBrain(aiBrain)) and not(oBrain:IsDefeated()) then
                    if oBrain.M28Team == oBrainToSendMessage.M28Team and not(oBrain == aiBrain) then
                        if oBrain:GetFactionIndex() == M28UnitInfo.refFactionUEF then
                            bWeHaveNoUEF = false
                        elseif oBrain:GetFactionIndex() == M28UnitInfo.refFactionCybran then
                            bWeHaveNoCybran = false
                        end
                    elseif IsEnemy(oBrain:GetArmyIndex(), aiBrain:GetArmyIndex()) then
                        if oBrain:GetFactionIndex() == M28UnitInfo.refFactionSeraphim then
                            bEnemyHasNoSeraphim = false
                        elseif oBrain:GetFactionIndex() == M28UnitInfo.refFactionCybran then
                            bEnemyHasCybran = true
                        end
                    end
                end
            end

            if bEnemyHasNoSeraphim and bWeHaveNoUEF then
                AddPotentialMessage(LOC('<LOC X06_T01_190_010>'), 'X06_Thel-Uuthow_T01_02971', 'X06_VO')
            end
            if bEnemyHasCybran and bWeHaveNoCybran then
                AddPotentialMessage(LOC('<LOC X06_T01_210_010>'), 'X06_Thel-Uuthow_T01_02973', 'X06_VO')
            end
            AddPotentialMessage(LOC('<LOC X06_T01_260_010>'), 'X06_Thel-Uuthow_T01_02978', 'X06_VO')
        end

        if bDebugMessages == true then LOG(sFunctionRef..': Finished getting potential global and team messages, tsPotentialMessages='..repru(tsPotentialMessages)..'; tsPotentialTeamMessages='..repru(tsPotentialTeamMessages)..'; oBrainToSendMessage='..(oBrainToSendMessage.Nickname or 'nil')) end
        local bSendGlobal = true
        local bSendTeam = true
        if M28Utilities.IsTableEmpty(tsPotentialMessages) == false and M28Utilities.IsTableEmpty(tsPotentialTeamMessages) == false then
            if math.random(1,2) == 1 then bSendGlobal = false else bSendTeam = false end
        end
        if bSendGlobal and M28Utilities.IsTableEmpty(tsPotentialMessages) == false and oBrainToSendMessage then
            local iRand = math.random(1, table.getn(tsPotentialMessages))
            --SendMessage(aiBrain, sMessageType, sMessage,                          iOptionalDelayBeforeSending, iOptionalTimeBetweenMessageType, bOnlySendToTeam, bWaitUntilHaveACU, sOptionalSoundCue, sOptionalSoundBank)
            SendMessage(oBrainToSendMessage, 'Taunt'..(oBrainToSendMessage[refiAssignedPersonality] or 0), tsPotentialMessages[iRand], iDelayBeforeSending, iMinDelayBetweenSimilarMessages, false, M28Map.bIsCampaignMap, tsCueByMessageIndex[iRand], tsBankBymessageIndex[iRand])
        end
        if bSendTeam and M28Utilities.IsTableEmpty(tsPotentialTeamMessages) == false and oBrainToSendMessage then
            local iRand = math.random(1, table.getn(tsPotentialTeamMessages))
            --SendMessage(aiBrain, sMessageType, sMessage,                          iOptionalDelayBeforeSending, iOptionalTimeBetweenMessageType, bOnlySendToTeam, bWaitUntilHaveACU, sOptionalSoundCue, sOptionalSoundBank)
            SendMessage(oBrainToSendMessage, oBrainToSendMessage.M28Team..'Taunt'..(oBrainToSendMessage[refiAssignedPersonality] or 0), tsPotentialTeamMessages[iRand], iDelayBeforeSending, iMinDelayBetweenSimilarMessages, true, M28Map.bIsCampaignMap, tsTeamCueIndex[iRand], tsTeamBankIndex[iRand])
        end
    end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)
end

function SendForkedMessageForSpecialUseOnly(aiBrain, sMessageType, sMessage, iOptionalDelayBeforeSending, iOptionalTimeBetweenMessageType, bOnlySendToTeam, bWaitUntilHaveACU, sOptionalSoundCue, sOptionalSoundBank, oOptionalOnlyBrainToSendTo)
    --WARNING: Use SendMessage rather than this to reduce risk of error

    --If just sending a message rather than a taunt then can use this. sMessageType will be used to check if we have sent similar messages recently with the same sMessageType
    --if bOnlySendToTeam is true then will both only consider if message has been sent to teammates before (not all AI), and will send via team chat
            --Overridden by oOptionalOnlyBrainToSendTo
    --bWaitUntilHaveACU - if this is true then will wait until aiBrain has an ACU (e.g. use for start of game messages in campaign)
    local sFunctionRef = 'SendForkedMessageForSpecialUseOnly'
    local bDebugMessages = false if M28Profiler.bGlobalDebugOverride == true then   bDebugMessages = true end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)
    if bDebugMessages == true then LOG(sFunctionRef..': start of code, aiBrain='..aiBrain.Nickname..'; sMessage='..sMessage..'; iOptionalDelayBeforeSending='..(iOptionalDelayBeforeSending or 'nil')..'; iOptionalTimeBetweenMessageType='..(iOptionalTimeBetweenMessageType or 'nil')..'; bOnlySendToTeam='..tostring(bOnlySendToTeam or false)..'; sOptionalSoundCue='..(sOptionalSoundCue or 'nil')..'; Time='..GetGameTimeSeconds()) end
    --Do we have allies?
    if not(bOnlySendToTeam) or oOptionalOnlyBrainToSendTo or table.getn(M28Team.tTeamData[aiBrain.M28Team][M28Team.subreftoFriendlyHumanAndAIBrains]) > 1 then

        if (iOptionalDelayBeforeSending or 0) > 0 then
            M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)
            WaitSeconds(iOptionalDelayBeforeSending)
            M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)
        end

        local bAbort = false

        if bWaitUntilHaveACU then
            local iCount = 0

            while M28Utilities.IsTableEmpty( aiBrain:GetListOfUnits(categories.COMMAND, false, true)) do
                M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)
                WaitSeconds(1)
                M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)
                iCount = iCount + 1
                if aiBrain.M28IsDefeated or aiBrain:IsDefeated() then
                    bAbort = true
                    break
                elseif GetGameTimeSeconds() >= 600 and ScenarioInfo.Options.Victory == 'decapitation' then
                    break
                end
                --FA Mission 6 - end up waiting more than 6m, so changed to 400s
                if iCount >= 400 then
                    if bDebugMessages == true then LOG(sFunctionRef..'; iCount='..iCount..'; setting bAbort to true') end
                    M28Utilities.ErrorHandler('Waited '..iCount..' times so wont send chat message '..sMessage..' by brain '..aiBrain.Nickname)
                    bAbort = true
                    break
                end
            end
            if not(bAbort) and (M28Map.bIsCampaignMap or GetGameTimeSeconds() <= 500) then
                local tFriendlyACUs = aiBrain:GetListOfUnits(categories.COMMAND, false, true)
                if M28Utilities.IsTableEmpty(tFriendlyACUs) then
                    bAbort = true
                end
            end
        end
        if bDebugMessages == true then LOG(sFunctionRef..': bWaitUntilHaveACU='..tostring(bWaitUntilHaveACU)..'; bAbort='..tostring(bAbort)) end

        if not(bAbort) then
            local iTimeSinceSentSimilarMessage
            if oOptionalOnlyBrainToSendTo then
                iTimeSinceSentSimilarMessage = GetGameTimeSeconds() - (oOptionalOnlyBrainToSendTo[reftiPersonalMessages][sMessageType] or -1000000000)
            elseif bOnlySendToTeam then
                iTimeSinceSentSimilarMessage = GetGameTimeSeconds() - (M28Team.tTeamData[aiBrain.M28Team][M28Team.reftiTeamMessages][sMessageType] or -1000000000)
            else
                iTimeSinceSentSimilarMessage = GetGameTimeSeconds() - (tiM28VoiceTauntByType[sMessageType] or -1000000000)
            end

            if bDebugMessages == true then LOG(sFunctionRef..': sMessageType='..(sMessageType or 'nil')..'; iOptionalTimeBetweenTaunts='..(iOptionalTimeBetweenMessageType or 'nil')..'; tiM28VoiceTauntByType[sMessageType]='..(tiM28VoiceTauntByType[sMessageType] or 'nil')..'; Cur game time='..GetGameTimeSeconds()..'; iTimeSinceSentSimilarMessage='..iTimeSinceSentSimilarMessage) end

            if iTimeSinceSentSimilarMessage > (iOptionalTimeBetweenMessageType or 60) then
                local bCancelAsAudioLikelyPlaying = false
                if sOptionalSoundCue and GetGameTimeSeconds() - iTimeOfLastAudioMessage <= 4 then
                    bCancelAsAudioLikelyPlaying = true
                end
                if bDebugMessages == true then LOG(sFunctionRef..': bCancelAsAudioLikelyPlaying='..tostring(bCancelAsAudioLikelyPlaying)) end
                if not(bCancelAsAudioLikelyPlaying) then
                    if oOptionalOnlyBrainToSendTo then
                        if not(oOptionalOnlyBrainToSendTo[reftiPersonalMessages]) then oOptionalOnlyBrainToSendTo[reftiPersonalMessages] = {} end
                        oOptionalOnlyBrainToSendTo[reftiPersonalMessages][sMessageType] = GetGameTimeSeconds()
                        Compat.SendAIChat(oOptionalOnlyBrainToSendTo:GetArmyIndex(), aiBrain:GetArmyIndex(), sMessage)
                        if bDebugMessages == true then LOG(sFunctionRef..': sent private message to brain '..oOptionalOnlyBrainToSendTo.Nickname) end
                    elseif bOnlySendToTeam then
                        Compat.SendAIChat('allies', aiBrain:GetArmyIndex(), sMessage)
                        if not(M28Team.tTeamData[aiBrain.M28Team][M28Team.reftiTeamMessages]) then M28Team.tTeamData[aiBrain.M28Team][M28Team.reftiTeamMessages] = {} end
                        M28Team.tTeamData[aiBrain.M28Team][M28Team.reftiTeamMessages][sMessageType] = GetGameTimeSeconds()
                        if bDebugMessages == true then LOG(sFunctionRef..': Sent a team chat message to allies of '..aiBrain.Nickname) end
                    else
                        Compat.SendAIChat('all', aiBrain:GetArmyIndex(), sMessage)
                        tiM28VoiceTauntByType[sMessageType] = GetGameTimeSeconds()
                        if bDebugMessages == true then LOG(sFunctionRef..': sent a team chat message') end
                    end
                    if sOptionalSoundCue and sOptionalSoundBank then
                        local iOptionalTeamArmyIndex
                        if bOnlySendToTeam and aiBrain.GetArmyIndex then
                            iOptionalTeamArmyIndex = aiBrain:GetArmyIndex()
                        end
                        SendAudioMessage(sOptionalSoundCue, sOptionalSoundBank, 0, iOptionalTeamArmyIndex)
                    end
                end
                LOG(sFunctionRef..': M28 Sent chat message from brain '..aiBrain.Nickname..' at time='..math.floor(GetGameTimeSeconds())..'. Is oOptionalOnlyBrainToSendTo nil='..tostring(oOptionalOnlyBrainToSendTo == nil)..'; bOnlySendToTeam='..tostring(bOnlySendToTeam)..'; sMessageType='..sMessageType..'; sMessage='..sMessage) --Log so in replays can see if this triggers since chat doesnt show properly
            end
            if bDebugMessages == true then LOG(sFunctionRef..': tiM28VoiceTauntByType='..repru(tiM28VoiceTauntByType)..'; M28Team.tTeamData[aiBrain.M28Team][M28Team.reftiTeamMessages='..repru(M28Team.tTeamData[aiBrain.M28Team][M28Team.reftiTeamMessages])) end
        end
    end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)
end

function SendMessage(aiBrain, sMessageType, sMessage, iOptionalDelayBeforeSending, iOptionalTimeBetweenMessageType, bOnlySendToTeam, bWaitUntilHaveACU, sOptionalSoundCue, sOptionalSoundBank, oOptionalOnlyBrainToSendTo)
    --Fork thread as backup to make sure any unforseen issues dont break the code that called this
    ForkThread(SendForkedMessageForSpecialUseOnly, aiBrain, sMessageType, sMessage, iOptionalDelayBeforeSending, iOptionalTimeBetweenMessageType, bOnlySendToTeam, bWaitUntilHaveACU, sOptionalSoundCue, sOptionalSoundBank, oOptionalOnlyBrainToSendTo)
end

--[[function SendGameCompatibilityWarning(aiBrain, sMessage, iOptionalDelay, iOptionalTimeBetweenTaunts)
    local sFunctionRef = 'SendGameCompatibilityWarning'
    local bDebugMessages = false if M28Profiler.bGlobalDebugOverride == true then   bDebugMessages = true end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)

    if iOptionalDelay then
        M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)
        WaitSeconds(iOptionalDelay)
        M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)
    end
    if bDebugMessages == true then LOG(sFunctionRef..': iOptionalTimeBetweenTaunts='..(iOptionalTimeBetweenTaunts or 'nil')..'; tiM28VoiceTauntByType[sFunctionRef]='..(tiM28VoiceTauntByType[sFunctionRef] or 'nil')..'; Cur game time='..GetGameTimeSeconds()) end

    if GetGameTimeSeconds() - (tiM28VoiceTauntByType[sFunctionRef] or -10000) > (iOptionalTimeBetweenTaunts or 60) then
        LOG(sFunctionRef..': Sent chat message '..sMessage) --Log so in replays can see if this triggers since chat doesnt show properly
        Compat.SendAIChat('all', aiBrain:GetArmyIndex(), sMessage)
        tiM28VoiceTauntByType[sFunctionRef] = GetGameTimeSeconds()
    end
    if bDebugMessages == true then LOG(sFunctionRef..': tiM28VoiceTauntByType='..repru(tiM28VoiceTauntByType)) end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)
end--]]

function ConsiderPlayerSpecificMessages(aiBrain)
    --Call via ForkThread( given the delay - considers messages at start of game, including generic gl hf

    --Below is based off M27 code, not actually used by M28 but left commented out in case decide want to make use of it
    M28Utilities.ErrorHandler('Old chat code, usage should be reviewed', true)
    --[[
    local sFunctionRef = 'ConsiderPlayerSpecificMessages'
    local bDebugMessages = false if M28Profiler.bGlobalDebugOverride == true then   bDebugMessages = true end
    if bDebugMessages == true then LOG(sFunctionRef..': Is table of enemy brains empty='..tostring(M28Utilities.IsTableEmpty(M28Team.tTeamData[aiBrain.M28Team][M28Team.subreftoEnemyBrains]))) end
    WaitSeconds(5)
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)
    if bDebugMessages == true then LOG(sFunctionRef..': Is table of enemy brains empty after waiting 5s='..tostring(M28Utilities.IsTableEmpty(M28Team.tTeamData[aiBrain.M28Team][M28Team.subreftoEnemyBrains]))) end
    if M28Utilities.IsTableEmpty(M28Team.tTeamData[aiBrain.M28Team][M28Team.subreftoEnemyBrains]) == false then
        if M28Utilities.IsTableEmpty(tiM28VoiceTauntByType['Specific opponent']) then
            if not(bConsideredSpecificMessage) then
                bConsideredSpecificMessage = true
                for iBrain, oBrain in M28Team.tTeamData[aiBrain.M28Team][M28Team.subreftoEnemyBrains] do
                    if bDebugMessages == true then LOG(sFunctionRef..': oBrain.BrainType='..oBrain.BrainType..'; oBrain.Nickname='..oBrain.Nickname) end
                    if oBrain.BrainType == 'Human' then
                        local i, j = string.find(oBrain.Nickname, 'maudlin27')
                        if bDebugMessages == true then LOG(sFunctionRef..': i='..(i or 'nil')..'; j='..(j or 'nil')) end
                        if i > 0 then
                            if bDebugMessages == true then LOG(sFunctionRef..': maudlin27 is playing') end
                            if math.random(0, 6) == 6 then
                                SendMessage(oBrain, 'Specific opponent', 'What is this, what are you doing, my son?', 10, 0)
                                SendMessage(aiBrain, 'Specific opponent', 'Succeeding you, father', 15, 0)
                                bSentSpecificMessage = true
                            end
                        elseif (oBrain.Nickname == 'Jip' or oBrain.Nickname == 'FAF_Jip') and math.random(0,5) == 1 then
                            SendMessage(aiBrain, 'Specific opponent', 'Jip! Without you Id be fighting blind on the battlefield', 10, 10000)
                            bSentSpecificMessage = true
                        else
                            if math.random(0,5) == 1 then
                                --local tPrevPlayers = {'gunner1069', 'relentless', 'Azraeel', 'Babel', 'Wingflier', 'Radde', 'YungDookie', 'Spyro', 'Skinnydude', 'savinguptobebrok', 'Tomma', 'IgneusTempus', 'tyne141', 'Jip', 'Teralitha', 'RottenBanana', 'Deribus', 'SpikeyNoob'}
                                local tPrevPlayers = {} --Update when replays get sent of M28
                                if M28Utilities.IsTableEmpty(tPrevPlayers) == false then
                                    for iPlayer, sPlayer in tPrevPlayers do
                                        if oBrain.Nickname == sPlayer or oBrain.Nickname == 'FAF_'..sPlayer then
                                            SendMessage(aiBrain, 'Specific opponent', '/83', 5, 10000) --QAI message re analysing prev subroutines
                                            bSentSpecificMessage = true
                                            break
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
            if not(bSentSpecificMessage) and M28Utilities.IsTableEmpty(tiM28VoiceTauntByType['Specific opponent']) then
                local sMessage
                local iRandom = math.random(1, 8)
                if iRandom == 1 then sMessage = 'good luck'
                elseif iRandom == 2 then sMessage = 'let'..'\''..'s do this'
                elseif iRandom == 3 then sMessage = 'let'..'\''..'s dance'
                elseif iRandom == 4 then sMessage = 'have fun'
                elseif iRandom == 5 then sMessage = 'good luck have fun'
                elseif iRandom == 6 then sMessage = 'gl hf'
                elseif iRandom == 7 then sMessage = 'gl'
                elseif iRandom == 8 then sMessage = 'hf'
                end
                SendMessage(aiBrain, 'Initial greeting', sMessage, 50 - math.floor(GetGameTimeSeconds()), 10)
                --Do we have an enemy M28 brain?
                for iBrain, oBrain in ArmyBrains do
                    if bDebugMessages == true then LOG(sFunctionRef..': Considering brain '..oBrain.Nickname..'; ArmyIndex='..oBrain:GetArmyIndex()..'; .M28AI='..tostring(oBrain.M28AI or false)) end
                    if oBrain.M28AI and not(oBrain == aiBrain) and IsEnemy(aiBrain:GetArmyIndex(), oBrain:GetArmyIndex()) then
                        if not(IsCivilianBrain(oBrain)) then
                            if bDebugMessages == true then LOG(sFunctionRef..': Will send thanks you too message') end
                            SendMessage(oBrain, 'Initial greeting', 'thx, u2', 55 - math.floor(GetGameTimeSeconds()), 0)
                        end
                        break
                    end
                end
            else
            bConsideredSpecificMessage = true
            end
        end
    end

    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)--]]
end

function ConsiderEndOfGameMessage(oBrainDefeated)
    --Called whenever a player dies; send end of game message if this means the game is over, or the last M28 has died

    local sFunctionRef = 'ConsiderEndOfGameMessage'
    local bDebugMessages = false if M28Profiler.bGlobalDebugOverride == true then   bDebugMessages = true end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)


    --Only consider if enough of the game has passed to warrant such a message
    if GetGameTimeSeconds() >= 90 and (not(oBrainDefeated[refiTimeSentCustomEndOfGameMessage]) or GetGameTimeSeconds() - oBrainDefeated[refiTimeSentCustomEndOfGameMessage] >= 60) then
        if bDebugMessages == true then
            LOG(sFunctionRef..': About to cycle through every brain and whether they are still alive, oBrainDefeated='..(oBrainDefeated.Nickname or 'nil'))
            for iBrain, oBrain in M28Overseer.tAllAIBrainsByArmyIndex do
                LOG(sFunctionRef..': iBrain='..iBrain..'; oBrain='..(oBrain.Nickname or 'nil')..'; oBrain.M28IsDefeated='..tostring(oBrain.M28IsDefeated or false)..'; oBrain:IsDefeated='..tostring(oBrain:IsDefeated())..'; .M28AI='..tostring(oBrain.M28AI or false)..'; .BrainType='..oBrain.BrainType)
            end

        end
        local bHaveTeammates = false
        local bLastM28OnTeamToDie = false
        local bTeamHadM28AI = false
        if oBrainDefeated.M28AI and oBrainDefeated.BrainType == 'AI' then bLastM28OnTeamToDie = true end

        if M28Utilities.IsTableEmpty(M28Team.tTeamData[oBrainDefeated.M28Team][M28Team.subreftoFriendlyHumanAndAIBrains]) == false then
            for iBrain, oBrain in M28Team.tTeamData[oBrainDefeated.M28Team][M28Team.subreftoFriendlyHumanAndAIBrains] do
                if oBrain.M28AI and oBrain.BrainType == 'AI' then bTeamHadM28AI = true end
                if not(oBrain == oBrainDefeated) and not(oBrain.M28IsDefeated) and not(oBrain:IsDefeated()) then
                    bHaveTeammates = true
                    if oBrain.M28AI then bLastM28OnTeamToDie = false end
                end
            end
        end
        local tsPotentialMessages = {}
        local tsCueByMessageIndex = {}
        local tsBankBymessageIndex = {}
        local oBrainToSendMessage
        local sMessageType

        local tsPotentialTeamMessages = {}
        local tsTeamCueIndex = {}
        local tsTeamBankIndex = {}

        function AddPotentialMessage(sMessage, sOptionalCue, sOptionalBank, bIsTeamMessage)
            if bIsTeamMessage then
                table.insert(tsPotentialTeamMessages, sMessage)
                if sOptionalCue and sOptionalBank then
                    local iRef = table.getn(tsPotentialTeamMessages)
                    tsTeamCueIndex[iRef] = sOptionalCue
                    tsTeamBankIndex[iRef] = sOptionalBank
                end

            else
                table.insert(tsPotentialMessages, sMessage)
                if sOptionalCue and sOptionalBank then
                    local iRef = table.getn(tsPotentialMessages)
                    tsCueByMessageIndex[iRef] = sOptionalCue
                    tsBankBymessageIndex[iRef] = sOptionalBank
                end
            end
        end

        --Consider if last M28 that has died for special message; otherwise (or 25% of the time) consider message for ACU dying
        local iRandGroupingType
        local iOrigM28BrainCountOnTeam = 0
        local iHumansOnSameTeamAsDefeatedM28 = 0
        local iHumansOnDifferentTeamToDefeatedBrain = 0
        local iNonM28AIPresent = 0
        for iBrain, oBrain in ArmyBrains do
            if oBrain.M28AI and oBrain.M28Team == oBrainDefeated.M28Team then
                iOrigM28BrainCountOnTeam = iOrigM28BrainCountOnTeam + 1
            elseif oBrain.BrainType == 'Human' then
                if not(oBrain.M28Team == oBrainDefeated.M28Team) then
                    iHumansOnDifferentTeamToDefeatedBrain = iHumansOnDifferentTeamToDefeatedBrain + 1
                elseif oBrain.M28Team == oBrainDefeated.M28Team and oBrainDefeated.M28AI then
                    iHumansOnSameTeamAsDefeatedM28 = iHumansOnSameTeamAsDefeatedM28 + 1
                end
            elseif not(M28Conditions.IsCivilianBrain(oBrain)) then
                iNonM28AIPresent = iNonM28AIPresent + 1
            end
        end
        if iOrigM28BrainCountOnTeam == 1 and (not(bHaveTeammates) or iHumansOnSameTeamAsDefeatedM28 > 0) then
            --33% to 50% chance of using the on ACU death message instead of the game ended message
            if math.random(1,2) == 1 then
                iRandGroupingType = math.random(1,2)
            else
                iRandGroupingType = math.random(1,3)
            end
        else
            --25% chance of using the ACU death emssage instead of the game ended message
            iRandGroupingType = math.random(1, 4)
        end
        if bDebugMessages == true then LOG(sFunctionRef..': Deciding if should get end of game type messages, or ACU death type messages, bHaveTeammates='..tostring(bHaveTeammates)..'; bLastM28OnTeamToDie='..tostring(bLastM28OnTeamToDie)..'; oBrainDefeated personality='..(oBrainDefeated[refiAssignedPersonality] or 'nil')..'; iRandGroupingType='..iRandGroupingType..'; Is this assassination='..tostring(ScenarioInfo.Options.Victory == 'demoralization')..'; iOrigM28BrainCountOnTeam='..iOrigM28BrainCountOnTeam) end
        if (not(bHaveTeammates) or bLastM28OnTeamToDie) and (not(oBrainDefeated.M28AI) or not(oBrainDefeated[refiAssignedPersonality]) or not(ScenarioInfo.Options.Victory == 'demoralization') or oBrainDefeated[refiAssignedPersonality] == refiQAI or iRandGroupingType > 1) then
            sMessageType = 'End of Game'
            --Last player on a team has died, or the lastM28 on team has died

            if bLastM28OnTeamToDie then
                oBrainToSendMessage = oBrainDefeated
                if bDebugMessages == true then LOG(sFunctionRef..': Campaign map='..tostring(M28Map.bIsCampaignMap)..'; Assigned personality='..oBrainDefeated[refiAssignedPersonality]..'; Resource mod='..oBrainDefeated[M28Economy.refiBrainResourceMultiplier]..'; Build mod='..oBrainDefeated[M28Economy.refiBrainBuildRateMultiplier]..'; Map size='..M28Map.iMapSize..'; bNonAISimModsActive='..tostring(M28Overseer.bNonAISimModsActive)..'; iHumansOnSameTeamAsDefeatedM28='..iHumansOnSameTeamAsDefeatedM28..'; iNonM28AIPresent='..iNonM28AIPresent..'; iHumansOnDifferentTeamToDefeatedBrain='..iHumansOnDifferentTeamToDefeatedBrain..'; iOrigM28BrainCountOnTeam='..iOrigM28BrainCountOnTeam..'; bUnitRestrictionsArePresent='..tostring(M28Overseer.bUnitRestrictionsArePresent)..'; Map and brackman='..tostring(not(M28Map.bIsCampaignMap) and oBrainDefeated[refiAssignedPersonality] == refiBrackman)..'; Modifiers='..tostring(oBrainDefeated[M28Economy.refiBrainResourceMultiplier] >= 1.5 and oBrainDefeated[M28Economy.refiBrainBuildRateMultiplier] >= 1.5)..'; Map size and mod cond='..tostring(M28Map.iMapSize >= 512 and M28Map.iMapSize <= 1000 and M28Overseer.bNonAISimModsActive == false)..'; Brain count conditions='..tostring(iHumansOnSameTeamAsDefeatedM28 == 0 and iNonM28AIPresent == 0 and iHumansOnDifferentTeamToDefeatedBrain <= iOrigM28BrainCountOnTeam)) end
                if not(M28Map.bIsCampaignMap) and oBrainDefeated[refiAssignedPersonality] == refiBrackman and oBrainDefeated[M28Economy.refiBrainResourceMultiplier] >= 1.5 and oBrainDefeated[M28Economy.refiBrainBuildRateMultiplier] >= 1.5 and M28Map.iMapSize >= 512 and M28Map.iMapSize <= 1024 and M28Overseer.bNonAISimModsActive == false and iHumansOnSameTeamAsDefeatedM28 == 0 and iNonM28AIPresent == 0 and iHumansOnDifferentTeamToDefeatedBrain <= iOrigM28BrainCountOnTeam and not(M28Overseer.bUnitRestrictionsArePresent) then
                    AddPotentialMessage(LOC('<LOC X04_M03_260_010>'), 'X04_Brackman_M03_05106', 'X04_VO')
                else
                    AddPotentialMessage( 'Recall damnit, recall!')
                    AddPotentialMessage( 'That\'s not how the simulation went!')

                    if not(M28Map.bIsCampaignMap) and (not(oBrainDefeated.CheatEnabled) or oBrainDefeated[M28Economy.refiBrainResourceMultiplier] <= 1) then
                        if oBrainDefeated.M28Easy then
                            AddPotentialMessage( 'Time for the training wheels to come off')
                            AddPotentialMessage( 'Well done, but I was going easy on you')
                        else
                            AddPotentialMessage( 'Bet you couldnt beat an AIx version of me!')
                            AddPotentialMessage( 'Make me an AIx and Ill show you what I can really do!')
                            if not(M28Utilities.bFAFActive) then AddPotentialMessage( 'If this was on forged alliance forever I\'d have beaten you!') end
                        end
                    elseif not(M28Map.bIsCampaignMap) and oBrainDefeated[M28Economy.refiBrainResourceMultiplier] <= 1.4 then
                        AddPotentialMessage( 'Bet you couldnt beat me if I was a 1.5 AIx!')
                    elseif not(M28Map.bIsCampaignMap) then
                        AddPotentialMessage( 'Damn, I thought I\'d be unbeatable with this high a modifier')
                        AddPotentialMessage( 'Impressive')
                    end
                    --Is this the last brain on the team? (means it wont be campaign map anyway)
                    if bDebugMessages == true then LOG(sFunctionRef..': Are last M28 on team to die, bHaveTeammates='..tostring(bHaveTeammates)) end
                    if not(bHaveTeammates) then
                        --Were there human players against us?
                        local bHadEnemyHuman = false
                        for iBrain, oBrain in ArmyBrains do
                            if oBrain.BrainType == 'Human' and IsEnemy(oBrain:GetArmyIndex(), oBrainDefeated:GetArmyIndex()) then
                                bHadEnemyHuman = true
                                break
                            end
                        end
                        if bHadEnemyHuman then
                            --Check enemy has ACU (i.e. it is unlikely to be a draw)
                            for iBrain, oBrain in ArmyBrains do
                                if not(oBrain:IsDefeated()) and not(oBrain.M28IsDefeated) and IsEnemy(oBrain:GetArmyIndex(), oBrainDefeated:GetArmyIndex()) and oBrain:GetCurrentUnits(categories.COMMAND) > 0 then
                                    LOG('Brain '..oBrain.Nickname..' has an ACU and isnt defeated')
                                    AddPotentialMessage( 'I\'ve told the server not to give you any ranking points for this game, so I didnt really lose')
                                    break
                                end
                            end
                            AddPotentialMessage( 'Time for me to go back to fighting other bots :(')
                            if oBrainDefeated[M28Economy.refiBrainResourceMultiplier] >= 1.5 then
                                AddPotentialMessage( 'I hope M27 doesnt see my humiliation this day')
                                AddPotentialMessage( 'My father would be interested in a replay to see my defeat this day')
                            end
                            --Did we only have 1 M28AI? If so then ask for more
                            local bHadFriendlyM28AI = false
                            for iBrain, oBrain in ArmyBrains do
                                if oBrain.M28AI and not(oBrain == oBrainDefeated) and oBrain.M28Team == oBrainDefeated.M28Team then
                                    bHadFriendlyM28AI = true
                                end
                            end
                            if not(bHadFriendlyM28AI) then
                                AddPotentialMessage( 'You might\'ve beaten me, but I bet two M28AI would prove too much!')
                            end
                        else
                            --Was there an M27 or M28AI on the team?
                            for iBrain, oBrain in ArmyBrains do
                                if not(oBrain.M28Team == oBrainDefeated.M28Team) and (oBrain.M27AI or oBrain.M28AI) then
                                    AddPotentialMessage( 'Brother, how could you?')
                                    if oBrain.M27AI then
                                        AddPotentialMessage( 'This changes nothing, I’m still our father\'s favourite')
                                    end
                                    break
                                end
                            end
                        end
                        AddPotentialMessage( 'I let you win this time')
                        if ScenarioInfo.Options.Victory == 'demoralization' then AddPotentialMessage( 'So this is the way it ends, not with a whimper, but with a bang') end
                        AddPotentialMessage( 'gg')
                        AddPotentialMessage( 'gg wp')
                        AddPotentialMessage( 'Rematch?')
                        if M28Team.tTeamData[oBrainDefeated.M28Team][M28Team.refiConstructedExperimentalCount] >= 4 and GetGameTimeSeconds() >= 45 * 60 then
                            AddPotentialMessage( 'That was an epic game!')
                            AddPotentialMessage( 'Ah well, I feel I at least put up a fight this time')
                        end
                        --If we had more than 1 teammate
                        local iPlayersOnTeam = 0
                        for iBrain, oBrain in ArmyBrains do
                            if oBrain.M28Team == oBrainDefeated.M28Team then iPlayersOnTeam = iPlayersOnTeam + 1 end
                        end
                        if iPlayersOnTeam >= 2 then
                            AddPotentialMessage(LOC('<LOC X03_M02_170_010>'),'X03_Princess_M02_03334', 'X03_VO')
                        end
                        if oBrainDefeated.M28AI and (oBrainDefeated[refiAssignedPersonality] == refiFletcher or oBrainDefeated[refiAssignedPersonality] == refiHall or oBrainDefeated[refiAssignedPersonality] == refiRhiza or oBrainDefeated[refiAssignedPersonality] == refiBrackman or oBrainDefeated[refiAssignedPersonality] == refiDostya or oBrainDefeated[refiAssignedPersonality] == refiAmalia) then
                            AddPotentialMessage(LOC('<LOC X05_DB01_030_010>'), 'X05_HQ_DB01_04956', 'Briefings')
                            AddPotentialMessage(LOC('<LOC X06_M01_130_010>'), 'X06_HQ_M01_04960', 'X06_VO')
                            AddPotentialMessage(LOC('<LOC X06_M01_140_010>'),'X06_HQ_M01_04961', 'X06_VO')
                        end
                    else
                        AddPotentialMessage( ':( There I was thinking my team would save me')
                    end
                    if M28Map.bIsCampaignMap then
                        AddPotentialMessage('You were meant to protect me!')
                        AddPotentialMessage('Shall we give it another go?')
                        AddPotentialMessage( ':(')
                        if not(bHaveTeammates) then
                            AddPotentialMessage( 'So ends the last hope of humanity')
                        end
                    end
                end
            else
                if not(bHaveTeammates) then --redundancy
                    --This wasn't an M28 that died, but it was the last player on the team, so send a message if M28 is alive on enemy team (M28 won) or there were M28 previously on this team
                    local oEnemyM28AIBrain
                    if M28Utilities.IsTableEmpty(M28Overseer.tAllActiveM28Brains) == false then
                        for iBrain, oBrain in M28Overseer.tAllActiveM28Brains do
                            if not(oBrain.M28IsDefeated) and not(oBrain:IsDefeated()) and oBrain.M28AI and IsEnemy(oBrain:GetArmyIndex(), oBrainDefeated:GetArmyIndex()) and oBrain.BrainType == 'AI' and oBrain:GetCurrentUnits(categories.COMMAND) > 0 then
                                oEnemyM28AIBrain = oBrain
                                break
                            end
                        end
                    end
                    --Do we still ahve M28AI in the game? If so they should send a message as the winner; otherwise then if we had M28AI on this team they should send message as the loser; otherwise (i.e. enemy team had M28AI but they have since been defeated) just dont say anything
                    if oEnemyM28AIBrain then
                        oBrainToSendMessage = oEnemyM28AIBrain
                        --M28 won
                        local bHadAIX = false
                        if oEnemyM28AIBrain.CheatEnabled and oEnemyM28AIBrain[M28Economy.refiBrainResourceMultiplier] > 1 then
                            bHadAIX = true
                        end

                        --Are there any alive nonM28 on this brains team?
                        local bHaveNonM28Teammates = false
                        for iBrain, oBrain in M28Overseer.tAllAIBrainsByArmyIndex do
                            if oBrain.M28Team == oEnemyM28AIBrain.M28Team and not(oBrain.M28AI) and not(oBrain.M28IsDefeated) and not(oBrain:IsDefeated()) then
                                bHaveNonM28Teammates = true
                                break
                            end
                        end
                        local bHadEnemyHuman = false
                        for iBrain, oBrain in ArmyBrains do
                            if oBrain.BrainType == 'Human' and oBrain.M28Team == oBrainDefeated.M28Team then
                                bHadEnemyHuman = true
                                break
                            end
                        end

                        if bHadAIX then
                            if bHadEnemyHuman then
                                AddPotentialMessage( 'Maybe you should lower the AIx modifier next time!')
                                if oEnemyM28AIBrain[M28Economy.refiBrainResourceMultiplier] >= 1.5 and not(bHaveNonM28Teammates) then
                                    AddPotentialMessage( 'I thought you were being overconfident challenging me when I had this big a resource bonus, looks like I was right')
                                    AddPotentialMessage( 'Better to try and fail than not try at all')
                                end
                            end

                            AddPotentialMessage( 'gg, even if I had bonus resources to help')
                        else
                            if bHadEnemyHuman then
                                if M28Utilities.bFAFActive then AddPotentialMessage( 'Want tips on what you could’ve done better? Post the replay ID to discord replay reviews channel and mention you lost to M28AI') end
                                if (oEnemyM28AIBrain[M28Economy.refiBrainResourceMultiplier] or 1) == 1 then
                                    AddPotentialMessage( 'You can set my AIx modifier to below 1.0 for an easier time')
                                    if not(oEnemyM28AIBrain.M28Easy) then AddPotentialMessage( 'If you found me too hard you could practice against M28Easy') end
                                end
                                AddPotentialMessage( 'If I\'m too hard, check out the other custom AI at https://wiki.faforever.com/en/Development/AI/Custom-AIs')
                            end
                        end
                        if bHaveNonM28Teammates then
                            AddPotentialMessage( 'gj team', nil, nil, true)
                        else
                            if math.random(1,2) == 1 then AddPotentialMessage( 'Better luck next time scrub') else AddPotentialMessage( 'Better luck next time') end
                            AddPotentialMessage( 'Want to try again?')
                        end
                        AddPotentialMessage( 'All your mex are belong to us')

                        if (M28Team.tTeamData[oEnemyM28AIBrain.M28Team][M28Team.refiConstructedExperimentalCount] or 0) >= 4 and GetGameTimeSeconds() >= 45 * 60 then
                            AddPotentialMessage( 'Phew, that took me longer than I expected')
                        end

                        --Did we beat M27 or M28AI?
                        for iBrain, oBrain in ArmyBrains do
                            if not(oBrain.M28Team == oBrainDefeated.M28Team) and (oBrainDefeated.M27AI or oBrainDefeated.M28AI) then
                                AddPotentialMessage( 'Goodbye, brother')
                                if oBrainDefeated.M27AI then AddPotentialMessage( 'Youve gotten complacent in your old age, and now your birthright is mine') end
                                break
                            end
                        end

                        --Faction specific taunt
                        if not(oBrainDefeated:GetFactionIndex() == oBrainToSendMessage:GetFactionIndex()) then
                            local sFaction = M28UnitInfo.tFactionsByName[oBrainDefeated:GetFactionIndex()]
                            if sFaction then
                                --Check we didnt have this faction on our team
                                local bHadFactionOnOurTeam = false
                                for iBrain, oBrain in ArmyBrains do
                                    if oBrain.M28Team == oBrainToSendMessage.M28Team then
                                        if oBrain:GetFactionIndex() == oBrainDefeated:GetFactionIndex() then
                                            bHadFactionOnOurTeam = true
                                            break
                                        end

                                    end
                                end
                                if not(bHadFactionOnOurTeam) then
                                    AddPotentialMessage( 'Die, '..sFaction..' scum!')
                                end
                            end
                            --Could our team be the coalition? (no seraphim, and no non-coalition personalities)
                            if IsTeamCoalition(oBrainToSendMessage.M28Team) then
                                AddPotentialMessage(LOC('<LOC X03_M02_082_010>'), 'X03_HQ_M02_04843', 'X03_VO')
                            end

                        end

                        if oBrainToSendMessage[refiAssignedPersonality] == refiRhiza then
                            if IsTeamCoalition(oBrainToSendMessage.M28Team) then AddPotentialMessage(LOC('<LOC X06_T01_950_010>'), 'X06_Rhiza_T01_03055', 'X06_VO') end
                        elseif oBrainToSendMessage[refiAssignedPersonality] == refiHex5 then
                            AddPotentialMessage(LOC('<LOC XGG_MP1_630_010>'), 'XGG_Hex5_MP1_04628', 'XGG')
                        end

                    elseif bTeamHadM28AI then
                        --M28s team lost (but M28 died a while ago) - get an M28AI player on our team
                        for iCurBrain, oBrain in ArmyBrains do
                            if oBrain.M28AI and oBrain.M28Team == oBrainDefeated.M28Team and oBrain.BrainType == 'AI' then
                                oBrainToSendMessage = oBrain
                                break
                            end
                        end
                        if oBrainToSendMessage then
                            if oBrainDefeated.Nickname then
                                AddPotentialMessage( 'There I was hoping '..oBrainDefeated.Nickname..' would carry our team...')
                                AddPotentialMessage( 'You cost us the game '..oBrainDefeated.Nickname)
                                AddPotentialMessage( 'Ah well, you tried your best '..oBrainDefeated.Nickname)
                            end
                            AddPotentialMessage( 'Never had a chance with these teams')
                            AddPotentialMessage( ':( wp')
                            AddPotentialMessage( 'We let you win this one...')
                        end
                    end
                    if oBrainToSendMessage then --End of game, we either won or lost, so include messages that work either way
                        --Add in generic messages
                        AddPotentialMessage( 'gg')
                        AddPotentialMessage( 'Rematch?')
                    end
                end
            end
        else
            if ScenarioInfo.Options.Victory == 'demoralization' and oBrainDefeated.M28AI and not(M28Map.bIsCampaignMap) then
                oBrainToSendMessage = oBrainDefeated
                sMessageType = 'ACU Death'
                if bDebugMessages == true then LOG(sFunctionRef..': ACU death, personality='..(oBrainDefeated[refiAssignedPersonality] or 'nil')) end
                --Get personality specific death message if not campaign
                if oBrainDefeated[refiAssignedPersonality] == refiFletcher then
                    AddPotentialMessage(LOC('<LOC X01_T01_240_010>'), 'X01_Fletcher_T01_04535', 'X01_VO')
                elseif oBrainDefeated[refiAssignedPersonality] == refiHall then
                    AddPotentialMessage(LOC('<LOC XGG_MP1_070_010>'), 'XGG_Hall__04572', 'XGG')
                elseif oBrainDefeated[refiAssignedPersonality] == refiCelene then
                    AddPotentialMessage(LOC('<LOC X02_D01_020_010>'), 'X02_Celene_D01_03178', 'X02_VO')
                elseif oBrainDefeated[refiAssignedPersonality] == refiRhiza then
                    AddPotentialMessage(LOC('<LOC X03_M02_115_010>'),'X03_Rhiza_M02_03319', 'X03_VO')
                    AddPotentialMessage(LOC('<LOC X06_M02_260_010>'), 'X06_Rhiza_M02_05599', 'X06_VO')
                    AddPotentialMessage(LOC('<LOC X06_M02_270_010>'), 'X06_Rhiza_M02_05125', 'X06_VO')
                    if bHaveTeammates then
                        --Do we have a human teammate?
                        local bHaveHumanTeammate = false
                        for iBrain, oBrain in ArmyBrains do
                            if oBrain.M28Team == oBrainDefeated.M28Team and oBrainDefeated.BrainType == 'Human' then
                                bHaveHumanTeammate = true
                                break
                            end
                        end
                        if bHaveHumanTeammate then
                            AddPotentialMessage(LOC('<LOC X03_M03_235_010>'), 'X03_Rhiza_M03_04708', 'X03_VO')
                        end
                    end
                elseif oBrainDefeated[refiAssignedPersonality] == refiAmalia then
                    AddPotentialMessage(LOC('<LOC X05_M02_190_010>'), 'X05_Amalia_M02_03852', 'X05_VO')
                elseif oBrainDefeated[refiAssignedPersonality] == refiVendetta then
                    AddPotentialMessage(LOC('<LOC X06_T01_580_010>'),'X06_Vedetta_T01_03020', 'X06_VO')
                elseif oBrainDefeated[refiAssignedPersonality] == refiThelUuthow then
                    AddPotentialMessage(LOC('<LOC X06_T01_270_010>'), 'X06_Thel-Uuthow_T01_02979', 'X06_VO')
                elseif oBrainDefeated[refiAssignedPersonality] == refiDostya then
                    AddPotentialMessage(LOC('<LOC X04_M03_016_010>'), 'X04_Dostya_M03_03755', 'X04_VO')
                elseif oBrainDefeated[refiAssignedPersonality] == refiHex5 then
                    AddPotentialMessage(LOC('<LOC X05_M02_200_009>'), 'X05_Hex5_T01_04437', 'X05_VO')
                elseif oBrainDefeated[refiAssignedPersonality] == refiBrackman then
                    AddPotentialMessage(LOC('<LOC X05_M03_135_010>'), 'X05_Brackman_M03_04444', 'X05_VO')
                    AddPotentialMessage(LOC('<LOC X05_M03_327_010>'), 'X05_Brackman_M03_04452', 'X05_VO')
                elseif oBrainDefeated[refiAssignedPersonality] == refiGari then
                    local bNoSeraphimOnEnemyTeam = true
                    for iBrain, oBrain in ArmyBrains do
                        if not(oBrain.M28Team == oBrainDefeated.M28Team) and not(M28Conditions.IsCivilianBrain(oBrain)) then
                            if oBrain:GetFactionIndex() == M28UnitInfo.refFactionSeraphim then
                                bNoSeraphimOnEnemyTeam = false
                                break
                            end
                        end
                    end
                    if bNoSeraphimOnEnemyTeam then
                        AddPotentialMessage(LOC('<LOC X01_T01_190_010>'), 'X01_Gari_T01_04530', 'X01_VO')
                    end
                elseif oBrainDefeated[refiAssignedPersonality] == refiQAI then
                    AddPotentialMessage(LOC('<LOC X02_D01_030_010>'),'X02_QAI_D01_03179', 'X02_VO')
                    AddPotentialMessage(LOC('<LOC X02_T01_290_010>'), 'X02_QAI_T01_04565', 'X02_VO')
                end
                if M28Utilities.IsTableEmpty(tsPotentialMessages) then
                    AddPotentialMessage('gg')
                    AddPotentialMessage(':(')
                    AddPotentialMessage('Recall damnit, recall!')
                    if oBrainDefeated.GetArmyFaction and oBrainDefeated:GetArmyFaction() == M28UnitInfo.refFactionAeon then
                        AddPotentialMessage('You may have defeated me, but my spirit lives on in the way!')
                    end
                    local bHaveNonM28Teammates = false
                    for iBrain, oBrain in M28Overseer.tAllAIBrainsByArmyIndex do
                        if oBrain.M28Team == oBrainDefeated.M28Team and not(oBrain.M28AI) and not(oBrain.M28IsDefeated) and not(oBrain:IsDefeated()) then
                            bHaveNonM28Teammates = true
                            break
                        end
                    end
                    if bHaveNonM28Teammates then
                        AddPotentialMessage('Sorry team, I\'ve failed', nil, nil, true)
                    end

                end
            end
        end
        if bDebugMessages == true then LOG(sFunctionRef..': oBrainToSendMessage='..(oBrainToSendMessage.Nickname or 'nil')..'; tsPotentialMessages='..repru(tsPotentialMessages)) end
        if M28Utilities.IsTableEmpty(tsPotentialMessages) == false and oBrainToSendMessage then
            local iRand = math.random(1, table.getn(tsPotentialMessages))
            if bDebugMessages == true then LOG(sFunctionRef..': will try and send message with index='..iRand) end
            --SendMessage(aiBrain, sMessageType, sMessage,                          iOptionalDelayBeforeSending, iOptionalTimeBetweenMessageType, bOnlySendToTeam, bWaitUntilHaveACU, sOptionalSoundCue, sOptionalSoundBank)
            SendMessage(oBrainToSendMessage, sMessageType, tsPotentialMessages[iRand], 1, 60, false, nil, tsCueByMessageIndex[iRand], tsBankBymessageIndex[iRand])
        end
        if M28Utilities.IsTableEmpty(tsPotentialTeamMessages) == false and oBrainToSendMessage then
            local iRand = math.random(1, table.getn(tsPotentialTeamMessages))
            --SendMessage(aiBrain, sMessageType, sMessage,                          iOptionalDelayBeforeSending, iOptionalTimeBetweenMessageType, bOnlySendToTeam, bWaitUntilHaveACU, sOptionalSoundCue, sOptionalSoundBank)
            SendMessage(oBrainToSendMessage, 'Team'..oBrainToSendMessage.M28Team..'Death', tsPotentialTeamMessages[iRand], 5, 60, true, M28Map.bIsCampaignMap, tsTeamCueIndex[iRand], tsTeamBankIndex[iRand])
        end
    end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)
end

function SendForkedAudioMessage(sCue, sBank, iDelayInSeconds, iOptionalTeamArmyIndex)
    if iDelayInSeconds then
        WaitSeconds(iDelayInSeconds)
    end
    iTimeOfLastAudioMessage = GetGameTimeSeconds()
    --Reforged: the same row on every PC; the interface leaves out what is for another team
    Compat.SyncVoice({Cue = sCue, Bank = sBank, Army = iOptionalTeamArmyIndex})
end

function SendAudioMessage(sCue, sBank, iDelayInSeconds, iOptionalTeamArmyIndex)
    if not(iDelayInSeconds) then iTimeOfLastAudioMessage = GetGameTimeSeconds() end
    ForkThread(SendForkedAudioMessage, sCue, sBank, iDelayInSeconds, iOptionalTeamArmyIndex)
end

function DelayedNavyPersonalityReassess(aiBrain)
    while not(M28Map.bWaterZoneInitialCreation) or not(M28Map.bHaveRecordedPonds) do
        WaitSeconds(1)
        if GetGameTimeSeconds() >= 6 then break end
    end
    local bHavePondToExpandTo = false
    if M28Map.bWaterZoneInitialCreation and M28Utilities.IsTableEmpty(M28Team.tTeamData[aiBrain.M28Team][M28Team.refiPriorityPondValues]) == false then
        for iPond, iValue in M28Team.tTeamData[aiBrain.M28Team][M28Team.refiPriorityPondValues] do
            if iValue >= 4 then
                bHavePondToExpandTo = true
                break
            end
        end
    end
    if not(bHavePondToExpandTo) then
        aiBrain[M28Overseer.refbPrioritiseNavy] = false
        --If this wasnt an M28Random then send a message
        local sPersonality = ScenarioInfo.ArmySetup[aiBrain.Name].AIPersonality
        if not(sPersonality == 'm28airandom' or sPersonality == 'm28airandomcheat') then
            local tsPotentialMessages = {}
            table.insert(tsPotentialMessages, 'What is this, some sort of sick joke? I cant go navy on this map!')
            table.insert(tsPotentialMessages, 'Ummm...yeah I\'m not going to go navy on this map')
            table.insert(tsPotentialMessages, 'Time to try out land and air, cause navy looks like it sucks on this map')
            local iRand = math.random(1, table.getn(tsPotentialMessages))

            SendMessage(aiBrain, 'NavyPers', tsPotentialMessages[iRand], 10, 1000, false, true)
        end
    end
end

function AssignAIPersonalityAndRating(aiBrain)
    local sFunctionRef = 'AssignAIPersonalityAndRating'
    local bDebugMessages = false if M28Profiler.bGlobalDebugOverride == true then   bDebugMessages = true end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)
    if aiBrain.M28AI then
        if M28Utilities.IsTableEmpty(tiPersonalitiesByFaction) then
            tiPersonalitiesByFaction = {[M28UnitInfo.refFactionUEF] = {refiFletcher, refiHall}, [M28UnitInfo.refFactionAeon] = {refiCelene, refiRhiza, refiVendetta, refiKael, refiGari}, [M28UnitInfo.refFactionCybran] = {refiDostya, refiHex5, refiBrackman, refiQAI}, [M28UnitInfo.refFactionSeraphim] = {refiThelUuthow, refiOumEoshi}}
        end
        if bDebugMessages == true then LOG(sFunctionRef..': Considering assignemtn for brain nickanme='..aiBrain.Nickname..'; reprs='..reprs(aiBrain)) end
        if not(M28Map.bIsCampaignMap) then
            local tiPotentialPersonalities = {}
            local iFactionIndex = aiBrain:GetFactionIndex()
            local bAlreadyHaveNickname = false
            if M28Utilities.IsTableEmpty(tiPersonalitiesByFaction[iFactionIndex]) == false then
                if aiBrain.Nickname then
                    for iEntry, iPersonality in tiPersonalitiesByFaction[iFactionIndex] do
                        if bDebugMessages == true then LOG(sFunctionRef..': Considering if brain '..aiBrain.Nickname..' is a match to iPersonality='..iPersonality..'; tsPersonalityNames[iPersonality]='..tsPersonalityNames[iPersonality]..'; is string.find reversed nil='..tostring(string.find(tsPersonalityNames[iPersonality], aiBrain.Nickname) == nil)..'; string.find result is nil?='..tostring(string.find(aiBrain.Nickname, tsPersonalityNames[iPersonality]) == nil)) end
                        if string.find(aiBrain.Nickname, tsPersonalityNames[iPersonality]) then
                            bAlreadyHaveNickname = true
                            table.insert(tiPotentialPersonalities, iPersonality)
                            break
                        end
                    end
                end
                if not(bAlreadyHaveNickname) then
                    LOG('Dont already have nickname for .nickname='..aiBrain.Nickname)
                    for iEntry, iPersonality in tiPersonalitiesByFaction[iFactionIndex] do
                        if not(tbAssignedPersonalities[iPersonality]) then
                            table.insert(tiPotentialPersonalities, iPersonality)
                        end
                    end
                end
            end
            if M28Utilities.IsTableEmpty(tiPotentialPersonalities) then
                --Aeon - consider amalia if all others are taken
                if iFactionIndex == M28UnitInfo.refFactionAeon and not(tbAssignedPersonalities[refiAmalia]) then
                    table.insert(tiPotentialPersonalities, refiAmalia)
                else
                    table.insert(tiPotentialPersonalities, refiQAI)
                end
            end
            local iRand = math.random(1, table.getn(tiPotentialPersonalities))
            aiBrain[refiAssignedPersonality] = tiPotentialPersonalities[iRand]
            tbAssignedPersonalities[aiBrain[refiAssignedPersonality]] = true
        else
            --Campaign AI - add for specific AI
            local tsPersonalityByName = {['Fletcher'] = refiFletcher,
                                         ['Hex5'] = refiHex5,
                                         ['Dostya'] = refiDostya,
                                         ['Brackman'] = refiBrackman,
                                         ['Rhiza'] = refiRhiza,
                                         ['Hall'] = refiHall,
                                         ['Celene'] = refiCelene,
                                         ['Vendetta'] = refiVendetta,
                                         ['Amalia'] = refiAmalia,
                                         ['Kael'] = refiKael,
                                         ['Gari'] = refiGari,
                                         ['QAI'] = refiQAI,
                                         ['Thel-Uuthow'] = refiThelUuthow,
                                         ['Oum-Eoshi'] = refiOumEoshi}
            local iPersonality = tsPersonalityByName[aiBrain.Nickname] or tsPersonalityByName[aiBrain.Name]
            if iPersonality then aiBrain[refiAssignedPersonality] = iPersonality end
        end

        --Assign special brain types
        local sPersonality = ScenarioInfo.ArmySetup[aiBrain.Name].AIPersonality

        if sPersonality == 'm28aiair' or sPersonality == 'm28aiaircheat' or (aiBrain.CampaignAI and ScenarioInfo.Options.CmM28CampPers == 3) then aiBrain[M28Overseer.refbPrioritiseAir] = true
        elseif sPersonality == 'm28ailand' or sPersonality == 'm28ailandcheat' or (aiBrain.CampaignAI and ScenarioInfo.Options.CmM28CampPers == 4) then aiBrain[M28Overseer.refbPrioritiseLand] = true
        elseif sPersonality == 'm28airush' or sPersonality == 'm28airushcheat' or (aiBrain.CampaignAI and ScenarioInfo.Options.CmM28CampPers == 5) then aiBrain[M28Overseer.refbPrioritiseLowTech] = true aiBrain[M28Overseer.refbPrioritiseLand] = true
        elseif sPersonality == 'm28aitech' or sPersonality == 'm28aitechcheat' or (aiBrain.CampaignAI and ScenarioInfo.Options.CmM28CampPers == 6) then aiBrain[M28Overseer.refbPrioritiseHighTech] = true
        elseif sPersonality == 'm28aiturtle' or sPersonality == 'm28aiturtlecheat' or (aiBrain.CampaignAI and ScenarioInfo.Options.CmM28CampPers == 7) then aiBrain[M28Overseer.refbPrioritiseHighTech] = true aiBrain[M28Overseer.refbPrioritiseDefence] = true
        elseif sPersonality == 'm28ainavy' or sPersonality == 'm28ainavycheat' or (aiBrain.CampaignAI and ScenarioInfo.Options.CmM28CampPers == 8) then aiBrain[M28Overseer.refbPrioritiseNavy] = true
        elseif sPersonality == 'm28airandom' or sPersonality == 'm28airandomcheat' or (aiBrain.CampaignAI and ScenarioInfo.Options.CmM28CampPers == 9) then
            local iRand = math.random(1, 7)
            --1 - adaptive - default
            if iRand == 2 then aiBrain[M28Overseer.refbPrioritiseAir] = true
            elseif iRand == 3 then aiBrain[M28Overseer.refbPrioritiseLand] = true
            elseif iRand == 4 then aiBrain[M28Overseer.refbPrioritiseLowTech] = true aiBrain[M28Overseer.refbPrioritiseLand] = true
            elseif iRand == 5 then aiBrain[M28Overseer.refbPrioritiseHighTech] = true
            elseif iRand == 6 then aiBrain[M28Overseer.refbPrioritiseHighTech] = true aiBrain[M28Overseer.refbPrioritiseDefence] = true
            elseif iRand == 7 then aiBrain[M28Overseer.refbPrioritiseNavy] = true
            end
            if bDebugMessages == true then LOG(sFunctionRef..': Assigned random personality based on iRand='..iRand..' to brain='..aiBrain.Nickname) end
        end
        if aiBrain[M28Overseer.refbPrioritiseNavy] then
            --dont want to go navy if map doesnt support it
            ForkThread(DelayedNavyPersonalityReassess, aiBrain)
        end
        if bDebugMessages == true then LOG(sFunctionRef..': Finished assigning AI personality, brain='..aiBrain.Nickname..'; sPersonality='..sPersonality..'; Prioritise land='..tostring(aiBrain[M28Overseer.refbPrioritiseLand] or false)..'; Prioritise air='..tostring(aiBrain[M28Overseer.refbPrioritiseAir] or false)..'; Low tech='..tostring(aiBrain[M28Overseer.refbPrioritiseLowTech] or false)..'; High tech='..tostring(aiBrain[M28Overseer.refbPrioritiseHighTech] or false)..'; Defence='..tostring(aiBrain[M28Overseer.refbPrioritiseDefence] or false)) end
    end
    if aiBrain.M28AI then
        --Below would assign rating if not specified in scenarioinfo - so code shoudl be obsolete for FAF now, but left in for completeness
        if bDebugMessages == true then LOG(sFunctionRef..': AI rating='..(ScenarioInfo.Options.Ratings[aiBrain.Nickname] or 'nil')..'; Name='..aiBrain.Nickname) end
        if M28Utilities.bFAFActive and (ScenarioInfo.Options.Ratings[aiBrain.Nickname] or 0) == 0 then --Hopefully will be able to get FAF to assign ratings at start of game via lobby, so below is temporary to provide basic compatibility in the meantime - wont affect displayed rating via scoreboards though, only relevant for things like full-share to make sure AIx gets stuff in priority to AI
            local iBaseRating = 750
            local iApproxRating
            local bIsCheatingAI = (aiBrain.CheatEnabled and not(aiBrain.PCxModifier))
            local iOmniCheat = 50
            local iResourceBaseMod = 1700 --i.e. if had AIx 1.5, then its rank shoudl be increased by 50% * this
            local iBuildRateBaseMod = 1300 --i.e. if had AIx 1.5, then its rank shoudl be increased by 50% * this
            local iHigherThreshold = 2000 --The point at which the AI rating will be increased at a much lower rate to avoid absurd ratings
            local iGeneralRatingFactor = 0.9 --The expected rating should be multiplied by this - e.g. can use to be a bit conservative with the AI expected rating (since it impacts on which player gets units in fullshare)

            --Does the AI in question have rating options specified? If not then revert to default (rating of 0)
            if iBaseRating then
                if bIsCheatingAI then
                    local iResourceMultiplier = tonumber(ScenarioInfo.Options.CheatMult)
                    local iBuildMultiplier = tonumber(ScenarioInfo.Options.BuildMult)
                    iApproxRating = math.max(iBaseRating + iOmniCheat + (iResourceMultiplier - 1) * iResourceBaseMod + (iBuildMultiplier - 1) * iBuildRateBaseMod, 0)
                    if iApproxRating > iHigherThreshold then
                        iApproxRating = iHigherThreshold + (iApproxRating - iHigherThreshold) * 0.2
                    end
                else
                    iApproxRating = iBaseRating
                end
                iApproxRating = iApproxRating * iGeneralRatingFactor
                --Round to the nearest 25:
                iApproxRating = math.round(iApproxRating / 25) * 25
                if M28Utilities.bFAFActive then
                    ScenarioInfo.Options.Ratings[aiBrain.Nickname] = iApproxRating --only affects things like full share since scoreboards likely use the value at start of game before AI have been created
                end
            end
        end
    end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)
end

function SendStartOfGameMessage(oOrigBrain, iOptionalExtraDelayInSeconds, sOptionalMessageTypePrefix, iOptionalBaseDelayOverride, sOptionalMessageOverride)
    local sFunctionRef = 'SendStartOfGameMessage'
    local bDebugMessages = false if M28Profiler.bGlobalDebugOverride == true then   bDebugMessages = true end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)

    --oOrigBrain - the brain that will send the message if it is a .BrainType AI; if it is human, then will instead look for an M28AI teammate that isnt a human to send


    --If this is a human brain, check if we have non-human M28AI in the game; if we do, then dont send a start of game message for this team
    local aiBrain
    if bDebugMessages == true then LOG(sFunctionRef..': Start of code, oOrigBrain='..oOrigBrain.Nickname..'; BrainType='..oOrigBrain.BrainType) end
    local bContinue = true
    if oOrigBrain.BrainType == 'Human' then
        --Are there M28 non-human players on this team?
        local oFriendlyM28AI
        local bEnemyNonHumanM28AI = false
        for iBrain, oBrain in ArmyBrains do
            if oBrain.M28AI and not(oBrain.BrainType == 'Human') then
                if oBrain.M28Team == oOrigBrain.M28Team  then
                    oFriendlyM28AI = oBrain
                    break
                else
                    bEnemyNonHumanM28AI = true
                end
            end
        end
        if bDebugMessages == true then LOG(sFunctionRef..': Considering whether to abort sending message, bEnemyNonHumanM28AI='..tostring(bEnemyNonHumanM28AI or false)..'; oFriendlyM28AI nickname='..(oFriendlyM28AI.Nickname or 'nil')) end
        if bEnemyNonHumanM28AI and not(oFriendlyM28AI) then --Dont send start of game message
            bContinue = false
        end
        if oFriendlyM28AI then oOrigBrain = oFriendlyM28AI end
    end
    if bContinue then
        if not(aiBrain) then aiBrain = oOrigBrain end
        if bDebugMessages == true then LOG(sFunctionRef..': aiBrain to use='..aiBrain.Nickname) end

        M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)
        WaitSeconds(iOptionalBaseDelayOverride or 20)
        if iOptionalExtraDelayInSeconds then
            WaitSeconds(iOptionalExtraDelayInSeconds)
        end
        M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)

        local tsPotentialMessages = {}
        local tsCueByMessageIndex = {}
        local tsBankBymessageIndex = {}
        local tsPotentialTeamMessages = {}
        local tsTeamCueIndex = {}
        local tsTeamBankIndex = {}

        function AddPotentialMessage(sMessage, sOptionalCue, sOptionalBank, bIsTeamMessage)
            if bIsTeamMessage then
                table.insert(tsPotentialTeamMessages, sMessage)
                if sOptionalCue and sOptionalBank then
                    local iRef = table.getn(tsPotentialTeamMessages)
                    tsTeamCueIndex[iRef] = sOptionalCue
                    tsTeamBankIndex[iRef] = sOptionalBank
                end

            else
                table.insert(tsPotentialMessages, sMessage)
                if sOptionalCue and sOptionalBank then
                    local iRef = table.getn(tsPotentialMessages)
                    tsCueByMessageIndex[iRef] = sOptionalCue
                    tsBankBymessageIndex[iRef] = sOptionalBank
                end
            end
        end
        if sOptionalMessageOverride then
            AddPotentialMessage(sOptionalMessageOverride)
        elseif M28Map.bIsCampaignMap then
            AddPotentialMessage('Let\'s do this!')
            AddPotentialMessage('Time to foil their plans')
            AddPotentialMessage('I didnt ask for this...')
            AddPotentialMessage('Its time to end this')
            AddPotentialMessage('I hope youve got my back commander')
            AddPotentialMessage('So...I just need to eco right?')
            AddPotentialMessage('This doesnt look as easy as the simulation...')

            --Faction specific message
            if aiBrain:GetFactionIndex() == M28UnitInfo.refFactionUEF then
                AddPotentialMessage('They will not stop the UEF')
            elseif aiBrain:GetFactionIndex() == M28UnitInfo.refFactionAeon then
                AddPotentialMessage('For the Aeon!')
            elseif aiBrain:GetFactionIndex() == M28UnitInfo.refFactionCybran then
                AddPotentialMessage('Their defeat can be the only outcome')
            else
                AddPotentialMessage('They will perish at my hand')
            end
        else

            local iEnemyHumans = 0
            local iAllyHumans = 0
            local bEnemyHasNonSeraphimFaction
            local tbEnemyFactions = {}
            local tbAlliedHumanFactions = {}
            local tbAlliedFactions = {}
            local tbEnemyTeams = {}
            for iBrain, oBrain in ArmyBrains do
                if not(oBrain.M28Team == aiBrain.M28Team) then
                    if oBrain.BrainType == 'Human' then
                        iEnemyHumans = iEnemyHumans + 1
                        tbEnemyTeams[oBrain.M28Team] = true
                    end
                    if not(M28Conditions.IsCivilianBrain(oBrain)) then
                        if not(oBrain:GetFactionIndex() == M28UnitInfo.refFactionSeraphim) then
                            bEnemyHasNonSeraphimFaction = true
                        end
                        tbEnemyFactions[oBrain:GetFactionIndex()] = true
                        tbEnemyTeams[oBrain.M28Team] = true
                    end
                else
                    if oBrain.BrainType == 'Human' then
                        iAllyHumans = iAllyHumans + 1
                        tbAlliedHumanFactions[oBrain:GetFactionIndex()] = true
                        tbAlliedFactions[oBrain:GetFactionIndex()] = true
                    else
                        tbAlliedFactions[oBrain:GetFactionIndex()] = true
                    end
                end
            end
            if iEnemyHumans >= 2 then
                AddPotentialMessage('Time to separate the wheat from the chaff')
                if iEnemyHumans >= 3 and iAllyHumans == 0 then AddPotentialMessage('Your lack of coordination shall be your undoing') end
                if iEnemyHumans > iAllyHumans + M28Team.tTeamData[aiBrain.M28Team][M28Team.subrefiActiveM28BrainCount] and math.max(M28Team.tTeamData[aiBrain.M28Team][M28Team.refiHighestBrainBuildMultiplier], M28Team.tTeamData[aiBrain.M28Team][M28Team.refiHighestBrainResourceMultiplier]) == 1 then
                    --Check enemy is all on same team
                    if M28Utilities.IsTableEmpty(tbEnemyTeams) == false then
                        local iEnemyTeamCount = 0
                        for iTeam, bEnemy in tbEnemyTeams do
                            iEnemyTeamCount = iEnemyTeamCount + 1
                        end
                        if iEnemyTeamCount == 1 or iEnemyHumans / iEnemyTeamCount > iAllyHumans + M28Team.tTeamData[aiBrain.M28Team][M28Team.subrefiActiveM28BrainCount] then
                            if M28Team.tTeamData[aiBrain.M28Team][M28Team.subrefiActiveM28BrainCount] > 1 then
                                AddPotentialMessage('So, you didn\'t feel like you could take us on in an equal fight?')
                            else
                                AddPotentialMessage('So, you didn\'t feel like you could take me on in an equal fight?')
                            end
                        end
                    end
                end
            end
            if bDebugMessages == true then LOG(sFunctionRef..': Considering whether to include outnumbered message, iEnemyHumans='..iEnemyHumans..'; iAllyHumans='..iAllyHumans..'; Active brain count='..M28Team.tTeamData[aiBrain.M28Team][M28Team.subrefiActiveM28BrainCount]) end
            if iEnemyHumans < iAllyHumans + M28Team.tTeamData[aiBrain.M28Team][M28Team.subrefiActiveM28BrainCount] then
                --Check the most brains on a team
                local tiBrainsByTeam = {}
                for iBrain, oBrain in M28Team.tTeamData[aiBrain.M28Team][M28Team.subreftoEnemyBrains] do
                    tiBrainsByTeam[oBrain.M28Team] = (tiBrainsByTeam[oBrain.M28Team] or 0) + 1
                end
                local iHighestCount = 0
                for iTeam, iCount in tiBrainsByTeam do
                    iHighestCount = math.max(iCount, iHighestCount)
                end
                if bDebugMessages == true then LOG(sFunctionRef..': iHighestCount='..iHighestCount..'; Our team count='..iAllyHumans + M28Team.tTeamData[aiBrain.M28Team][M28Team.subrefiActiveM28BrainCount]) end
                if iHighestCount < iAllyHumans + M28Team.tTeamData[aiBrain.M28Team][M28Team.subrefiActiveM28BrainCount] then
                    AddPotentialMessage('You\'re outnumbered, you should retreat while you still can')
                end
            end

            --Get personality specific enemy and ally greetings
            if aiBrain[refiAssignedPersonality] == refiHall then
                if not(tbEnemyFactions[M28UnitInfo.refFactionUEF]) then
                    AddPotentialMessage(LOC('<LOC XGG_MP1_010_010>'), 'XGG_Hall__04566', 'XGG')
                end
                AddPotentialMessage(LOC('<LOC XGG_MP1_020_010>'), 'XGG_Hall__04567', 'XGG')
                AddPotentialMessage(LOC('<LOC XGG_MP1_030_010>'), 'XGG_Hall__04568', 'XGG')
                AddPotentialMessage(LOC('<LOC XGG_MP1_060_010>'), 'XGG_Hall__04571', 'XGG')
                AddPotentialMessage(LOC('<LOC XGG_MP1_080_010>'), 'XGG_Hall__04573', 'XGG')
            elseif aiBrain[refiAssignedPersonality] == refiFletcher then
                AddPotentialMessage(LOC('<LOC X01_T01_200_010>'), 'X01_Fletcher_T01_04531', 'X01_VO')
                AddPotentialMessage(LOC('<LOC X06_M02_011_010>'), 'X06_Fletcher_M02_04482', 'X06_VO')
                AddPotentialMessage(LOC('<LOC X06_T01_830_010>'), 'X06_Fletcher_T01_03044', 'X06_VO')
                AddPotentialMessage(LOC('<LOC X06_T01_840_010>'),'X06_Fletcher_T01_03045', 'X06_VO')
                AddPotentialMessage(LOC('<LOC XGG_MP1_130_010>'), 'XGG_Fletcher_MP1_04578', 'XGG')
                AddPotentialMessage(LOC('<LOC XGG_MP1_090_010>'), 'XGG_Fletcher_MP1_04574', 'XGG')
                if iAllyHumans > 0 then
                    AddPotentialMessage(LOC('<LOC X01_M01_030_010>'),'X01_Fletcher_M01_03419', 'X01_VO', true)
                    if tbAlliedHumanFactions[M28UnitInfo.refFactionAeon] then
                        AddPotentialMessage(LOC('<LOC X01_M01_050_010>'),'X01_Fletcher_M01_02879', 'X01_VO', true)
                    end
                end
                if iAllyHumans > 0 and tbAlliedHumanFactions[M28UnitInfo.refFactionCybran] then
                    AddPotentialMessage(LOC('<LOC X01_M01_040_010>'), 'X01_Fletcher_M01_02877', 'X01_VO', true)
                elseif tbEnemyFactions[M28UnitInfo.refFactionCybran] and not(tbAlliedFactions[M28UnitInfo.refFactionCybran]) then
                    AddPotentialMessage(LOC('<LOC X01_M01_040_010>'), 'X01_Fletcher_M01_02877', 'X01_VO')
                end
                if tbEnemyFactions[M28UnitInfo.refFactionSeraphim] and not(tbAlliedFactions[M28UnitInfo.refFactionSeraphim]) then
                    AddPotentialMessage(LOC('<LOC X01_T01_210_010>'), 'X01_Fletcher_T01_04532', 'X01_VO')
                end
                if tbEnemyFactions[M28UnitInfo.refFactionUEF] then
                    local sEnemyUEFNickname
                    for iBrain, oBrain in ArmyBrains do
                        if not(oBrain.M28Team == aiBrain.M28Team) and not(M28Conditions.IsCivilianBrain(oBrain)) and oBrain:GetFactionIndex() == M28UnitInfo.refFactionUEF then
                            sEnemyUEFNickname = oBrain.Nickname
                            if sEnemyUEFNickname then break end
                        end
                    end
                    if sEnemyUEFNickname then
                        AddPotentialMessage(LOC('<LOC X06_T01_680_010>'), 'X06_Fletcher_T01_03029', 'X06_VO')
                    end
                end
            elseif aiBrain[refiAssignedPersonality] == refiGari then
                AddPotentialMessage(LOC('<LOC X01_M02_013_010>'),'X01_Gari_M02_02896', 'X01_VO')
                AddPotentialMessage(LOC('<LOC X01_T01_180_010>'), 'X01_Gari_T01_04529', 'X01_VO')
                if not(tbAlliedFactions[M28UnitInfo.refFactionUEF]) and tbEnemyFactions[M28UnitInfo.refFactionUEF] then
                    AddPotentialMessage(LOC('<LOC X01_T01_120_010>'),'X01_Gari_T01_04522', 'X01_VO')
                end
                if not(tbAlliedFactions[M28UnitInfo.refFactionCybran]) and tbEnemyFactions[M28UnitInfo.refFactionCybran] then
                    AddPotentialMessage(LOC('<LOC X01_T01_150_010>'), 'X01_Gari_T01_04525', 'X01_VO')
                    local bEnemyLikesBrackman = true
                    if M28Utilities.IsTableEmpty(M28Team.tTeamData[aiBrain.M28Team][M28Team.subreftoEnemyBrains]) == false then
                        for iBrain, oBrain in M28Team.tTeamData[aiBrain.M28Team][M28Team.subreftoEnemyBrains] do
                            if oBrain:GetFactionIndex() == M28UnitInfo.refFactionCybran then
                                if oBrain[refiAssignedPersonality] and not(oBrain[refiAssignedPersonality] == refiDostya) then
                                    bEnemyLikesBrackman = false
                                end
                            end
                        end
                    end
                    if bEnemyLikesBrackman then
                        if math.random(1,2) == 1 then
                            AddPotentialMessage(LOC('<LOC X01_T01_140_010>'),'X01_Gari_T01_04524', 'X01_VO')
                        end
                        AddPotentialMessage(LOC('<LOC X01_M02_260_010>'), 'X01_Gari_M02_03666', 'X01_VO')
                    end

                end
                if not(tbEnemyFactions[M28UnitInfo.refFactionSeraphim]) and tbAlliedFactions[M28UnitInfo.refFactionSeraphim] then
                    AddPotentialMessage(LOC('<LOC X01_T01_160_010>'), 'X01_Gari_T01_04526', 'X01_VO')
                end
                AddPotentialMessage(LOC('<LOC X01_T01_060_010>'), 'X01_Gari_T01_04516', 'X01_VO')

            elseif aiBrain[refiAssignedPersonality] == refiCelene then
                if tbEnemyFactions[M28UnitInfo.refFactionUEF] and not(tbAlliedFactions[M28UnitInfo.refFactionUEF]) then
                    AddPotentialMessage(LOC('<LOC X02_T01_100_010>'), 'X02_Celene_T01_04546', 'X02_VO')
                end
                if tbEnemyFactions[M28UnitInfo.refFactionCybran] and not(tbAlliedFactions[M28UnitInfo.refFactionCybran]) then
                    AddPotentialMessage(LOC('<LOC X02_T01_110_010>'), 'X02_Celene_T01_04547', 'X02_VO')
                end

                AddPotentialMessage(LOC('<LOC X02_M01_050_010>'), 'X02_Celene_M01_03130', 'X02_VO')
                AddPotentialMessage(LOC('<LOC X02_M01_060_010>'), 'X02_Celene_M01_03131', 'X02_VO')
                AddPotentialMessage(LOC('<LOC X02_M02_060_020>'), 'X02_Celene_M02_04277',  'X02_VO')
                AddPotentialMessage(LOC('<LOC X02_T01_120_010>'), 'X02_Celene_T01_04548',  'X02_VO')
                AddPotentialMessage(LOC('<LOC X02_T01_150_010>'), 'X02_Celene_T01_04551','X02_VO')

            elseif aiBrain[refiAssignedPersonality] == refiRhiza then
                if tbEnemyFactions[M28UnitInfo.refFactionSeraphim] and not(tbAlliedFactions[M28UnitInfo.refFactionSeraphim]) then
                    AddPotentialMessage(LOC('<LOC X06_T01_940_010>'), 'X06_Rhiza_T01_03054', 'X06_VO')
                end
                if iAllyHumans > 0 then
                    AddPotentialMessage(LOC('<LOC X03_M01_032_010>'), 'X03_Rhiza_M01_04864', 'X03_VO', true)
                    AddPotentialMessage(LOC('<LOC X03_M01_042_010>'), 'X03_Rhiza_M01_04866', 'X03_VO', true)
                end
                AddPotentialMessage(LOC('<LOC XGG_MP1_200_010>'),'XGG_Rhiza_MP1_04585', 'XGG')
                AddPotentialMessage(LOC('<LOC XGG_MP1_230_010>'), 'XGG_Rhiza_MP1_04588', 'XGG')
                AddPotentialMessage(LOC('<LOC X06_T01_920_010>'), 'X06_Rhiza_T01_03052', 'X06_VO')
            elseif aiBrain[refiAssignedPersonality] == refiVendetta then
                AddPotentialMessage(LOC('<LOC X06_T01_530_010>'), 'X06_Vedetta_T01_03015', 'X06_VO')
            elseif aiBrain[refiAssignedPersonality] == refiKael then
                AddPotentialMessage(LOC('<LOC XGG_MP1_250_010>'), 'XGG_Kael_MP1_04590', 'XGG')
                AddPotentialMessage(LOC('<LOC XGG_MP1_270_010>'), 'XGG_Kael_MP1_04592', 'XGG')
                AddPotentialMessage(LOC('<LOC XGG_MP1_300_010>'), 'XGG_Kael_MP1_04595', 'XGG')
                AddPotentialMessage(LOC('<LOC XGG_MP1_260_010>'), 'XGG_Kael_MP1_04591', 'XGG')
                --QAI - see above
            elseif aiBrain[refiAssignedPersonality] == refiDostya then
                AddPotentialMessage(LOC('<LOC XGG_MP1_330_010>'), 'XGG_Dostya_MP1_04598', 'XGG')
                AddPotentialMessage(LOC('<LOC XGG_MP1_350_010>'), 'XGG_Dostya_MP1_04600', 'XGG')
                AddPotentialMessage(LOC('<LOC XGG_MP1_360_010>'), 'XGG_Dostya_MP1_04601', 'XGG')
                AddPotentialMessage(LOC('<LOC XGG_MP1_400_010>'), 'XGG_Dostya_MP1_04605', 'XGG')
            elseif aiBrain[refiAssignedPersonality] == refiBrackman then
                AddPotentialMessage(LOC('<LOC XGG_MP1_410_010>'), 'XGG_Brackman_MP1_04606', 'XGG')
                AddPotentialMessage(LOC('<LOC XGG_MP1_460_010>'), 'XGG_Brackman_MP1_04611', 'XGG')
            elseif aiBrain[refiAssignedPersonality] == refiHex5 then
                AddPotentialMessage(LOC('<LOC X05_M02_010_010>'), 'X05_Hex5_M02_03825', 'X05_VO')
                AddPotentialMessage(LOC('<LOC X05_M02_270_020>'), 'X05_Hex5_M02_04949', 'X05_VO')
                AddPotentialMessage(LOC('<LOC X05_T01_160_010>'), 'X05_Hex5_T01_04430', 'X05_VO')
                AddPotentialMessage(LOC('<LOC XGG_MP1_570_010>'), 'XGG_Hex5_MP1_04622', 'XGG')
                AddPotentialMessage(LOC('<LOC XGG_MP1_590_010>'), 'XGG_Hex5_MP1_04624', 'XGG')
                AddPotentialMessage(LOC('<LOC XGG_MP1_600_010>'), 'XGG_Hex5_MP1_04625', 'XGG')
                if not(tbEnemyFactions[M28UnitInfo.refFactionSeraphim]) then
                    AddPotentialMessage(LOC('<LOC X05_T01_190_010>'), 'X05_Hex5_T01_04433', 'X05_VO')
                end
            elseif aiBrain[refiAssignedPersonality] == refiOumEoshi then
                AddPotentialMessage(LOC('<LOC X04_T01_010_010>'), 'X04_Oum-Eoshi_T01_04383', 'X04_VO')
                if not(tbEnemyFactions[M28UnitInfo.refFactionSeraphim]) then
                    AddPotentialMessage(LOC('<LOC X04_T01_020_010>'), 'X04_Oum-Eoshi_T01_04384', 'X04_VO')
                end
                if iEnemyHumans > 0 and not(tbEnemyFactions[M28UnitInfo.refFactionSeraphim]) then
                    AddPotentialMessage(LOC('<LOC X06_M03_200_010>'), 'X06_Seth-iavow_M03_03997', 'X06_VO')
                end
                AddPotentialMessage(LOC('<LOC X04_T01_040_010>'), 'X04_Oum-Eoshi_T01_04386', 'X04_VO')
            elseif aiBrain[refiAssignedPersonality] == refiThelUuthow then
                if tbEnemyFactions[M28UnitInfo.refFactionUEF] and not(tbAlliedFactions[M28UnitInfo.refFactionUEF]) then
                    AddPotentialMessage(LOC('<LOC X06_T01_200_010>'), 'X06_Thel-Uuthow_T01_02972',  'X06_VO')
                end
                if tbEnemyFactions[M28UnitInfo.refFactionCybran] and not(tbAlliedFactions[M28UnitInfo.refFactionCybran]) then
                    AddPotentialMessage(LOC('<LOC X06_T01_210_010>'), 'X06_Thel-Uuthow_T01_02973', 'X06_VO')
                end
                if tbEnemyFactions[M28UnitInfo.refFactionAeon] or tbEnemyFactions[M28UnitInfo.refFactionSeraphim] then
                    AddPotentialMessage(LOC('<LOC X06_T01_220_010>'), 'X06_Thel-Uuthow_T01_02974', 'X06_VO')
                end
                AddPotentialMessage(LOC('<LOC X06_T01_260_010>'), 'X06_Thel-Uuthow_T01_02978', 'X06_VO')
            else
                --I.e. where personality is QAI, or we dont have a personality
                --if (aiBrain[refiAssignedPersonality] or refiQAI) == refiQAI then
                if iEnemyHumans >= 1 and bEnemyHasNonSeraphimFaction then
                    AddPotentialMessage(LOC('<LOC X02_T01_180_010>'), 'X02_QAI_T01_04554', 'X02_VO')
                end
                AddPotentialMessage(LOC('<LOC X05_T01_100_010>'), 'X05_QAI_T01_04424', 'X05_VO')
                AddPotentialMessage(LOC('<LOC X02_T01_280_010>'), 'X02_QAI_T01_04564', 'X02_VO')
                AddPotentialMessage(LOC('<LOC X02_T01_220_010>'), 'X02_QAI_T01_04558', 'X02_VO')
                AddPotentialMessage(LOC('<LOC XGG_MP1_490_010>'), 'XGG_QAI_MP1_04614', 'XGG')
                AddPotentialMessage(LOC('<LOC XGG_MP1_500_010>'), 'XGG_QAI_MP1_04615', 'XGG')
                AddPotentialMessage(LOC('<LOC XGG_MP1_510_010>'), 'XGG_QAI_MP1_04616', 'XGG')
                AddPotentialMessage(LOC('<LOC XGG_MP1_530_010>'), 'XGG_QAI_MP1_04618', 'XGG')
                AddPotentialMessage(LOC('<LOC XGG_MP1_540_010>'), 'XGG_QAI_MP1_04619', 'XGG')
                AddPotentialMessage(LOC('<LOC XGG_MP1_560_010>'), 'XGG_QAI_MP1_04621',  'XGG')

                if tbEnemyFactions[M28UnitInfo.refFactionCybran] then
                    AddPotentialMessage(LOC('<LOC X02_T01_250_010>'), 'X02_QAI_T01_04561', 'X02_VO')
                end
                if tbEnemyFactions[M28UnitInfo.refFactionUEF] and not(tbAlliedFactions[M28UnitInfo.refFactionUEF]) then
                    AddPotentialMessage(LOC('<LOC X05_T01_070_010>'), 'X05_QAI_T01_04421', 'X05_VO')
                end
                if iEnemyHumans > 1 then
                    AddPotentialMessage(LOC('<LOC X05_T01_080_010>'), 'X05_QAI_T01_04422', 'X05_VO')
                    AddPotentialMessage(LOC('<LOC X05_T01_010_010>'), 'X05_QAI_T01_04415','X05_VO')
                end
                if (tbAlliedFactions[M28UnitInfo.refFactionUEF] or tbAlliedFactions[M28UnitInfo.refFactionAeon]) and (tbEnemyFactions[M28UnitInfo.refFactionUEF] or tbEnemyFactions[M28UnitInfo.refFactionAeon]) and (aiBrain:GetFactionIndex() == M28UnitInfo.refFactionUEF or aiBrain:GetFactionIndex() == M28UnitInfo.refFactionAeon) then
                    AddPotentialMessage(LOC('<LOC X05_M03_150_020>'), 'X05_QAI_M03_04446', 'X05_VO')
                end
                if not(tbEnemyFactions[M28UnitInfo.refFactionSeraphim]) and aiBrain:GetFactionIndex() == M28UnitInfo.refFactionCybran then
                    AddPotentialMessage(LOC('<LOC X05_T01_110_010>'), 'X05_QAI_T01_04425', 'X05_VO')
                end
                if not(tbEnemyFactions[M28UnitInfo.refFactionSeraphim]) and tbAlliedFactions[M28UnitInfo.refFactionSeraphim] and aiBrain:GetFactionIndex() == M28UnitInfo.refFactionCybran then
                    if tbEnemyFactions[M28UnitInfo.refFactionAeon] then
                        AddPotentialMessage(LOC('<LOC X02_T01_270_010>'), 'X02_QAI_T01_04563', 'X02_VO')
                    end
                    AddPotentialMessage(LOC('<LOC X02_T01_200_010>'), 'X02_QAI_T01_04556', 'X02_VO')
                end
            end
            if M28Utilities.IsTableEmpty(tsPotentialMessages) or (not(sOptionalMessageOverride) and (table.getn(tsPotentialMessages) <= 3 or math.random(1,2) == 1)) then
                AddPotentialMessage('gl hf')
                AddPotentialMessage('gl')
            end
        end
        local oBrainToSendMessage = aiBrain
        if bDebugMessages == true then LOG(sFunctionRef..': Finished getting potential global and team messages, tsPotentialMessages='..repru(tsPotentialMessages)..'; tsPotentialTeamMessages='..repru(tsPotentialTeamMessages)..'; oBrainToSendMessage='..(oBrainToSendMessage.Nickname or 'nil')..'; Table size='..table.getn(tsPotentialMessages)) end
        --Have already waited 20s before getting to this point
        if M28Utilities.IsTableEmpty(tsPotentialMessages) == false and oBrainToSendMessage then
            --Its likely just coincidence, but just incase, will add some randomness based on game settings
            local iTableSize = table.getn(tsPotentialMessages)
            local iRand = math.random(1, iTableSize)
            local iRandomResetCycle = math.min(10, math.floor((math.random(2,3) + M28Team.iPlayersAtGameStart + aiBrain:GetArmyIndex()) * 0.5))
            while iRandomResetCycle > 0 do
                local iTempRand = math.random(1, iTableSize)
                if bDebugMessages == true then LOG(sFunctionRef..': iTempRand='..iTempRand) end
                iRandomResetCycle = iRandomResetCycle - 1
            end
            if bDebugMessages == true then LOG(sFunctionRef..': iRand='..iRand..'; Chosen message='..tsPotentialMessages[iRand]..'; new math.random result='..math.random(1,iTableSize)..'; and a second time='..math.random(1, iTableSize)..'; iTableSize='..iTableSize..'; random 4th time iwth iTableSize='..math.random(1, iTableSize)..'; random 5th time but with hardcoded 6 instead of variable='..math.random(1,6)..'; random 6th time iwth iTableSize='..math.random(1, iTableSize)) end
            --SendMessage(aiBrain, sMessageType, sMessage,                          iOptionalDelayBeforeSending, iOptionalTimeBetweenMessageType, bOnlySendToTeam, bWaitUntilHaveACU, sOptionalSoundCue, sOptionalSoundBank)
            SendMessage(oBrainToSendMessage, (sOptionalMessageTypePrefix or '')..'Start', tsPotentialMessages[iRand], (iOptionalBaseDelayOverride or 20), 120, false, M28Map.bIsCampaignMap, tsCueByMessageIndex[iRand], tsBankBymessageIndex[iRand])
        end
        if M28Utilities.IsTableEmpty(tsPotentialTeamMessages) == false and oBrainToSendMessage then
            local iRand = math.random(1, table.getn(tsPotentialTeamMessages))
            if bDebugMessages == true then LOG(sFunctionRef..': iRand='..iRand..'; Chosen team message='..tsPotentialTeamMessages[iRand]) end
            --SendMessage(aiBrain, sMessageType, sMessage,                          iOptionalDelayBeforeSending, iOptionalTimeBetweenMessageType, bOnlySendToTeam, bWaitUntilHaveACU, sOptionalSoundCue, sOptionalSoundBank)
            SendMessage(oBrainToSendMessage, (sOptionalMessageTypePrefix or '')..'Team'..(aiBrain.M28Team or 1)..'Start', tsPotentialTeamMessages[iRand], 0, 60, true, M28Map.bIsCampaignMap, tsTeamCueIndex[iRand], tsTeamBankIndex[iRand])
        end
    end

    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)
end

function ConsiderPerTeamStartMessage(aiBrain)
    ForkThread(SendStartOfGameMessage, aiBrain, (aiBrain.M28Team - 1) * 10)
end

function ConsiderMessageForACUInTrouble(oACU, aiBrain)
    --Will have been through some conditions just to get here
    local sFunctionRef = 'ConsiderMessageForACUInTrouble'
    local bDebugMessages = false if M28Profiler.bGlobalDebugOverride == true then   bDebugMessages = true end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)


    if aiBrain.M28AI and not(aiBrain.M28IsDefeated) and not(aiBrain:IsDefeated()) and EntityCategoryContains(categories.COMMAND + categories.SUBCOMMANDER, oACU.UnitId) and M28UnitInfo.IsUnitValid(oACU) and M28UnitInfo.GetUnitHealthPercent(oACU) >= 0.15 then
        local tsPotentialMessages = {}
        local tsCueByMessageIndex = {}
        local tsBankBymessageIndex = {}
        local oBrainToSendMessage = aiBrain

        local tsPotentialTeamMessages = {}
        local tsTeamCueIndex = {}
        local tsTeamBankIndex = {}

        function AddPotentialMessage(sMessage, sOptionalCue, sOptionalBank, bIsTeamMessage)
            if bIsTeamMessage then
                table.insert(tsPotentialTeamMessages, sMessage)
                if sOptionalCue and sOptionalBank then
                    local iRef = table.getn(tsPotentialTeamMessages)
                    tsTeamCueIndex[iRef] = sOptionalCue
                    tsTeamBankIndex[iRef] = sOptionalBank
                end

            else
                table.insert(tsPotentialMessages, sMessage)
                if sOptionalCue and sOptionalBank then
                    local iRef = table.getn(tsPotentialMessages)
                    tsCueByMessageIndex[iRef] = sOptionalCue
                    tsBankBymessageIndex[iRef] = sOptionalBank
                end
            end
        end

        local bHaveTeammates = false
        for iBrain, oBrain in ArmyBrains do
            if oBrain.M28Team == aiBrain.M28Team and not(oBrain == aiBrain) and not(oBrain.M28IsDefeated) and not(oBrain:IsDefeated()) then
                bHaveTeammates = true
            end
        end
        if oBrainToSendMessage[refiAssignedPersonality] == refiFletcher then
            AddPotentialMessage(LOC('<LOC X01_M03_100_010>'), 'X01_Fletcher_M03_03695', 'X01_VO')
            AddPotentialMessage(LOC('<LOC X01_T01_230_010>'), 'X01_Fletcher_T01_04534', 'X01_VO')
            if bHaveTeammates then
                AddPotentialMessage(LOC('<LOC X05_M02_300_010>'), 'X05_Fletcher_M02_05108', 'X05_VO', true)
                AddPotentialMessage(LOC('<LOC X01_T01_220_010>'), 'X01_Fletcher_T01_04533', 'X01_VO', true)
                local bHaveUEFTeammate = false
                local bHaveCybranTeammate = false
                for iBrain, oBrain in ArmyBrains do
                    if oBrain.M28Team == aiBrain.M28Team and not(oBrain == aiBrain) and not(oBrain.M28IsDefeated) then
                        if oBrain:GetFactionIndex() == M28UnitInfo.refFactionUEF then bHaveUEFTeammate = true
                        elseif oBrain:GetFactionIndex() == M28UnitInfo.refFactionCybran then bHaveCybranTeammate = true
                        end
                    end
                end
                if bHaveUEFTeammate then
                    AddPotentialMessage(LOC('<LOC X05_M02_310_010>'), 'X05_Fletcher_M02_05109', 'X05_VO', true)
                end
                if bHaveCybranTeammate then
                    AddPotentialMessage(LOC('<LOC X05_M02_320_010>'), 'X05_Fletcher_M02_05110', 'X05_VO', true)
                end
            end
            --is the enemy likely to kill us with air?
            if M28Team.tTeamData[aiBrain.M28Team][M28Team.refiEnemyAirToGroundThreat] >= 500 then
                local tUnitLZData, tUnitLZTeamData = M28Map.GetLandOrWaterZoneData(oACU:GetPosition(), true, aiBrain.M28Team)
                if (tUnitLZTeamData[M28Map.refiEnemyAirToGroundThreat] or 0) >= 400 and (tUnitLZTeamData[M28Map.subrefTThreatEnemyCombatTotal] or 0) <= math.max(200, (tUnitLZTeamData[M28Map.refiEnemyAirToGroundThreat] or 0) * 0.75) then
                    AddPotentialMessage(LOC('<LOC X06_T01_690_010>'), 'X06_Fletcher_T01_03030', 'X06_VO')
                end
            end
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiHall then
            --66% chance of adding hall specific text based messages (otherwise will go for generic)
            if math.random(1,3) > 1 then
                AddPotentialMessage(LOC('<LOC X01_M02_250_020>'), 'X01_Hall_M02_03665', 'X01_VO')
                if bHaveTeammates then
                    AddPotentialMessage(LOC('[{i Hall}]: I need you to come to my aid commander'), nil, nil, true)
                    AddPotentialMessage(LOC('[{i Hall}]: It is imperative that I survive this fight commander'), nil, nil, true)
                end
            end
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiAmalia then
            AddPotentialMessage(LOC('<LOC X05_M02_170_010>'), 'X05_Amalia_M02_03850', 'X05_VO')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiKael then
            if bHaveTeammates then
                AddPotentialMessage(LOC('<LOC X06_M03_060_020>'), 'X06_Kael_M03_04499', 'X06_VO', true)
            end
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiRhiza then
            AddPotentialMessage(LOC('<LOC X06_T01_885_010>'), 'X06_Rhiza_T01_04508', 'X06_VO')
            AddPotentialMessage(LOC('<LOC X06_T01_887_010>'), 'X06_Rhiza_T01_04510', 'X06_VO')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiKael then
            AddPotentialMessage(LOC('<LOC XGG_MP1_250_010>'), 'XGG_Kael_MP1_04590', 'XGG')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiDostya then
            AddPotentialMessage(LOC('<LOC X01_M02_260_020>'), 'X01_Dostya_M02_03667', 'X01_VO')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiBrackman then
            if bHaveTeammates then
                AddPotentialMessage(LOC('<LOC X05_M03_016_010>'), 'X05_Brackman_M03_04953', 'X05_VO', true)
                AddPotentialMessage(LOC('<LOC X05_M03_070_010>'), 'X05_Brackman_M03_03864', 'X05_VO', true)
            end
            AddPotentialMessage(LOC('<LOC XGG_MP1_440_010>'), 'XGG_Brackman_MP1_04609', 'XGG')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiHex5 then
            AddPotentialMessage(LOC('<LOC X05_T01_140_010>'), 'X05_Hex5_T01_04428', 'X05_VO')
            AddPotentialMessage(LOC('<LOC X05_T01_220_010>'), 'X05_Hex5_T01_04436', 'X05_VO')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiQAI then
            AddPotentialMessage(LOC('<LOC X05_M03_325_040>'), 'X05_QAI_M03_04450', 'X05_VO')
            AddPotentialMessage(LOC('<LOC XGG_MP1_520_010>'), 'XGG_QAI_MP1_04617', 'XGG')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiThelUuthow then
            AddPotentialMessage(LOC('<LOC X06_T01_250_010>'), 'X06_Thel-Uuthow_T01_02977', 'X06_VO')
        end

        --General messages
        if bHaveTeammates and M28Utilities.IsTableEmpty(tsPotentialTeamMessages) and M28Utilities.IsTableEmpty(tsPotentialMessages) then
            AddPotentialMessage('I could use a hand here!', nil, nil, true)
            AddPotentialMessage('Uh-oh, I think I\'m in trouble here', nil, nil, true)
            AddPotentialMessage('I don\'t think I\'m going to survive this one...', nil, nil, true)
            AddPotentialMessage('I fear I have failed us, please accept my apologies if I die', nil, nil, true)
            --Does the enemy have more nearby land than us?
            local tUnitLZData, tUnitLZTeamData = M28Map.GetLandOrWaterZoneData(oACU:GetPosition(), true, aiBrain.M28Team)
            if tUnitLZTeamData[M28Map.refiModDistancePercent] > 0.5 and tUnitLZTeamData[M28Map.subrefTThreatEnemyCombatTotal] >= 1000 and M28Team.tTeamData[aiBrain.M28Team][M28Team.subrefiHighestEnemyGroundTech] <= 2 then
                AddPotentialMessage('Maybe I shouldnt have overextended so much...')
                if tUnitLZTeamData[M28Map.refiModDistancePercent] >= 0.7 then
                    AddPotentialMessage('I really shouldn\'nt have sent my ACU so far forwards...')
                end
            end
        end

        --If we have a team only message and a global message then only send one of them
        if bDebugMessages == true then LOG(sFunctionRef..': Finished getting potential global and team messages, tsPotentialMessages='..repru(tsPotentialMessages)..'; tsPotentialTeamMessages='..repru(tsPotentialTeamMessages)..'; oBrainToSendMessage='..(oBrainToSendMessage.Nickname or 'nil')) end
        local bSendGlobal = true
        local bSendTeam = true
        if M28Utilities.IsTableEmpty(tsPotentialMessages) == false and M28Utilities.IsTableEmpty(tsPotentialTeamMessages) == false then
            if math.random(1,2) == 1 then bSendGlobal = false else bSendTeam = false end
        end
        if bSendGlobal and M28Utilities.IsTableEmpty(tsPotentialMessages) == false and oBrainToSendMessage then
            local iRand = math.random(1, table.getn(tsPotentialMessages))
            --SendMessage(aiBrain, sMessageType, sMessage,                          iOptionalDelayBeforeSending, iOptionalTimeBetweenMessageType, bOnlySendToTeam, bWaitUntilHaveACU, sOptionalSoundCue, sOptionalSoundBank)
            SendMessage(oBrainToSendMessage, 'LostUnit'..(oBrainToSendMessage[refiAssignedPersonality] or 0), tsPotentialMessages[iRand], 0, 1200, false, M28Map.bIsCampaignMap, tsCueByMessageIndex[iRand], tsBankBymessageIndex[iRand])
        end
        if bSendTeam and M28Utilities.IsTableEmpty(tsPotentialTeamMessages) == false and oBrainToSendMessage then
            local iRand = math.random(1, table.getn(tsPotentialTeamMessages))
            --SendMessage(aiBrain, sMessageType, sMessage,                          iOptionalDelayBeforeSending, iOptionalTimeBetweenMessageType, bOnlySendToTeam, bWaitUntilHaveACU, sOptionalSoundCue, sOptionalSoundBank)
            SendMessage(oBrainToSendMessage, oBrainToSendMessage.M28Team..'LostUnit'..(oBrainToSendMessage[refiAssignedPersonality] or 0), tsPotentialTeamMessages[iRand], 3, 1200, true, M28Map.bIsCampaignMap, tsTeamCueIndex[iRand], tsTeamBankIndex[iRand])
        end
    end

    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)
end

function JustLostValuableUnit(oUnitID, oKilledUnitBrain, oKillerBrain)
    local sFunctionRef = 'JustLostValuableUnit'
    local bDebugMessages = false if M28Profiler.bGlobalDebugOverride == true then   bDebugMessages = true end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)


    local aiBrain = oKilledUnitBrain
    if aiBrain.M28AI and not(aiBrain.M28IsDefeated) and not(aiBrain:IsDefeated()) then
        local tsPotentialMessages = {}
        local tsCueByMessageIndex = {}
        local tsBankBymessageIndex = {}
        local oBrainToSendMessage = aiBrain

        local tsPotentialTeamMessages = {}
        local tsTeamCueIndex = {}
        local tsTeamBankIndex = {}

        function AddPotentialMessage(sMessage, sOptionalCue, sOptionalBank, bIsTeamMessage)
            if bIsTeamMessage then
                table.insert(tsPotentialTeamMessages, sMessage)
                if sOptionalCue and sOptionalBank then
                    local iRef = table.getn(tsPotentialTeamMessages)
                    tsTeamCueIndex[iRef] = sOptionalCue
                    tsTeamBankIndex[iRef] = sOptionalBank
                end

            else
                table.insert(tsPotentialMessages, sMessage)
                if sOptionalCue and sOptionalBank then
                    local iRef = table.getn(tsPotentialMessages)
                    tsCueByMessageIndex[iRef] = sOptionalCue
                    tsBankBymessageIndex[iRef] = sOptionalBank
                end
            end
        end
        local bHaveTeammates = false
        for iBrain, oBrain in ArmyBrains do
            if oBrain.M28Team == aiBrain.M28Team and not(oBrain == aiBrain) and not(oBrain.M28IsDefeated) and not(oBrain:IsDefeated()) then
                bHaveTeammates = true
            end
        end

        if oBrainToSendMessage[refiAssignedPersonality] == refiFletcher then
            AddPotentialMessage(LOC('<LOC X01_M03_100_010>'), 'X01_Fletcher_M03_03695', 'X01_VO')
            AddPotentialMessage(LOC('<LOC X01_T01_230_010>'), 'X01_Fletcher_T01_04534', 'X01_VO')
            AddPotentialMessage(LOC('<LOC X05_M02_330_010>'), 'X05_Fletcher_M02_05111', 'X05_VO')
            if bHaveTeammates then
                AddPotentialMessage(LOC('<LOC X05_M02_300_010>'), 'X05_Fletcher_M02_05108', 'X05_VO')
                AddPotentialMessage(LOC('<LOC X05_M02_340_010>'), 'X05_Fletcher_M02_05112', 'X05_VO')
            end
            --Were we killed by seraphim?
            if oKillerBrain and oKillerBrain:GetFactionIndex() == M28UnitInfo.refFactionSeraphim then
                AddPotentialMessage(LOC('<LOC X01_M03_090_010>'), 'X01_Fletcher_M03_03691', 'X01_VO')
            end
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiCelene then
            AddPotentialMessage(LOC('<LOC X02_M02_176_010>'), 'X02_Celene_M02_04287', 'X02_VO')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiKael then
            AddPotentialMessage(LOC('<LOC X06_M03_060_020>'), 'X06_Kael_M03_04499', 'X06_VO')
            AddPotentialMessage(LOC('<LOC XGG_MP1_250_010>'), 'XGG_Kael_MP1_04590', 'XGG')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiVendetta then
            AddPotentialMessage(LOC('<LOC X06_T01_570_010>'), 'X06_Vedetta_T01_03019', 'X06_VO')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiRhiza then
            AddPotentialMessage(LOC('<LOC X06_T01_883_010>'), 'X06_Rhiza_T01_04506', 'X06_VO')
            AddPotentialMessage(LOC('<LOC X06_T01_885_010>'), 'X06_Rhiza_T01_04508', 'X06_VO')
            if EntityCategoryContains(M28UnitInfo.refCategoryStructure, oUnitID) then AddPotentialMessage(LOC('<LOC X06_T01_886_010>'), 'X06_Rhiza_T01_04509', 'X06_VO') end
            AddPotentialMessage(LOC('<LOC X06_T01_887_010>'), 'X06_Rhiza_T01_04510', 'X06_VO')
            AddPotentialMessage(LOC('<LOC XGG_MP1_210_010>'), 'XGG_Rhiza_MP1_04586', 'XGG')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiBrackman then
            AddPotentialMessage(LOC('<LOC XGG_MP1_440_010>'), 'XGG_Brackman_MP1_04609', 'XGG')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiHex5 then
            AddPotentialMessage(LOC('<LOC X05_T01_140_010>'), 'X05_Hex5_T01_04428', 'X05_VO')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiQAI then
            if EntityCategoryContains(M28UnitInfo.refCategoryStructure, oUnitID) then
                AddPotentialMessage(LOC('<LOC X05_T01_040_010>'), 'X05_QAI_T01_04418', 'X05_VO')
                AddPotentialMessage(LOC('<LOC X05_T01_050_010>'), 'X05_QAI_T01_04419', 'X05_VO')
            end
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiThelUuthow then
            AddPotentialMessage(LOC('<LOC X06_T01_010_010>'), 'X06_Thel-Uuthow_T01_04462', 'X06_VO')
            AddPotentialMessage(LOC('<LOC X06_T01_250_010>'), 'X06_Thel-Uuthow_T01_02977', 'X06_VO')
        end

        if bDebugMessages == true then LOG(sFunctionRef..': Finished getting potential global and team messages, tsPotentialMessages='..repru(tsPotentialMessages)..'; tsPotentialTeamMessages='..repru(tsPotentialTeamMessages)..'; oBrainToSendMessage='..(oBrainToSendMessage.Nickname or 'nil')) end
        local bSendGlobal = true
        local bSendTeam = true
        if M28Utilities.IsTableEmpty(tsPotentialMessages) == false and M28Utilities.IsTableEmpty(tsPotentialTeamMessages) == false then
            if math.random(1,2) == 1 then bSendGlobal = false else bSendTeam = false end
        end
        if bSendGlobal and M28Utilities.IsTableEmpty(tsPotentialMessages) == false and oBrainToSendMessage then
            local iRand = math.random(1, table.getn(tsPotentialMessages))
            --SendMessage(aiBrain, sMessageType, sMessage,                          iOptionalDelayBeforeSending, iOptionalTimeBetweenMessageType, bOnlySendToTeam, bWaitUntilHaveACU, sOptionalSoundCue, sOptionalSoundBank)
            SendMessage(oBrainToSendMessage, 'LostUnit'..(oBrainToSendMessage[refiAssignedPersonality] or 0), tsPotentialMessages[iRand], 0, 1200, false, M28Map.bIsCampaignMap, tsCueByMessageIndex[iRand], tsBankBymessageIndex[iRand])
        end
        if bSendTeam and M28Utilities.IsTableEmpty(tsPotentialTeamMessages) == false and oBrainToSendMessage then
            local iRand = math.random(1, table.getn(tsPotentialTeamMessages))
            --SendMessage(aiBrain, sMessageType, sMessage,                          iOptionalDelayBeforeSending, iOptionalTimeBetweenMessageType, bOnlySendToTeam, bWaitUntilHaveACU, sOptionalSoundCue, sOptionalSoundBank)
            SendMessage(oBrainToSendMessage, oBrainToSendMessage.M28Team..'LostUnit'..(oBrainToSendMessage[refiAssignedPersonality] or 0), tsPotentialTeamMessages[iRand], 3, 1200, true, M28Map.bIsCampaignMap, tsTeamCueIndex[iRand], tsTeamBankIndex[iRand])
        end
    end

    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)
end

function JustKilledEnemyValuableUnit(oUnitID, oKilledUnitBrain, oKillerBrain)
    local sFunctionRef = 'JustKilledEnemyValuableUnit'
    local bDebugMessages = false if M28Profiler.bGlobalDebugOverride == true then   bDebugMessages = true end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)

    if oKillerBrain.M28AI and oKillerBrain[refiAssignedPersonality] and (not(oKillerBrain[refiAssignedPersonality] == refiQAI) or oKillerBrain:GetFactionIndex() == M28UnitInfo.refFactionCybran) then
        local tsPotentialMessages = {}
        local tsCueByMessageIndex = {}
        local tsBankBymessageIndex = {}
        local oBrainToSendMessage = oKillerBrain

        local tsPotentialTeamMessages = {}
        local tsTeamCueIndex = {}
        local tsTeamBankIndex = {}

        function AddPotentialMessage(sMessage, sOptionalCue, sOptionalBank, bIsTeamMessage)
            if bIsTeamMessage then
                table.insert(tsPotentialTeamMessages, sMessage)
                if sOptionalCue and sOptionalBank then
                    local iRef = table.getn(tsPotentialTeamMessages)
                    tsTeamCueIndex[iRef] = sOptionalCue
                    tsTeamBankIndex[iRef] = sOptionalBank
                end

            else
                table.insert(tsPotentialMessages, sMessage)
                if sOptionalCue and sOptionalBank then
                    local iRef = table.getn(tsPotentialMessages)
                    tsCueByMessageIndex[iRef] = sOptionalCue
                    tsBankBymessageIndex[iRef] = sOptionalBank
                end
            end
        end

        if oBrainToSendMessage[refiAssignedPersonality] == refiFletcher then
            AddPotentialMessage(LOC('<LOC X01_M03_170_010>'), 'X01_Fletcher_M03_03701', 'X01_VO')
            AddPotentialMessage(LOC('<LOC X06_T01_860_010>'), 'X06_Fletcher_T01_03047', 'X06_VO')
            local bHaveTeammates = false
            for iBrain, oBrain in ArmyBrains do
                if oBrain.M28Team == oBrainToSendMessage.M28Team and not(oBrain == oBrainToSendMessage) and not(oBrain.M28IsDefeated) and not(oBrain:IsDefeated()) then
                    bHaveTeammates = true
                    break
                end
            end
            if bHaveTeammates then
                AddPotentialMessage(LOC('<LOC X05_M02_120_010>'), 'X05_Fletcher_M02_03845', 'X05_VO')
                if M28Utilities.IsTableEmpty(M28Team.tTeamData[oBrainToSendMessage.M28Team][M28Team.reftEnemyLandExperimentals]) then
                    AddPotentialMessage(LOC('<LOC X05_M02_140_010>'), 'X05_Fletcher_M02_03847', 'X05_VO')
                end
            end
            AddPotentialMessage(LOC('<LOC XGG_MP1_100_010>'), 'XGG_Fletcher_MP1_04575', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_110_010>'), 'XGG_Fletcher_MP1_04576', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_120_010>'), 'XGG_Fletcher_MP1_04577', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_140_010>'), 'XGG_Fletcher_MP1_04579', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_150_010>'), 'XGG_Fletcher_MP1_04580', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_160_010>'), 'XGG_Fletcher_MP1_04581', 'XGG')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiHall then
            AddPotentialMessage(LOC('<LOC XGG_MP1_030_010>'), 'XGG_Hall__04568', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_040_010>'), 'XGG_Hall__04569', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_050_010>'), 'XGG_Hall__04570', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_080_010>'), 'XGG_Hall__04573', 'XGG')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiGari then
            AddPotentialMessage(LOC('<LOC X01_M02_161_010>'), 'X01_Gari_M02_04245', 'X01_VO')
            AddPotentialMessage(LOC('<LOC X01_T01_040_010>'), 'X01_Gari_T01_04514', 'X01_VO')
            AddPotentialMessage(LOC('<LOC X01_T01_060_010>'), 'X01_Gari_T01_04516', 'X01_VO')
            AddPotentialMessage(LOC('<LOC X01_T01_070_010>'), 'X01_Gari_T01_04517', 'X01_VO')
            if EntityCategoryContains(categories.EXPERIMENTAL, oUnitID) then AddPotentialMessage(LOC('<LOC X01_T01_100_010>'), 'X01_Gari_T01_04520', 'X01_VO') end
            AddPotentialMessage(LOC('<LOC X01_T01_110_010>'), 'X01_Gari_T01_04521', 'X01_VO')
            if oKilledUnitBrain:GetFactionIndex() == M28UnitInfo.refFactionUEF then
                --Check no UEF on our team
                local bHaveUEFOnTeam = false
                for iBrain, oBrain in ArmyBrains do
                    if oBrain.M28Team == oBrainToSendMessage.M28Team and oBrain:GetFactionIndex() == M28UnitInfo.refFactionUEF then
                        bHaveUEFOnTeam = true
                        break
                    end
                end
                if not(bHaveUEFOnTeam) then
                    AddPotentialMessage(LOC('<LOC X01_M02_250_010>'), 'X01_Gari_M02_03664', 'X01_VO')
                end
            elseif oKilledUnitBrain:GetFactionIndex() == M28UnitInfo.refFactionAeon then
                AddPotentialMessage(LOC('<LOC X01_M02_270_010>'), 'X01_Gari_M02_03668', 'X01_VO')
            end
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiRhiza then
            if oKilledUnitBrain:GetFactionIndex() == M28UnitInfo.refFactionAeon then
                AddPotentialMessage(LOC('<LOC X01_M02_270_020>'), 'X01_Rhiza_M02_03669', 'X01_VO')
            end
            AddPotentialMessage(LOC('<LOC X06_T01_900_010>'), 'X06_Rhiza_T01_03050', 'X06_VO')
            AddPotentialMessage(LOC('<LOC X06_T01_910_010>'), 'X06_Rhiza_T01_03051', 'X06_VO')
            AddPotentialMessage(LOC('<LOC X06_T01_920_010>'), 'X06_Rhiza_T01_03052', 'X06_VO')
            AddPotentialMessage(LOC('<LOC X06_T01_930_010>'), 'X06_Rhiza_T01_03053', 'X06_VO')
            AddPotentialMessage(LOC('<LOC XGG_MP1_170_010>'), 'XGG_Rhiza_MP1_04582', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_180_010>'), 'XGG_Rhiza_MP1_04583', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_190_010>'), 'XGG_Rhiza_MP1_04584', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_220_010>'), 'XGG_Rhiza_MP1_04587', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_240_010>'), 'XGG_Rhiza_MP1_04589', 'XGG')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiKael then
            AddPotentialMessage(LOC('<LOC X03_M02_115_020>'), 'X03_Kael_M02_04368', 'X03_VO')
            AddPotentialMessage(LOC('<LOC XGG_MP1_280_010>'), 'XGG_Kael_MP1_04593', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_290_010>'), 'XGG_Kael_MP1_04594', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_310_010>'), 'XGG_Kael_MP1_04596', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_320_010>'), 'XGG_Kael_MP1_04597', 'XGG')

        elseif oBrainToSendMessage[refiAssignedPersonality] == refiCelene then
            if EntityCategoryContains(categories.EXPERIMENTAL, oUnitID) then
                AddPotentialMessage(LOC('<LOC X02_T01_001_010>'), 'X02_Celene_T01_04782', 'X02_VO')
            end
            AddPotentialMessage(LOC('<LOC X02_T01_090_010>'), 'X02_Celene_T01_04544', 'X02_VO')
            AddPotentialMessage(LOC('<LOC X02_T01_095_010>'), 'X02_Celene_T01_04545', 'X02_VO')
            AddPotentialMessage(LOC('<LOC X02_T01_070_010>'), 'X02_Celene_T01_04542', 'X02_VO')
            AddPotentialMessage(LOC('<LOC X02_T01_090_010>'), 'X02_Celene_T01_04544', 'X02_VO')

        elseif oBrainToSendMessage[refiAssignedPersonality] == refiVendetta then
            local bHaveTeammates = false
            for iBrain, oBrain in ArmyBrains do
                if oBrain.M28Team == oBrainToSendMessage.M28Team and not(oBrain==oBrainToSendMessage) and not(oBrain.M28IsDefeated) and not(oBrain:IsDefeated()) then
                    bHaveTeammates = true
                    break
                end
            end
            if bHaveTeammates then
                AddPotentialMessage(LOC('<LOC X06_T01_500_010>'), 'X06_Vedetta_T01_03012', 'X06_VO')
            end
            if oKilledUnitBrain:GetFactionIndex() == M28UnitInfo.refFactionCybran then
                AddPotentialMessage(LOC('<LOC X06_T01_520_010>'), 'X06_Vedetta_T01_03014', 'X06_VO')
            end
            if oKilledUnitBrain:GetFactionIndex() == M28UnitInfo.refFactionAeon then
                AddPotentialMessage(LOC('<LOC X06_T01_540_010>'), 'X06_Vedetta_T01_03016', 'X06_VO')
            end
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiDostya then
            AddPotentialMessage(LOC('<LOC XGG_MP1_340_010>'), 'XGG_Dostya_MP1_04599', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_370_010>'), 'XGG_Dostya_MP1_04602', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_380_010>'), 'XGG_Dostya_MP1_04603', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_390_010>'), 'XGG_Dostya_MP1_04604', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_400_010>'), 'XGG_Dostya_MP1_04605', 'XGG')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiBrackman then
            AddPotentialMessage(LOC('<LOC XGG_MP1_410_010>'), 'XGG_Brackman_MP1_04606', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_420_010>'), 'XGG_Brackman_MP1_04607', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_430_010>'), 'XGG_Brackman_MP1_04608', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_450_010>'), 'XGG_Brackman_MP1_04610', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_460_010>'), 'XGG_Brackman_MP1_04611', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_470_010>'), 'XGG_Brackman_MP1_04612', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_480_010>'), 'XGG_Brackman_MP1_04613', 'XGG')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiHex5 then
            AddPotentialMessage(LOC('<LOC X05_T01_150_010>'), 'X05_Hex5_T01_04429', 'X05_VO')
            AddPotentialMessage(LOC('<LOC XGG_MP1_580_010>'), 'XGG_Hex5_MP1_04623', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_610_010>'), 'XGG_Hex5_MP1_04626', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_620_010>'), 'XGG_Hex5_MP1_04627', 'XGG')
            AddPotentialMessage(LOC('<LOC XGG_MP1_640_010>'), 'XGG_Hex5_MP1_04629', 'XGG')

        elseif oBrainToSendMessage[refiAssignedPersonality] == refiQAI then
            AddPotentialMessage(LOC('<LOC X02_T01_210_010>'), 'X02_QAI_T01_04557', 'X02_VO')
            AddPotentialMessage(LOC('<LOC X02_T01_220_010>'), 'X02_QAI_T01_04558', 'X02_VO')
            if not(oKilledUnitBrain:GetFactionIndex() == M28UnitInfo.refFactionSeraphim) then
                AddPotentialMessage(LOC('<LOC X02_T01_180_010>'), 'X02_QAI_T01_04554', 'X02_VO')
            end
            AddPotentialMessage(LOC('<LOC XGG_MP1_550_010>'), 'XGG_QAI_MP1_04620', 'XGG')

        elseif oBrainToSendMessage[refiAssignedPersonality] == refiOumEoshi then
            AddPotentialMessage(LOC('<LOC X04_M03_055_010>'), 'X04_Oum-Eoshi_M03_04402', 'X04_VO')
            AddPotentialMessage(LOC('<LOC X04_T01_030_010>'), 'X04_Oum-Eoshi_T01_04385', 'X04_VO')
            --If against non-Seraphim
            if not(oKilledUnitBrain:GetFactionIndex() == M28UnitInfo.refFactionSeraphim) then
                AddPotentialMessage(LOC('<LOC X04_M03_057_010>'), 'X04_Oum-Eoshi_M03_04404', 'X04_VO')
            end
            if oKilledUnitBrain:GetFactionIndex() == M28UnitInfo.refFactionUEF then
                AddPotentialMessage(LOC('<LOC X04_M03_090_010>'), 'X04_Oum-Eoshi_M03_03767', 'X04_VO')
            end
            AddPotentialMessage(LOC('<LOC X01_T01_250_010>'), 'X01_seraphim_T01_05123', 'X01_VO')
        elseif oBrainToSendMessage[refiAssignedPersonality] == refiThelUuthow then
            AddPotentialMessage(LOC('<LOC X06_T01_240_010>'), 'X06_Thel-Uuthow_T01_02976', 'X06_VO')
            if not(oKilledUnitBrain:GetFactionIndex() == M28UnitInfo.refFactionSeraphim) then
                AddPotentialMessage(LOC('<LOC X06_T01_190_010>'), 'X06_Thel-Uuthow_T01_02971', 'X06_VO')
            end
            if oKilledUnitBrain:GetFactionIndex() == M28UnitInfo.refFactionCybran then
                AddPotentialMessage(LOC('<LOC X06_T01_210_010>'), 'X06_Thel-Uuthow_T01_02973', 'X06_VO')
            end
            AddPotentialMessage(LOC('<LOC X06_T01_260_010>'), 'X06_Thel-Uuthow_T01_02978', 'X06_VO')
        end

        if bDebugMessages == true then LOG(sFunctionRef..': Finished getting potential global and team messages, tsPotentialMessages='..repru(tsPotentialMessages)..'; tsPotentialTeamMessages='..repru(tsPotentialTeamMessages)..'; oBrainToSendMessage='..(oBrainToSendMessage.Nickname or 'nil')) end
        local bSendGlobal = true
        local bSendTeam = true
        if M28Utilities.IsTableEmpty(tsPotentialMessages) == false and M28Utilities.IsTableEmpty(tsPotentialTeamMessages) == false then
            if math.random(1,2) == 1 then bSendGlobal = false else bSendTeam = false end
        end
        if bSendGlobal and M28Utilities.IsTableEmpty(tsPotentialMessages) == false and oBrainToSendMessage then
            local iRand = math.random(1, table.getn(tsPotentialMessages))
            --SendMessage(aiBrain, sMessageType, sMessage,                          iOptionalDelayBeforeSending, iOptionalTimeBetweenMessageType, bOnlySendToTeam, bWaitUntilHaveACU, sOptionalSoundCue, sOptionalSoundBank)
            SendMessage(oBrainToSendMessage, 'KilledUnit'..(oBrainToSendMessage[refiAssignedPersonality] or 0), tsPotentialMessages[iRand], 0, 1200, false, M28Map.bIsCampaignMap, tsCueByMessageIndex[iRand], tsBankBymessageIndex[iRand])
        end
        if bSendTeam and M28Utilities.IsTableEmpty(tsPotentialTeamMessages) == false and oBrainToSendMessage then
            local iRand = math.random(1, table.getn(tsPotentialTeamMessages))
            --SendMessage(aiBrain, sMessageType, sMessage,                          iOptionalDelayBeforeSending, iOptionalTimeBetweenMessageType, bOnlySendToTeam, bWaitUntilHaveACU, sOptionalSoundCue, sOptionalSoundBank)
            SendMessage(oBrainToSendMessage, oBrainToSendMessage.M28Team..'KilledUnit'..(oBrainToSendMessage[refiAssignedPersonality] or 0), tsPotentialTeamMessages[iRand], 3, 1200, true, M28Map.bIsCampaignMap, tsTeamCueIndex[iRand], tsTeamBankIndex[iRand])
        end
    end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)
end

function PartCompleteExperimentalDamaged(oUnitDamaged, oUnitCausingDamage)
    local sFunctionRef = 'PartCompleteExperimentalDamaged'
    local bDebugMessages = false if M28Profiler.bGlobalDebugOverride == true then   bDebugMessages = true end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)

    if not(oUnitDamaged[refbGivenUnitRelatedMessage]) then
        local oM28DamagerBrain = oUnitCausingDamage:GetAIBrain()
        if oM28DamagerBrain.M28AI and oM28DamagerBrain[refiAssignedPersonality] and (not(oM28DamagerBrain[refiAssignedPersonality] == refiQAI) or oM28DamagerBrain:GetFactionIndex() == M28UnitInfo.refFactionCybran) then
            oUnitDamaged[refbGivenUnitRelatedMessage] = true --even if dont have message set to true so we arent reconsidering this every time it takes damage

            local tsPotentialMessages = {}
            local tsCueByMessageIndex = {}
            local tsBankBymessageIndex = {}
            local oBrainToSendMessage = oM28DamagerBrain

            local tsPotentialTeamMessages = {}
            local tsTeamCueIndex = {}
            local tsTeamBankIndex = {}

            function AddPotentialMessage(sMessage, sOptionalCue, sOptionalBank, bIsTeamMessage)
                if bIsTeamMessage then
                    table.insert(tsPotentialTeamMessages, sMessage)
                    if sOptionalCue and sOptionalBank then
                        local iRef = table.getn(tsPotentialTeamMessages)
                        tsTeamCueIndex[iRef] = sOptionalCue
                        tsTeamBankIndex[iRef] = sOptionalBank
                    end

                else
                    table.insert(tsPotentialMessages, sMessage)
                    if sOptionalCue and sOptionalBank then
                        local iRef = table.getn(tsPotentialMessages)
                        tsCueByMessageIndex[iRef] = sOptionalCue
                        tsBankBymessageIndex[iRef] = sOptionalBank
                    end
                end
            end
            if oM28DamagerBrain[refiAssignedPersonality] == refiFletcher then
                AddPotentialMessage(LOC('<LOC X06_T01_585_010>'),'X06_Fletcher_T01_04803', 'X06_VO')
                AddPotentialMessage(LOC('<LOC X06_T01_587_010>'), 'X06_Fletcher_T01_04805', 'X06_VO')

            elseif oM28DamagerBrain[refiAssignedPersonality] == refiGari then
                AddPotentialMessage(LOC('<LOC X01_T01_001_010>'), 'X01_Gari_T01_04779', 'X01_VO')
                AddPotentialMessage(LOC('<LOC X01_T01_002_010>'), 'X01_Gari_T01_04780', 'X01_VO')
                AddPotentialMessage(LOC('<LOC X01_T01_003_010>'), 'X01_Gari_T01_04781', 'X01_VO')
            elseif oM28DamagerBrain[refiAssignedPersonality] == refiCelene then
                AddPotentialMessage(LOC('<LOC X02_T01_002_010>'), 'X02_Celene_T01_04783', 'X02_VO')
                AddPotentialMessage(LOC('<LOC X02_T01_003_010>'), 'X02_Celene_T01_04784', 'X02_VO')
            elseif oM28DamagerBrain[refiAssignedPersonality] == refiVendetta then
                AddPotentialMessage(LOC('<LOC X06_T01_275_010>'), 'X06_Vedetta_T01_04800', 'X06_VO')
                AddPotentialMessage(LOC('<LOC X06_T01_276_010>'), 'X06_Vedetta_T01_04801', 'X06_VO')
                AddPotentialMessage(LOC('<LOC X06_T01_277_010>'), 'X06_Vedetta_T01_04802', 'X06_VO')
            elseif oM28DamagerBrain[refiAssignedPersonality] == refiQAI then
                AddPotentialMessage(LOC('<LOC X02_T01_165_010>'), 'X02_QAI_T01_04785', 'X02_VO')
                AddPotentialMessage(LOC('<LOC X02_T01_166_010>'), 'X02_QAI_T01_04786', 'X02_VO')
                AddPotentialMessage(LOC('<LOC X02_T01_167_010>'), 'X02_QAI_T01_04787', 'X02_VO')
            elseif oM28DamagerBrain[refiAssignedPersonality] == refiHex5 then
                AddPotentialMessage(LOC('<LOC X05_T01_125_010>'), 'X05_Hex5_T01_04794', 'X05_VO')
                AddPotentialMessage(LOC('<LOC X05_T01_126_010>'), 'X05_Hex5_T01_04795', 'X05_VO')
                AddPotentialMessage(LOC('<LOC X05_T01_127_010>'), 'X05_Hex5_T01_04796', 'X05_VO')
            elseif oM28DamagerBrain[refiAssignedPersonality] == refiOumEoshi then
                AddPotentialMessage(LOC('<LOC X04_T01_001_010>'), 'X04_Oum-Eoshi_T01_04788', 'X04_VO')
                AddPotentialMessage(LOC('<LOC X04_T01_002_010>'), 'X04_Oum-Eoshi_T01_04789', 'X04_VO')
                AddPotentialMessage(LOC('<LOC X04_T01_003_010>'), 'X04_Oum-Eoshi_T01_04790', 'X04_VO')
            elseif oM28DamagerBrain[refiAssignedPersonality] == refiThelUuthow then
                AddPotentialMessage(LOC('<LOC X06_T01_001_010>'), 'X06_Thel-Uuthow_T01_04797', 'X06_VO')
                AddPotentialMessage(LOC('<LOC X06_T01_002_010>'), 'X06_Thel-Uuthow_T01_04798', 'X06_VO')
                AddPotentialMessage(LOC('<LOC X06_T01_003_010>'), 'X06_Thel-Uuthow_T01_04799', 'X06_VO')
            end

            if bDebugMessages == true then LOG(sFunctionRef..': Finished getting potential global and team messages, tsPotentialMessages='..repru(tsPotentialMessages)..'; tsPotentialTeamMessages='..repru(tsPotentialTeamMessages)..'; oBrainToSendMessage='..(oBrainToSendMessage.Nickname or 'nil')) end
            local bSendGlobal = true
            local bSendTeam = true
            if M28Utilities.IsTableEmpty(tsPotentialMessages) == false and M28Utilities.IsTableEmpty(tsPotentialTeamMessages) == false then
                if math.random(1,2) == 1 then bSendGlobal = false else bSendTeam = false end
            end

            if bSendGlobal and M28Utilities.IsTableEmpty(tsPotentialMessages) == false and oBrainToSendMessage then
                local iRand = math.random(1, table.getn(tsPotentialMessages))
                --SendMessage(aiBrain, sMessageType, sMessage,                          iOptionalDelayBeforeSending, iOptionalTimeBetweenMessageType, bOnlySendToTeam, bWaitUntilHaveACU, sOptionalSoundCue, sOptionalSoundBank)
                SendMessage(oBrainToSendMessage, 'ExpDam'..(oBrainToSendMessage[refiAssignedPersonality] or 0), tsPotentialMessages[iRand], 0, 600, false, M28Map.bIsCampaignMap, tsCueByMessageIndex[iRand], tsBankBymessageIndex[iRand])
            end
            if bSendTeam and M28Utilities.IsTableEmpty(tsPotentialTeamMessages) == false and oBrainToSendMessage then
                local iRand = math.random(1, table.getn(tsPotentialTeamMessages))
                --SendMessage(aiBrain, sMessageType, sMessage,                          iOptionalDelayBeforeSending, iOptionalTimeBetweenMessageType, bOnlySendToTeam, bWaitUntilHaveACU, sOptionalSoundCue, sOptionalSoundBank)
                SendMessage(oBrainToSendMessage, oBrainToSendMessage.M28Team..'ExpDam'..(oBrainToSendMessage[refiAssignedPersonality] or 0), tsPotentialTeamMessages[iRand], 3, 600, true, M28Map.bIsCampaignMap, tsTeamCueIndex[iRand], tsTeamBankIndex[iRand])
            end
        end
    end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)
end

function SendUnitCapMessage(oBrainToSendMessage)
    local sFunctionRef = 'SendUnitCapMessage'
    local bDebugMessages = false if M28Profiler.bGlobalDebugOverride == true then   bDebugMessages = true end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)

    local tsPotentialMessages = {
        'If only the unit cap was higher...',
        ':( I hate having to kill my own units due to the unit cap',
        'If I lose this I\'m blaming the unit cap!',
        'I hope the unit cap is hurting you as much as it\'s hurting me',
        'Can your CPU not handle a higher unit cap?'
    }
    local iRand = math.random(1, table.getn(tsPotentialMessages))
    if bDebugMessages == true then LOG(sFunctionRef..': iRand='..iRand..'; Will send message if it hasnt already been sent, message='..(tsPotentialMessages[iRand] or 'nil')..'; Time='..GetGameTimeSeconds()) end
    SendMessage(oBrainToSendMessage, 'UnitCap', tsPotentialMessages[iRand], 0, 1000000, false)
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)
end

function SendUnitReclaimedMessage(oEngineer, oReclaim)
    local sFunctionRef = 'SendUnitReclaimedMessage'
    local bDebugMessages = false if M28Profiler.bGlobalDebugOverride == true then   bDebugMessages = true end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)

    local tsPotentialMessages = {
        'Great, now I have to deal with my so called teammates reclaiming my units, thanks a lot ' .. oEngineer:GetAIBrain().Nickname,
        'Hey ' .. oEngineer:GetAIBrain().Nickname .. ', quit reclaiming my units!',
        'You\’re reclaiming my unit ' .. oEngineer:GetAIBrain().Nickname .. '? You know I’m on the same team as you right?',
        'Just be warnted ' .. oEngineer:GetAIBrain().Nickname .. ', if you keep reclaiming my units, I have more apm for a reclaim war!',
        oEngineer:GetAIBrain().Nickname..' stop reclaiming my units, I don\'t like toxic teammates.',
        'No need to be greedy by reclaiming my units '..oEngineer:GetAIBrain().Nickname,
    }
    local sBlueprintDesc
    local oBP
    if oReclaim.GetBlueprint then oBP = oReclaim:GetBlueprint() sBlueprintDesc = LOC(oBP.Description) end
    if sBlueprintDesc then
        table.insert(tsPotentialMessages, 'Why are you reclaiming my '..sBlueprintDesc..' '..oEngineer:GetAIBrain().Nickname..'?')
        table.insert(tsPotentialMessages, 'Why would you reclaim my '..sBlueprintDesc..' '..oEngineer:GetAIBrain().Nickname..'? There I was thinking we could be friends.')
    end

    local iRand = math.random(1, table.getn(tsPotentialMessages))
    if bDebugMessages == true then LOG(sFunctionRef..': iRand='..iRand..'; Will send message if it hasnt already been sent, message='..(tsPotentialMessages[iRand] or 'nil')..'; Time='..GetGameTimeSeconds()) end
    SendMessage(oReclaim:GetAIBrain(), 'Ally reclaiming'..oEngineer:GetAIBrain():GetArmyIndex(), tsPotentialMessages[iRand], 0, 100000, false)
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)
end

function SendSlowdownModeMessage(oBrainToSendMessage)
    local sFunctionRef = 'SendSlowdownModeMessage'
    local bDebugMessages = false if M28Profiler.bGlobalDebugOverride == true then   bDebugMessages = true end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)

    local tsPotentialMessages = {
        'Even my apm cant keep up with this many units!',
        'I have too many units to handle, I\'m going to have to take things at a slower pace',
        'I hope your cpu can keep up with this many units',
        'Engaging protocols for handling large unit numbers',
        'I\'m all worn out managing this many units, I think I\'ll take things a bit slower now',
    }
    local iRand = math.random(1, table.getn(tsPotentialMessages))
    if bDebugMessages == true then LOG(sFunctionRef..': iRand='..iRand..'; Will send message if it hasnt already been sent, message='..(tsPotentialMessages[iRand] or 'nil')..'; Time='..GetGameTimeSeconds()) end
    SendMessage(oBrainToSendMessage, 'Slowdown', tsPotentialMessages[iRand], 0, 1000000, false, true)
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)
end

function ConsiderQAIAboutToAttackMessage(oExperimental)
    --Intended to be called for QAI personality when we have an experimental and enemy doesnt
    WaitSeconds(20)
    if M28UnitInfo.IsUnitValid(oExperimental) then
        local aiBrain = oExperimental:GetAIBrain()
        if aiBrain.M28AI and aiBrain[refiAssignedPersonality] == refiQAI then
            local iTeam = oExperimental:GetAIBrain().M28Team
            while M28UnitInfo.IsUnitValid(oExperimental) and not(oExperimental[M28UnitInfo.refiTimeLastTriedRetreating]) and M28Utilities.IsTableEmpty(M28Team.tTeamData[iTeam][M28Team.reftEnemyLandExperimentals]) do
                if oExperimental[M28UnitInfo.refiLastWeaponEvent] then
                    --We have fired a weapon, so decent chance we are close to enemies
                    SendMessage(aiBrain, 'AttackSoon', LOC('<LOC X02_M02_160_010>'), 10, 10000, false, true, 'X02_QAI_M02_04278', 'X02_VO', nil)
                end
                WaitSeconds(1)
            end
        end
    end
end
function IsTeamCoalition(iTeam)
    for iBrain, oBrain in ArmyBrains do
        if oBrain.M28Team == iTeam then
            if oBrain:GetFactionIndex() == M28UnitInfo.refFactionSeraphim then
                return false
            elseif oBrain.refiAssignedPersonality then
                if oBrain.refiAssignedPersonality == refiCelene
                        or oBrain.refiAssignedPersonality == refiVendetta
                        or oBrain.refiAssignedPersonality == refiKael
                        or oBrain.refiAssignedPersonality == refiGari
                        or oBrain.refiAssignedPersonality == refiHex5
                        or oBrain.refiAssignedPersonality == refiQAI then
                    return false
                end
            end
        end
    end
    return true
end

function SendMessageAboutTooManyPings(iTeam)
    local sFunctionRef = 'SendMessageAboutTooManyPings'
    local bDebugMessages = false if M28Profiler.bGlobalDebugOverride == true then   bDebugMessages = true end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)

    if M28Utilities.IsTableEmpty(M28Team.tTeamData[iTeam][M28Team.subreftoFriendlyActiveM28Brains]) == false then
        local oBrainToSendMessage
        for iBrain, oBrain in M28Team.tTeamData[iTeam][M28Team.subreftoFriendlyActiveM28Brains] do
            if oBrain.BrainType == 'AI' then
                if not(oBrainToSendMessage) or oBrain[refiAssignedPersonality] == refiFletcher then
                    oBrainToSendMessage = oBrain
                end
            end
        end

        local tsPotentialTeamMessages = {}
        local tsTeamCueIndex = {}
        local tsTeamBankIndex = {}
        local tsPotentialMessages = {}
        local tsCueByMessageIndex = {}
        local tsBankBymessageIndex = {}
        function AddPotentialMessage(sMessage, sOptionalCue, sOptionalBank, bIsTeamMessage)
            if bIsTeamMessage then
                table.insert(tsPotentialTeamMessages, sMessage)
                if sOptionalCue and sOptionalBank then
                    local iRef = table.getn(tsPotentialTeamMessages)
                    tsTeamCueIndex[iRef] = sOptionalCue
                    tsTeamBankIndex[iRef] = sOptionalBank
                end

            else
                table.insert(tsPotentialMessages, sMessage)
                if sOptionalCue and sOptionalBank then
                    local iRef = table.getn(tsPotentialMessages)
                    tsCueByMessageIndex[iRef] = sOptionalCue
                    tsBankBymessageIndex[iRef] = sOptionalBank
                end
            end
        end

        if oBrainToSendMessage[refiAssignedPersonality] == refiFletcher then
            AddPotentialMessage('[Fletcher]: Yeah, yeah. Give it a rest already with those pings', 'X05_Fletcher_M02_04950', 'X05_VO', true)
        else
            AddPotentialMessage('Shutup', nil, nil, true)
            AddPotentialMessage('I cant hear myself think with all those pings', nil, nil, true)
            AddPotentialMessage('I heard you with the first ping', nil, nil, true)
            AddPotentialMessage('Do you realise I ignore such pings?', nil, nil, true)
            AddPotentialMessage('Enough with the pings already', nil, nil, true)
            AddPotentialMessage('Please stop pinging so much, it\'s annoying', nil, nil, true)
        end

        if bDebugMessages == true then LOG(sFunctionRef..': Finished getting potential global and team messages, tsPotentialMessages='..repru(tsPotentialMessages)..'; tsPotentialTeamMessages='..repru(tsPotentialTeamMessages)..'; oBrainToSendMessage='..(oBrainToSendMessage.Nickname or 'nil')) end
        local bSendGlobal = true
        local bSendTeam = true
        if M28Utilities.IsTableEmpty(tsPotentialMessages) == false and M28Utilities.IsTableEmpty(tsPotentialTeamMessages) == false then
            if math.random(1,2) == 1 then bSendGlobal = false else bSendTeam = false end
        end
        if bSendGlobal and M28Utilities.IsTableEmpty(tsPotentialMessages) == false and oBrainToSendMessage then
            local iRand = math.random(1, table.getn(tsPotentialMessages))
            --SendMessage(aiBrain, sMessageType, sMessage,                          iOptionalDelayBeforeSending, iOptionalTimeBetweenMessageType, bOnlySendToTeam, bWaitUntilHaveACU, sOptionalSoundCue, sOptionalSoundBank)
            SendMessage(oBrainToSendMessage, 'TooManyPings'..oBrainToSendMessage.M28Team, tsPotentialMessages[iRand], 0, 600, false, M28Map.bIsCampaignMap, tsCueByMessageIndex[iRand], tsBankBymessageIndex[iRand])
        end
        if bSendTeam and M28Utilities.IsTableEmpty(tsPotentialTeamMessages) == false and oBrainToSendMessage then
            local iRand = math.random(1, table.getn(tsPotentialTeamMessages))
            --SendMessage(aiBrain, sMessageType, sMessage,                          iOptionalDelayBeforeSending, iOptionalTimeBetweenMessageType, bOnlySendToTeam, bWaitUntilHaveACU, sOptionalSoundCue, sOptionalSoundBank)
            SendMessage(oBrainToSendMessage, 'TooManyPings'..oBrainToSendMessage.M28Team, tsPotentialTeamMessages[iRand], 3, 600, true, M28Map.bIsCampaignMap, tsTeamCueIndex[iRand], tsTeamBankIndex[iRand])
        end

    end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)
end

function SendMessageAboutToxicChat(oBrainToSendMessage, bTargetedAtPerson)
    local sFunctionRef = 'SendMessageAboutToxicChat'
    local bDebugMessages = false if M28Profiler.bGlobalDebugOverride == true then   bDebugMessages = true end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)


    local tsPotentialTeamMessages = {}
    local tsTeamCueIndex = {}
    local tsTeamBankIndex = {}
    local tsPotentialMessages = {}
    local tsCueByMessageIndex = {}
    local tsBankBymessageIndex = {}
    function AddPotentialMessage(sMessage, sOptionalCue, sOptionalBank, bIsTeamMessage)
        if bIsTeamMessage then
            table.insert(tsPotentialTeamMessages, sMessage)
            if sOptionalCue and sOptionalBank then
                local iRef = table.getn(tsPotentialTeamMessages)
                tsTeamCueIndex[iRef] = sOptionalCue
                tsTeamBankIndex[iRef] = sOptionalBank
            end

        else
            table.insert(tsPotentialMessages, sMessage)
            if sOptionalCue and sOptionalBank then
                local iRef = table.getn(tsPotentialMessages)
                tsCueByMessageIndex[iRef] = sOptionalCue
                tsBankBymessageIndex[iRef] = sOptionalBank
            end
        end
    end

    --[[if oBrainToSendMessage[refiAssignedPersonality] == refiFletcher then
        AddPotentialMessage('[Fletcher]: Yeah, yeah. Give it a rest already with those pings', 'X05_Fletcher_M02_04950', 'X05_VO', true)
    else--]]
    AddPotentialMessage('No need to be rude')
    AddPotentialMessage('No toxic chat please')
    AddPotentialMessage('can\'t we all just...get along?')
    AddPotentialMessage('Reported to your AI overlords')
    if bTargetedAtPerson then
        AddPotentialMessage('no you')
        AddPotentialMessage('why?')
        AddPotentialMessage('make me')
    end


    --end

    if bDebugMessages == true then LOG(sFunctionRef..': Finished getting potential global and team messages, tsPotentialMessages='..repru(tsPotentialMessages)..'; tsPotentialTeamMessages='..repru(tsPotentialTeamMessages)..'; oBrainToSendMessage='..(oBrainToSendMessage.Nickname or 'nil')) end

    if M28Utilities.IsTableEmpty(tsPotentialMessages) == false and oBrainToSendMessage then
        local iRand = math.random(1, table.getn(tsPotentialMessages))
        --SendMessage(aiBrain, sMessageType, sMessage,                          iOptionalDelayBeforeSending, iOptionalTimeBetweenMessageType, bOnlySendToTeam, bWaitUntilHaveACU, sOptionalSoundCue, sOptionalSoundBank)
        SendMessage(oBrainToSendMessage, 'Toxic chat', tsPotentialMessages[iRand], 1, 10000, false, M28Map.bIsCampaignMap, tsCueByMessageIndex[iRand], tsBankBymessageIndex[iRand])
        --NOTE if copying - message type should include team ID if want messages to be 1-off for team instead of global
    end

    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)
end

function ForkedSendMessagePing(tLocation, iBrainIndex, sMessage, iOptionalSecondsBeforeRemoving)
    local data = {
        Owner = iBrainIndex - 1,
        Location = tLocation,
        Name = sMessage,
        Color = 'fffafa00', --For some reason this is missing from BasePingData, my guess is it gets added in based on player colour
    }
    --Below per import("/lua/simping.lua").PingTypes[data.Type]
    local tBasePingData = {Type = 'Marker', Lifetime = 5, Ring = '/game/marker/ring_yellow02-blur.dds', ArrowColor = 'yellow', Sound = 'UI_Main_IG_Click', Marker = true}
    data = table.merged(data, tBasePingData)
    SimPing.SpawnPing(data)
    if iOptionalSecondsBeforeRemoving then
        local iPingID = SimPing.GetPingID(data.Owner) - 1
        WaitSeconds(iOptionalSecondsBeforeRemoving)
        RemovePing(data.Owner, iPingID)
    end
end

function SendMessagePing(tLocation, iBrainIndex, sMessage, iOptionalSecondsBeforeRemoving)
    ForkThread(ForkedSendMessagePing, tLocation, iBrainIndex, sMessage, iOptionalSecondsBeforeRemoving) --Want to call via forked thread in case iOptionalSecondsBeforeRemoving is specified
end

function RemovePing(iOwner, iPingID)
    --E.g. if want to remove a marker ping, as not possible to set them to expire after x seconds (other pings can have a time limit set on them though so shouldnt need to use this)
    --iOwner is iBrainIndex - 1
    local ping = {}
    ping.Action = 'delete'
    ping.Owner = iOwner
    ping.ID = iPingID
    SimPing.UpdateMarker(ping)
end


function SendTextMarkerWarningWhenHaveVisualOnEnemy(aiBrain, oUnit)
    local sFunctionRef = 'SendTextMarkerWarningWhenHaveVisualOnEnemy'
    local bDebugMessages = false if M28Profiler.bGlobalDebugOverride == true then   bDebugMessages = true end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)
    --Once have visual on enemy unit want to warn teammates
    if M28UnitInfo.IsUnitValid(oUnit) then
        local iTeam = aiBrain.M28Team
        local bHaveHumanOrOtherAIOnTeam = false
        if bDebugMessages == true then LOG(sFunctionRef..': Start of code, Unit='..oUnit.UnitId..M28UnitInfo.GetUnitLifetimeCount(oUnit)..'; aiBrain='..aiBrain.Nickname..'; Time='..GetGameTimeSeconds()) end
        if M28Utilities.IsTableEmpty(M28Team.tTeamData[iTeam][M28Team.subreftoFriendlyHumanAndAIBrains]) == false then
            for iBrain, oBrain in M28Team.tTeamData[iTeam][M28Team.subreftoFriendlyHumanAndAIBrains] do
                if not(oBrain.M28AI) or oBrain.BrainType == 'Human' then
                    bHaveHumanOrOtherAIOnTeam = true
                    break
                end
            end
        end
        if bDebugMessages == true then LOG(sFunctionRef..': bHaveHumanOrOtherAIOnTeam='..tostring(bHaveHumanOrOtherAIOnTeam)..'; ScenarioInfo.Options.M28Teammate='..(ScenarioInfo.Options.M28Teammate or 'nil')) end
        local sMessageCode = 'OnVis'..iTeam..oUnit.UnitId..M28UnitInfo.GetUnitLifetimeCount(oUnit)
        local tsPotentialNames = {}
        if EntityCategoryContains(M28UnitInfo.refCategorySML - categories.MOBILE - categories.EXPERIMENTAL, oUnit.UnitId) then
            table.insert(tsPotentialNames, 'Nuke')
            table.insert(tsPotentialNames, 'Nuke launcher')
            table.insert(tsPotentialNames, 'sml')
            table.insert(tsPotentialNames, 'Get SMD!')
        elseif oUnit.UnitId == 'ual0401' then
            table.insert(tsPotentialNames, 'GC')
            table.insert(tsPotentialNames, LOC(oUnit:GetBlueprint().General.UnitName))
        elseif oUnit.UnitId == 'url0402' then
            table.insert(tsPotentialNames, 'Monkey')
            table.insert(tsPotentialNames, LOC(oUnit:GetBlueprint().General.UnitName))
        elseif oUnit.UnitId == 'xsl0401' then
            table.insert(tsPotentialNames, 'Chicken')
            table.insert(tsPotentialNames, LOC(oUnit:GetBlueprint().General.UnitName))
        elseif oUnit.UnitId == 'xrl0403' then
            table.insert(tsPotentialNames, 'Mega')
            table.insert(tsPotentialNames, LOC(oUnit:GetBlueprint().General.UnitName))
        elseif oUnit.UnitId == 'uel0401' then
            table.insert(tsPotentialNames, 'Fatty')
            table.insert(tsPotentialNames, LOC(oUnit:GetBlueprint().General.UnitName))
        elseif EntityCategoryContains(M28UnitInfo.refCategoryFixedT3Arti, oUnit.UnitId) then
            table.insert(tsPotentialNames, 'T3 arti')
            table.insert(tsPotentialNames, 'Arti')
        else
            table.insert(tsPotentialNames, LOC(oUnit:GetBlueprint().General.UnitName))
        end

        local sUnitName = tsPotentialNames[math.random(1, table.getn(tsPotentialNames))]

        if bHaveHumanOrOtherAIOnTeam and ScenarioInfo.Options.M28Teammate == 1 then
            local fnSendMessage = function()
                --If enemy has fired weapon but we lack visual of them then just send a message
                if oUnit[M28UnitInfo.refiLastWeaponEvent] and not(M28UnitInfo.CanSeeUnit(aiBrain, oUnit, true)) and ((oUnit[M28UnitInfo.refiCombatRange] or 0) >= 100 or EntityCategoryContains(M28UnitInfo.refCategorySML, oUnit.UnitId)) then
                    if EntityCategoryContains(M28UnitInfo.refCategorySML, oUnit.UnitId) then
                        local iLoadedSMD = 0
                        local iUnloadedSMD = 0
                        local iUnbuiltSMD = 0
                        for iBrain, oBrain in M28Team.tTeamData[iTeam][M28Team.subreftoFriendlyHumanAndAIBrains] do
                            local tSMD = oBrain:GetListOfUnits(M28UnitInfo.refCategorySMD, false, true)
                            if M28Utilities.IsTableEmpty(tSMD) == false then
                                for iSMD, oSMD in tSMD do
                                    if oSMD:GetTacticalSiloAmmoCount() > 0 then
                                        iLoadedSMD = iLoadedSMD + 1
                                    elseif oSMD:GetFractionComplete() == 1 then
                                        iUnloadedSMD = iUnloadedSMD + 1
                                    else
                                        iUnbuiltSMD = iUnbuiltSMD + 1
                                    end
                                end
                            end
                        end
                        local tsPotentialMessage = {}
                        if iLoadedSMD > 0 then
                            if iUnloadedSMD == 0 and iUnbuiltSMD == 0 then
                                table.insert(tsPotentialMessage, 'SMD is loaded')
                                table.insert(tsPotentialMessage, 'Hope they target the SMD')
                            else
                                table.insert(tsPotentialMessage, 'We have '..iLoadedSMD..' SMD loaded')
                                table.insert(tsPotentialMessage, 'Hope they target the loaded SMD')
                            end
                        elseif iUnloadedSMD > 0 then
                            table.insert(tsPotentialMessage, ':(')
                            table.insert(tsPotentialMessage, 'SMD isnt loaded yet')
                        elseif iUnbuiltSMD > 0 then
                            table.insert(tsPotentialMessage, 'SMD hasnt finished construction :(')
                        else
                            table.insert(tsPotentialMessage, ':(')
                            table.insert(tsPotentialMessage, 'Ouch, we\'re completely defenceless')
                            table.insert(tsPotentialMessage, 'Looks like that\'s the game gone')
                        end
                        local sMessage = tsPotentialMessage[math.random(1, table.getn(tsPotentialMessage))]
                        sMessageCode = 'OnVisSML'..iTeam
                        SendMessage(aiBrain, sMessageCode, sMessage, 0, 300, true, true, nil, nil, nil)
                    else
                        SendMessage(aiBrain, sMessageCode, 'Enemy '..sUnitName.. ' detected', 0, 1000000, true, true, nil, nil, nil)
                    end
                else
                    SendMessagePing(oUnit:GetPosition(), aiBrain:GetArmyIndex(), sUnitName, 90)
                end
            end
            if M28UnitInfo.CanSeeUnit(aiBrain, oUnit, true) then
                if bDebugMessages == true then LOG(sFunctionRef..': Can already see unit so will send message now') end
                fnSendMessage()
            else
                --If want to ahve trigger based on visual then could use the below; however decided to ignore this approach as want a trigger when the unit fires its weapon
                --[[local TriggerFile = import("/lua/scenariotriggers.lua")
                if bDebugMessages == true then LOG(sFunctionRef..': Creating army intel trigger') end

                --Code documnentation on one of the functions tried:
                --CreateArmyIntelTrigger(callback, aiBrain, reconType, blip, value, category, onceOnly, targetAIBrain)

                --Example of usage from coop (are a couple of others similar to this):
                --OumEoshiTM:AddIntelCategoryTaunt('X04_M03_057', ArmyBrains[Player1], ArmyBrains[Seraphim], categories.xsl0401, 1)

                --Example of code attempted:
                TriggerFile.CreateArmyIntelTrigger(fnSendMessage, aiBrain, 'LOSNow', false, true, categories[oUnit.UnitId], true, oUnit:GetAIBrain())
                --]]


                while M28UnitInfo.IsUnitValid(oUnit) do
                    if M28UnitInfo.CanSeeUnit(aiBrain, oUnit, true) or oUnit[M28UnitInfo.refiLastWeaponEvent] then
                        --Send warning/marker
                        fnSendMessage()
                        break
                    end
                    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)
                    WaitSeconds(2)
                    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerStart)
                end
            end
        end
    end
    M28Profiler.FunctionProfiler(sFunctionRef, M28Profiler.refProfilerEnd)
end

