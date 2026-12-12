-- [ui3] (ours, 2026-12-12; Q3-ui3, ui.md F-ui-150, the taunts) The numbered taunts of a Reforged game: 98 lines, where the
-- game's own table has 64. The 34 added lines sit between the game's own, so the numbers from 17 up are not the game's:
--   1-16 the game's 1-16 | 17-22 new | 23-30 the game's 17-24 | 31-33 new | 34-41 the game's 25-32 | 42-56 new |
--   57-64 the game's 33-40 | 65-72 the game's 41-48 | 73-80 the game's 49-56 | 81-83 new | 84-91 the game's 57-64 | 92-98 new
-- The game's taunt module (our hook of /lua/ui/game/taunt.lua) calls Merge in a Reforged game and puts the result in the
-- game's own table, so the typed number, the sender and the receiver of the game are used as they are. A Vanilla game keeps
-- the game's 64 in its numbers.
-- Each new entry: [number] = { text = '<LOC key>[{i Who}]: what is said', bank = the sound bank, cue = the line's cue }. The
-- banks are sound banks of the game's own install (Voice/US).

First = 1
Last = 98

-- the game's number -> the number added to it, by the game's number: from, to, shift
local Shifts = {
    { 1, 16, 0 }, { 17, 24, 6 }, { 25, 32, 9 }, { 33, 40, 24 }, { 41, 48, 24 }, { 49, 56, 24 }, { 57, 64, 27 },
}

New = {
    [17] = { text = "<LOC X01_M01_040_010>[{i Fletcher}]: A Cybran, huh? I thought you guys would be busy changing the water in Brackman's brain tank.", bank = 'X01_VO', cue = 'X01_Fletcher_M01_02877' },
    [18] = { text = "<LOC X01_M03_170_010>[{i Fletcher}]: That's what I love to see. Burn, baby, burn!", bank = 'X01_VO', cue = 'X01_Fletcher_M03_03701' },
    [19] = { text = "<LOC X05_M02_270_030>[{i Fletcher}]: Yeah, yeah. Give it a rest already.", bank = 'X05_VO', cue = 'X05_Fletcher_M02_04950' },
    [20] = { text = "<LOC X06_T01_587_010>[{i Fletcher}]: You can't stop me with that experimental! I'll destroy it first!", bank = 'X06_VO', cue = 'X06_Fletcher_T01_04805' },
    [21] = { text = "<LOC X06_T01_690_010>[{i Fletcher}]: You're a coward.", bank = 'X06_VO', cue = 'X06_Fletcher_T01_03030' },
    [22] = { text = "<LOC X06_T01_860_010>[{i Fletcher}]: There is no stopping me!", bank = 'X06_VO', cue = 'X06_Fletcher_T01_03047' },
    [31] = { text = "<LOC X06_T01_885_010>[{i Rhiza}]: Such a thing will not stop me!", bank = 'X06_VO', cue = 'X06_Rhiza_T01_04508' },
    [32] = { text = "<LOC X06_T01_887_010>[{i Rhiza}]: You mistake me if you think I will be cowed!", bank = 'X06_VO', cue = 'X06_Rhiza_T01_04510' },
    [33] = { text = "<LOC X06_T01_920_010>[{i Rhiza}]: Soon you will know my wrath!", bank = 'X06_VO', cue = 'X06_Rhiza_T01_03052' },
    [42] = { text = "<LOC X02_M02_060_020>[{i Celene}]: There is nothing here for you but death.", bank = 'X02_VO', cue = 'X02_Celene_M02_04277' },
    [43] = { text = "<LOC X02_T01_070_010>[{i Celene}]: Every day you grow weaker. Your end is drawing near.", bank = 'X02_VO', cue = 'X02_Celene_T01_04542' },
    [44] = { text = "<LOC X02_T01_090_010>[{i Celene}]: Nothing can save you now!", bank = 'X02_VO', cue = 'X02_Celene_T01_04544' },
    [45] = { text = "<LOC X02_T01_110_010>[{i Celene}]: There is nothing I enjoy more than hunting Cybrans.", bank = 'X02_VO', cue = 'X02_Celene_T01_04547' },
    [46] = { text = "<LOC X02_T01_150_010>[{i Celene}]: I will not be defeated by the likes of you!", bank = 'X02_VO', cue = 'X02_Celene_T01_04551' },
    [47] = { text = "<LOC X02_T01_001_010>[{i Celene}]: No, you may not have that experimental.", bank = 'X02_VO', cue = 'X02_Celene_T01_04782' },
    [48] = { text = "<LOC X01_T01_040_010>[{i Gari}]: Your tenacity is admirable, but the outcome of this battle was determined long ago.", bank = 'X01_VO', cue = 'X01_Gari_T01_04514' },
    [49] = { text = "<LOC X01_T01_060_010>[{i Gari}]: Now you will taste the fury of the Order of the Illuminate.", bank = 'X01_VO', cue = 'X01_Gari_T01_04516' },
    [50] = { text = "<LOC X01_T01_070_010>[{i Gari}]: You have nowhere to hide, nowhere to run.", bank = 'X01_VO', cue = 'X01_Gari_T01_04517' },
    [51] = { text = "<LOC X01_T01_100_010>[{i Gari}]: Not even your most powerful weapon can stand before me.", bank = 'X01_VO', cue = 'X01_Gari_T01_04520' },
    [52] = { text = "<LOC X01_T01_110_010>[{i Gari}]: Beg for mercy and perhaps I shall grant you an honorable death.", bank = 'X01_VO', cue = 'X01_Gari_T01_04521' },
    [53] = { text = "<LOC X01_T01_150_010>[{i Gari}]: You are an abomination. I will take great pleasure in exterminating you.", bank = 'X01_VO', cue = 'X01_Gari_T01_04525' },
    [54] = { text = "<LOC X01_T01_180_010>[{i Gari}]: The Order is eternal. There is no stopping us.", bank = 'X01_VO', cue = 'X01_Gari_T01_04529' },
    [55] = { text = "<LOC X06_T01_560_010>[{i Vendetta}]: Nice try.", bank = 'X06_VO', cue = 'X06_Vedetta_T01_03018' },
    [56] = { text = "<LOC X06_T01_570_010>[{i Vendetta}]: I am not defeated yet!", bank = 'X06_VO', cue = 'X06_Vedetta_T01_03019' },
    [81] = { text = "<LOC X02_T01_220_010>[{i QAI}]: All calculations indicate that your demise is near.", bank = 'X02_VO', cue = 'X02_QAI_T01_04558' },
    [82] = { text = "<LOC X02_T01_280_010>[{i QAI}]: If you destroy this ACU, another shall rise in its place. I am endless.", bank = 'X02_VO', cue = 'X02_QAI_T01_04564' },
    [83] = { text = "<LOC X05_T01_080_010>[{i QAI}]: I have examined our previous battles and created the appropriate subroutines to counter your strategies. You cannot win.", bank = 'X05_VO', cue = 'X05_QAI_T01_04422' },
    [92] = { text = "<LOC X05_T01_190_010>[{i Hex5}]: You will bow before the Seraphim.", bank = 'X05_VO', cue = 'X05_Hex5_T01_04433' },
    [93] = { text = "<LOC X04_T01_020_010>[{i Oum-Eoshi}]: Only one species can attain perfection.", bank = 'X04_VO', cue = 'X04_Oum-Eoshi_T01_04384' },
    [94] = { text = "<LOC X04_T01_030_010>[{i Oum-Eoshi}]: Do not fret. Dying by my hand is the supreme honor.", bank = 'X04_VO', cue = 'X04_Oum-Eoshi_T01_04385' },
    [95] = { text = "<LOC X04_T01_040_010>[{i Oum-Eoshi}]: Soon there will be more of us than you can possibly ever hope to defeat.", bank = 'X04_VO', cue = 'X04_Oum-Eoshi_T01_04386' },
    [96] = { text = "<LOC X06_T01_210_010>[{i Thel-Uuthow}]: You Cybrans die as easily as any other human.", bank = 'X06_VO', cue = 'X06_Thel-Uuthow_T01_02973' },
    [97] = { text = "<LOC X06_T01_240_010>[{i Thel-Uuthow}]: Bow down before our might, and we may spare you.", bank = 'X06_VO', cue = 'X06_Thel-Uuthow_T01_02976' },
    [98] = { text = "<LOC X06_T01_260_010>[{i Thel-Uuthow}]: You will perish at my hand.", bank = 'X06_VO', cue = 'X06_Thel-Uuthow_T01_02978' },
}

-- the new number of one of the game's own numbers (1-64), or nil
function NumberOf(original)
    for _, s in Shifts do
        if original >= s[1] and original <= s[2] then return original + s[3] end
    end
    return nil
end

-- The 98-line table of a Reforged game, built from the game's own 64 (a table of lines by number). Returns nil when the
-- game's table is not the 64 lines this one is made for, so nothing is changed then.
function Merge(original)
    if type(original) ~= 'table' or table.getn(original) ~= 64 then return nil end
    local merged = {}
    for i = 1, 64 do
        merged[NumberOf(i)] = original[i]
    end
    for n, line in New do
        merged[n] = line
    end
    for n = First, Last do
        if not merged[n] then return nil end
    end
    return merged
end

-- ---- receiving a taunt: the voice rule (F-ui-150, Reader R-q4 Q21) --------------------------------------------------

VoiceEvery = 10   -- seconds: a sender's voice taunt plays only if none of theirs played in the last ten (the text always shows)
-- (for the tests) sender -> the clock's seconds of the last voice played for them, and how many voices played and were held back
VoiceAt = {}
Played, Held = 0, 0
local previous   -- the voice handle playing

-- A taunt from `sender` (the game's receiver, in a Reforged game; our hook of /lua/ui/game/taunt.lua registers it): nothing
-- happens unless the option Multiplayer Taunts is on; a number with no line is ignored; the line is posted as an all-chat
-- line; its voice plays only when that sender's last voice is ten seconds old (a new voice stops the one playing).
-- `lines` is the game's own taunt table (the 98 lines in a Reforged game).
function Received(sender, msg, lines)
    local Prefs = import('/lua/user/prefs.lua')
    if Prefs.GetOption('mp_taunt_head_enabled') ~= 'true' then return false end
    local taunt = type(msg) == 'table' and type(lines) == 'table' and lines[msg.data]
    if not taunt then return false end
    local now = GetSystemTimeSeconds()
    local last = VoiceAt[sender]
    if not last or now - last >= VoiceEvery then
        VoiceAt[sender] = now
        Played = Played + 1
        StopSound(previous)
        previous = PlayVoice(Sound({ Cue = taunt.cue, Bank = taunt.bank }))
    else
        Held = Held + 1
    end
    import('/lua/ui/game/chat.lua').ReceiveChat(sender, { Chat = true, text = LOC(taunt.text), to = 'all' })
    return true
end

-- ---- the AIs' text lines (F-ui-150, Reader R-q4 Q21 b) ---------------------------------------------------------------
-- Two sets of lines in the AIs' own voice, as plain chat lines: one an AI says to its enemies when it is switched off
-- (defeated), one it says to everyone when it takes over the army of a player who left. The simulation says when
-- (Sync.ReforgedAIChat: { army, kind = 'lost' | 'took', pick }, our fixes' aibrain.lua block 9) and the pick number; the
-- line is pick's place in the set. A chat line is never a voice.
Lines = {
    lost = {
        "GG",
        "Good game.",
        "Well played.",
        "That was a good fight.",
        "You win this one.",
        "Nicely done.",
        "I will be back.",
    },
    took = {
        "I will take over from here.",
        "This army is under my command now.",
        "Do not worry. I have it from here.",
    },
}

Shown = {}   -- (for the tests) every line posted: { army, kind, text }

function AIChat(list)
    if type(list) ~= 'table' then return end
    local focus = GetFocusArmy()
    for _, t in list do
        local set = type(t) == 'table' and Lines[t.kind]
        local a = set and GetArmiesTable().armiesTable[t.army]
        if a then
            -- (the defeat line is for the AI's enemies: a watcher, and a player it is not allied with or the same as)
            local toMe = t.kind ~= 'lost' or focus == -1 or (focus ~= t.army and not IsAlly(focus, t.army))
            if toMe then
                local text = set[math.mod(math.floor(tonumber(t.pick) or 0), table.getn(set)) + 1]
                table.insert(Shown, { army = t.army, kind = t.kind, text = text })
                import('/lua/ui/game/chat.lua').ReceiveChat(a.nickname, { Chat = true, text = text, to = 'all' })
            end
        end
    end
end
