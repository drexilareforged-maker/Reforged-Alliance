#!/usr/bin/env python3
"""Makes mods/M28AI-Reforged from a clean copy of M28AI (by maudlin27, CC BY-NC-SA 4.0).

    py -3.12 tools/m28_import.py <clean copy of M28AI>            write the folder
    py -3.12 tools/m28_import.py <clean copy of M28AI> --check    write nothing: is the folder exactly what this makes?

Every change of ours to M28 is in this file and nowhere else. A change is an exact text that must be found exactly as often as
stated; if not, everything stops and nothing is written. So with a new version of M28: run this, look at what stopped, correct it here.
A passage that is taken out because it is not maudlin27's is not quoted here: it is named by its first and last line and the
checksum of what lies between.
mods/M28AI-Reforged/reforged/ and the empty models (*.scm) are our own work, made elsewhere; they are not touched.

    py -3.12 tools/m28_import.py --list               write tools/m28_files.txt: every file of the folder with its checksum
    py -3.12 tools/m28_import.py --verify <folder>    is a copy of the folder (a build's, the source pack's) exactly that list? (0 or 1)

Licence: the tool is ours, MIT. The passages of M28AI quoted in it (the old texts, and the new ones made from them) are not: they are
maudlin27's, CC BY-NC-SA 4.0, as the folder they belong to.
"""
import argparse
import hashlib
import os
import re
import sys

VERSION = 332
COMMIT = '0ab0b298'
DATE = '2026-12-29'
OLD, NEW = '/mods/M28AI/', '/mods/M28AI-Reforged/'
PATHS = 447           # (how often OLD stands in the kept files after the changes below; written as NEW)
LOC_TEXTS = 333       # (English of the original game behind a <LOC id>)
HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TARGET = os.path.join(HERE, 'mods', 'M28AI-Reforged')
LIST = os.path.join(HERE, 'tools', 'm28_files.txt')

# ---------------------------------------------------------------------------------------------------------------- left out

LEFT_OUT = [  # (path or folder/, why; what refers to it is changed below)
    ('.git', 'the makers\' own version keeping'),
    ('.gitattributes', 'the makers\' own version keeping'),
    ('.idea/', 'settings of an editor'),
    ('installation.txt', 'how to install M28AI into other versions of the game; nothing is installed here'),
    ('M28AI.jpg', 'picture of the mod: its maker is not named'),
    ('textures/', 'pictures of the button for armies shared by a human and M28, which is not offered'),
    ('hook/lua/ui/', 'the same button, its tooltip, and a test switch for the game speed'),
    ('hook/lua/SimCallbacks.lua', 'the same button\'s order'),
    ('hook/lua/SimObjectives.lua', 'campaign objectives; M28 plays skirmish games only here, and part of it is the original game\'s code'),
    ('hook/lua/sim/ScenarioUtilities.lua', 'start of an M28 army in LOUD, with LOUD\'s code; campaign platoons'),
    ('hook/lua/aibrains/', 'hooks a file this game does not have'),
    ('hook/lua/loudutilities.lua', 'hooks a file this game does not have (and is empty)'),
    ('hook/lua/AIChatSorian.lua', 'empty'),
    ('hook/lua/sim/NavUtils.lua', 'hooks a file this game does not have (and is empty)'),
    ('hook/lua/sim/CalcBallisticAcceleration.lua', 'hooks a file this game does not have'),
    ('hook/lua/sim/Units/', 'hooks files this game does not have'),
    ('hook/lua/sim/weapons/', 'hooks a file this game does not have'),
    ('lua/AI/M28Brain.lua', 'the brain class for FAF, never loaded here'),
    ('lua/AI/CustomAIs_v2/', 'the list of AIs for FAF\'s lobby; Reforged has its own'),
    ('lua/AI/CustomAITooltips/', 'texts for LOUD\'s lobby'),
    ('lua/AI/LobbyTooltips/', 'texts for FAF\'s lobby'),
    ('lua/CustomOptions/', 'the options for LOUD\'s lobby'),
    ('lua/AI/LOUD/M28NavDebug.lua', 'drawing for the maker\'s tests, used by nothing'),
    ('lua/AI/LOUD/M28SimSyncUtils.lua', 'taken from FAF; reforged/compat.lua does its work'),
    ('lua/AI/LOUD/M28SharedColor.lua', 'a colour library taken from FAF; reforged/colour.lua does its work'),
    ('lua/AI/Steam/simsyncutils.lua', 'taken from FAF, used by nothing'),
    ('lua/AI/Steam/NavDataStructures.lua', 'taken from FAF, used by nothing'),
    ('lua/AI/Steam/sorianutilities.lua', 'after another author\'s code; reforged/compat.lua does its work'),
]
OURS = ('reforged/',)  # (and *.scm)
REPLACED = [('units/*/*_lod0.scm', 'five empty models of another author; ours are one empty bone, made for this')]

# ----------------------------------------------------------------------------------------------------------------- changes

NOTES = [  # number, what the change does; in the order of CHANGES.md
    ('C1', 'Every fixed path /mods/M28AI/ is /mods/M28AI-Reforged/. A path only.'),
    ('C2', 'M28 starts for its own AI keys (they begin with m28); in the original game it took over the keys easy and medium. '
           'm28aie and m28aiecheat are its easy form.'),
    ('C3', 'The game\'s own OnSiloBuildEnd runs again: the test asked for another function\'s name.'),
    ('C5', 'OnWeaponFired: the class below is called only if it has that function.'),
    ('C7', 'In the original game (Vanilla) the UEF commander\'s nano repair is spelled DamageStablization; M28 asks for it by that name there.'),
    ('C8', 'What happens to a projectile that is shot down stays the game\'s. M28 only tells the launcher of it first. '
           'Its own version replaced the game\'s, with FAF\'s kill count; its OnTrackTargetGround is gone, this game has no such event.'),
    ('C9', 'Units forbidden in the lobby: M28 looks them up in ScenarioInfo.M28Restricted. Its Steam form always said "allowed".'),
    ('C14', 'The global function repr stays the game\'s, and the game\'s option Share is not written.'),
    ('C16', 'A voice line for one team is handed to the interface together with the team\'s army; there it is decided who hears it. '
            'M28 asked in the simulation who is watching, which differs from PC to PC.'),
    ('C17', 'A teleport file only other versions of the game have is asked for before it is loaded. M28\'s own values for its absence are used.'),
    ('C19', 'Messages that are wrong here are gone: "active for AI: Normal", "no AI have been selected", and the request to report '
            'problems with this changed copy to maudlin27.'),
    ('C20', 'Lines of the game in chat go out as their <LOC id>, and the interface puts in the words of the reader\'s language; a unit\'s name '
            'inside a sentence is the one in its blueprint. M28 translated them in the simulation, so its state depended on each PC\'s language.'),
    ('P1', 'Taken out: parts of FAF and of other authors (functions for texts and tables, rounding, memory figures, sorted loops, unit '
           'numbers, chat and voice). The callers use reforged/compat.lua, our own work. A chat line names its army by number: two armies may have one name.'),
    ('P2', 'Taken out: the calculation of where a bomb will land, a copy of FAF\'s. It ran only for an event this game does not have; '
           'M28\'s own way for all other cases stays.'),
    ('P3', 'Taken out: RevealCiviliansToAI, begun from another author\'s code and no longer used by M28 itself.'),
    ('P4', 'Taken out: commented passages of FAF\'s and the original game\'s scripts.'),
    ('P5', 'Taken out: the English of the original game behind its <LOC id> tags, the comments that quote its voice lines, and the commented list of '
           'its voice lines at the end of M28Chat.lua. Ids and sound names stay.'),
    ('P6', 'What referred to files left out: the row of M28Brain in a table of memory figures, LOUD\'s option list, and the '
           'thanks for the empty model in the five unit files.'),
    ('P7', 'mod_info.lua: our own uid, description and note on the licence, no picture, and not to be chosen by hand.'),
    ('P8', 'FAF\'s colour library is gone. The two places that used it, both only for drawing while testing, use reforged/colour.lua, our own work; '
           'FAF\'s own file is no longer looked for.'),
    ('E1', 'The navigation mesh is made by the engine where it can (src/sim/m28_nav.cpp, after Willem \'Jip\' Wijnia\'s generator, MIT): the same '
           'tables, number for number, in a small part of the time. So are three functions of their NavUtils that look up the label at a place. '
           'The Lua stays and does it where the engine does not.'),
]

COMPAT = "import('/mods/M28AI/reforged/compat.lua')"
COLOUR = "import('/mods/M28AI/reforged/colour.lua')"
CHANGES = []  # (number, file, count, old, new)
CUTS = []     # (number, file, first text, last text, checksum of the passage, new)
PATTERNS = []  # (number, file, count, pattern, new)


def change(number, file, old, new, count=1):
    CHANGES.append((number, file, count, old, new))


def cut(number, file, first, last, checksum, new=''):
    """From the beginning of `first` to the end of `last` (the first one after it)."""
    CUTS.append((number, file, first, last, checksum, new))


# C2, C19: who is M28
F = 'hook/lua/aibrain.lua'
change('C2', F, "            --Only apply M28 to easy and normal\n", "            --Reforged: M28's own keys, not the game's easy and medium\n")
change('C2', F, "(sPersonality == 'easy' or sPersonality == 'medium')", "type(sPersonality) == 'string' and string.sub(sPersonality, 1, 3) == 'm28'")
change('C2', F, "if sPersonality == 'easy' then", "if sPersonality == 'm28aie' or sPersonality == 'm28aiecheat' then")
change('C19', F, "                ForkThread(M28Overseer.ConsiderSteamMessageIfNoM28)\n", "")

# C3: missiles built
for F in ('hook/lua/sim/Unit.lua', 'hook/lua/seraphimunits.lua'):
    change('C3', F, "if M28OldUnit.OnMissileBuilt then M28OldUnit.OnSiloBuildEnd(self, weapon) end",
           "if M28OldUnit.OnSiloBuildEnd then M28OldUnit.OnSiloBuildEnd(self, weapon) end --Reforged: asked for OnMissileBuilt")

# C5
change('C5', 'hook/lua/sim/Weapon.lua', "        M28OldWeapon.OnWeaponFired(self, target)\n",
       "        if M28OldWeapon.OnWeaponFired then M28OldWeapon.OnWeaponFired(self, target) end --Reforged: not every class below has it\n")

# C7
change('C7', 'lua/AI/M28ACU.lua', "        for iUpgradeWanted, sUpgradeWanted in oACU[reftPreferredUpgrades] do\n            bInvalidUpgrade = false\n",
       "        --Reforged: the original game's UEF commander spells this upgrade DamageStablization\n"
       "        if oBP.Enhancements['DamageStablization'] and not(oBP.Enhancements['DamageStabilization']) then\n"
       "            for iUpgradeWanted, sUpgradeWanted in oACU[reftPreferredUpgrades] do\n"
       "                if sUpgradeWanted == 'DamageStabilization' then oACU[reftPreferredUpgrades][iUpgradeWanted] = 'DamageStablization' end\n"
       "            end\n"
       "        end\n"
       "        for iUpgradeWanted, sUpgradeWanted in oACU[reftPreferredUpgrades] do\n            bInvalidUpgrade = false\n")

# C8
F = 'hook/lua/sim/projectile.lua'
cut('C8', F, "        OnKilled = function(self, instigator, type, overkillRatio)\n", "            M28OldProjectile.OnTrackTargetGround(self)\n        end,\n    }\n", '90f7311f7496',
    "        --Reforged: a projectile shot down goes the game's own way; M28 only lets the launcher know first\n"
    "        OnKilled = function(self, instigator, type, overkillRatio)\n"
    "            local oLauncher = self:GetLauncher()\n"
    "            if oLauncher and not(IsDestroyed(oLauncher)) and oLauncher.OnMissileIntercepted then\n"
    "                oLauncher:OnMissileIntercepted(self:GetCurrentTargetPosition(), instigator, self:GetPosition(), self)\n"
    "            end\n"
    "            if M28OldProjectile.OnKilled then return M28OldProjectile.OnKilled(self, instigator, type, overkillRatio) end\n"
    "        end,\n"
    "    }\n")

# C9
change('C9', 'lua/AI/M28UnitInfo.lua',
       "    --Dont support unit restrictions for now\n    IsUnitRestricted = function(sUnitId)\n        return false\n    end\n",
       "    --Reforged: the units forbidden in the lobby, by lower case id (the table is made when the game starts, and only if there are any)\n"
       "    IsUnitRestricted = function(sUnitId)\n"
       "        local tRestricted = ScenarioInfo.M28Restricted\n"
       "        return (tRestricted and type(sUnitId) == 'string' and tRestricted[string.lower(sUnitId)]) and true or false\n"
       "    end\n")

# C14
F = 'lua/AI/Steam/SteamCompatibility.lua'
cut('C14', F, "        if M28Utilities.bSteamActive then\n            _G.repr = function(tTable)\n",
    "                    return GetVariableTypeOrValue(tTable, 0)\n                end\n            end\n        end\n", 'd4d679f6be76',
    "        --Reforged: the global repr stays the game's\n")
change('C14', F, "        if not(ScenarioInfo.Options.Share) then ScenarioInfo.Options.Share = 'None' end\n", "")
change('C14', 'lua/AI/LOUD/M28OtherLOUDCompatibility.lua',
       "        if M28Utilities.bLoudModActive or M28Utilities.bQuietModActive or M28Utilities.bSteamActive then\n            _G.repr",
       "        if M28Utilities.bLoudModActive or M28Utilities.bQuietModActive then --Reforged: on Steam the global repr stays the game's\n            _G.repr")

# C16
change('C16', 'lua/AI/M28Chat.lua',
       "    local SyncVoice = SimSyncUtils.SyncVoice\n"
       "    if not(iOptionalTeamArmyIndex) or (GetFocusArmy() > 0 and not(IsEnemy(GetFocusArmy(), iOptionalTeamArmyIndex))) then "
       "--Thanks to Jip for explaining this is how to get an audio message to only play for particular players\n"
       "        --WARNING: Only affect UI here; any code affecting the SIM will cause a desync (per Jip)\n"
       "        SyncVoice({Cue = sCue, Bank = sBank})\n"
       "    end\n",
       "    --Reforged: the same row on every PC; the interface leaves out what is for another team\n"
       "    Compat.SyncVoice({Cue = sCue, Bank = sBank, Army = iOptionalTeamArmyIndex})\n")

# C17
F = 'lua/AI/M28Building.lua'
change('C17', F, "            local teleport = import('/lua/shared/teleport.lua')\n",
       "            local teleport = DiskGetFileInfo('/lua/shared/teleport.lua') and import('/lua/shared/teleport.lua') --Reforged: this game has no such file\n")

# C19
F = 'lua/AI/M28Overseer.lua'
change('C19', F, "version..') if you come across M28AI issues with these settings/mods let maudlin27 know via Discord'", "version..')'")
cut('C19', F, "    if M28Utilities.bSteamActive then\n        local bUsingForNormal = false\n",
    "    elseif M28Utilities.bLoudModActive or M28Utilities.bQuietModActive then\n", '841caf28f304',
    "    if M28Utilities.bLoudModActive or M28Utilities.bQuietModActive then\n")
cut('C19', F, "function ConsiderSteamMessageIfNoM28()\n", "\nend\n\n", '27978ba4dab1')

# C20
F = 'lua/AI/M28Chat.lua'
change('C20', F, "tiM28VoiceTauntByType = {} --[x]",
       "--Reforged: the simulation holds the same text on every PC, whatever its language. A line of the game's stays its tag (the interface puts in the\n"
       "--words); with text behind the tag, as in a unit's blueprint, it is that text\n"
       "function LOC(sText)\n"
       "    if type(sText) == 'string' and string.sub(sText, 1, 5) == '<LOC ' then\n"
       "        local iTagEnd = string.find(sText, '>', 1, true)\n"
       "        if iTagEnd and iTagEnd < string.len(sText) then return string.sub(sText, iTagEnd + 1) end\n"
       "    end\n"
       "    return sText\n"
       "end\n\n"
       "tiM28VoiceTauntByType = {} --[x]")
change('C20', 'lua/AI/M28Events.lua', ", LOC('<LOC ", ", M28Chat.LOC('<LOC ", 5)
change('C20', 'lua/AI/M28Engineer.lua', "..LOC((oUnitToRepair", "..M28Chat.LOC((oUnitToRepair")
PATTERNS.append(('C20', F, 1, r"LOC\('<LOC X06_T01_680_010>[^\n]*?'\.\.sEnemyUEFNickname\.\.'\.'\)", "LOC('<LOC X06_T01_680_010>')"))

# P1: chat and voice
change('P1', F, "local SUtils\nif file_exists('/lua/AI/sorianutilities.lua') then SUtils = import('/lua/AI/sorianutilities.lua')\n"
       "else SUtils = import('/mods/M28AI/lua/AI/Steam/sorianutilities.lua')\nend\nlocal SimSyncUtils\n"
       "if file_exists('/lua/simsyncutils.lua') then SimSyncUtils = import('/lua/simsyncutils.lua')\n"
       "else SimSyncUtils = import('/mods/M28AI/lua/AI/LOUD/M28SimSyncUtils.lua')\nend\n",
       "local Compat = " + COMPAT + " --Reforged: chat and voice\n")
# (by the army's number, not its nickname: here two armies may have the same name)
change('P1', F, "SUtils.AISendChat('all', aiBrain.Nickname, '/'..sTauntChatCode)", "Compat.SendAIChat('all', aiBrain:GetArmyIndex(), '/'..sTauntChatCode)", 2)
change('P1', F, "SUtils.AISendChat('all', aiBrain.Nickname, sMessage)", "Compat.SendAIChat('all', aiBrain:GetArmyIndex(), sMessage)", 2)
change('P1', F, "SUtils.AISendChat('allies', aiBrain.Nickname, sMessage)", "Compat.SendAIChat('allies', aiBrain:GetArmyIndex(), sMessage)")
change('P1', F, "SUtils.AISendChat(oOptionalOnlyBrainToSendTo:GetArmyIndex(), aiBrain.Nickname, sMessage)",
       "Compat.SendAIChat(oOptionalOnlyBrainToSendTo:GetArmyIndex(), aiBrain:GetArmyIndex(), sMessage)")

# P1: tables, rounding, memory figures, sorted loops
F = 'lua/AI/M28Utilities.lua'
cut('P1', F, "--******************************************************************************************************\n--** Copyright applying to the function",
    "--Note that the LICENSE covers the copyright more generally for this file (outside of the above functions)\n"
    "--******************************************************************************************************\n", 'e8f2bfd6b0b1',
    "local Compat = " + COMPAT + " --Reforged: small helpers in the place of FAF's\n")
cut('P1', F, "            --Add in functionality from FAF:\n", "                return math.floor(num*idp+.5)/idp\n            end\n", 'fde79ecc9dc9',
    "            Compat.Install() --Reforged: table.unhash, math.round and debug.allocatedrsize, which this game lacks\n")
cut('P1', F, "function spairs(t, order)\n", "\nend\n\n", '1ff7c54566bb')
change('P1', F, "return spairs(tTableToSort", "return Compat.SortedPairs(tTableToSort", 4)
F = 'lua/AI/Steam/markerutilities.lua'
cut('P1', F, "--StringSplit:\n", "---- ==========================================================================================\nlocal M28Utilities", 'c8d78e3f836d', "local M28Utilities")
cut('P1', F, "function StringSplit(str, sep)\n", "\nend\n", 'f53343feac6b')
change('P1', F, "in StringSplit(marker.adjacentTo", "in " + COMPAT + ".Split(marker.adjacentTo")

# P1: a unit's named number
STAT = ("        UpdateStat = function(self, key, value)\n",
        "                --LOG('Finished setstat, key='..key..'; value='..value..'; self.UnitId='..(self.UnitId or 'nil'))\n            end\n        end,\n")
cut('P1', 'hook/lua/sim/Unit.lua', *STAT, 'e1b364c215ca')
cut('P1', 'hook/lua/seraphimunits.lua', *STAT, 'fb4fa48f3d90')
F = 'lua/AI/M28Events.lua'
change('P1', F, "oConstruction:UpdateStat(", COMPAT + ".SetStat(oConstruction, ")
change('P1', F, "oUnit:UpdateStat(", COMPAT + ".SetStat(oUnit, ", 8)

# P2
F = 'lua/AI/M28Micro.lua'
cut('P2', F, "    --based on CalcBallisticAcceleration\n", "    elseif not(projectile) then\n", '5444d0cc58ea',
    "    --Reforged: the part for a given projectile is gone, nothing here calls this with one\n    if not(projectile) then\n")

# P3
F = 'lua/AI/M28Overseer.lua'
cut('P3', F, "function RevealCiviliansToAI(aiBrain)\n", "\nend\n\n", '8e593db3c5a3')
change('P3', F, "    --ForkThread(RevealCiviliansToAI, aiBrain)\n", "")

# P4
cut('P4', 'hook/lua/sim/Unit.lua', "--Hooks not used:\n", None, '2006b5ec914d')
cut('P4', 'lua/AI/M28Chat.lua', "                --AddIntelCategoryTaunt = function(self, diagData,",
    "                    --TriggerFile.CreateArmyIntelTrigger(callback, lookingBrain, 'LOSNow', false, true, category, true, targetBrain)\n", '9302b1417c98')
PATTERNS.append(('P4', F, 1, r'(ScenarioFramework\.Dialogue\(OpStrings\.A01_M07_116, false, true\)) --[^\n]*', r'\1'))

# P5
F = 'lua/AI/M28Chat.lua'
cut('P5', F, "--List of potential voice messages\n", None, '6ace4287f73a')
PATTERNS.append(('P5', F, 10, r'(\[M28UnitInfo\.refFaction\w+\] = \{[\d, ]+\},?) --[^\n]*', r'\1'))
LOC_PATTERN = r"""(['"])(<LOC [^>\n]+>)((?:\\.|(?!\1)[^\\\n])+)\1"""

# P6
change('P6', 'lua/AI/M28Profiler.lua', "            ['M28Brain'] = import('/mods/M28AI/lua/AI/M28Brain.lua'),\n", "")
cut('P6', 'lua/AI/LOUD/M28OtherLOUDCompatibility.lua', "        --fix the scenarioinfo values from custom game options",
    "                    break\n                end\n            end\n        end\n", '7affc74ca05f',
    "        --Reforged: LOUD's list of options is left out; this function is for LOUD only and never runs here\n")
for size in ('06', '20', '22', '24', '26'):
    change('P6', 'units/MAI28%s/mai28%s_unit.bp' % (size, size),
           "-- Thanks to Balthazar who provided the lod0.scm blank file to provide a lower memory size way of doing this\n",
           "-- (Reforged: the empty model is our own)\n")

# P8: the text of a colour, for drawing only
change('P8', 'lua/AI/LOUD/M28NavUtils.lua', "import('/mods/M28AI/lua/AI/LOUD/M28SharedColor.lua') --import(\"/lua/shared/color.lua\")\n",
       COLOUR + " --Reforged: our own\n")
F = 'lua/AI/M28Utilities.lua'
change('P8', F, "    local FAFColour\n    if FileIsValid('/lua/shared/color.lua') then\n        FAFColour = import('/lua/shared/color.lua')\n    else\n"
       "        FAFColour = import('/mods/M28AI/lua/AI/LOUD/M28SharedColor.lua')\n    end\n",
       "    local Colour = " + COLOUR + " --Reforged: our own\n")
change('P8', F, "= FAFColour.ColorRGB(", "= Colour.ColorRGB(")

MOD_INFO = '''-- M28AI by maudlin27, version %d, changed for Reforged (CHANGES.md). Licence: LICENSE; others' work in it: CREDITS.md.
-- Not switched on by hand: the engine adds it to a game in which an army plays one of M28's AI keys.
name = "M28AI"
uid = "7b0d2c54-1f7e-4c1b-9a35-m28reforged332"
version = %d
copyright = "CC BY-NC-SA 4.0. M28AI by maudlin27, changed for Reforged; parts by others: CREDITS.md"
description = "M28AI by maudlin27, changed to run in Reforged. It is part of a game as soon as an army is played by one of the M28 AIs."
author = "maudlin27"
url = "https://github.com/maudlin27/M28AI"
selectable = false
enabled = true
exclusive = false
ui_only = false
requires = { }
requiresNames = { }
conflicts = { }
before = { }
after = { }
''' % (VERSION, VERSION)

CREDITS = '''# Credits

**M28AI by maudlin27**, version %d (commit %s): https://github.com/maudlin27/M28AI
Licence: Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International (CC BY-NC-SA 4.0),
https://creativecommons.org/licenses/by-nc-sa/4.0/ ; the full text is in `LICENSE`.

This is a changed copy, made to run in Reforged. What was changed and left out: `CHANGES.md`. The changed copy is under the same licence:
free to share and to change with credit, not for commercial use, under the same terms. It is not under Reforged's own MIT licence.
maudlin27 has no part in Reforged and does not vouch for this copy.

Our own files in this folder (`reforged/` and the empty models `units/*/*_lod0.scm`) are MIT, as Reforged is.

## Others whose work is in it

- Willem "Jip" Wijnia: the navigation mesh (`lua/AI/LOUD/M28Nav*.lua`, `M28SharedNavGenerator.lua`) and the markers
  (`lua/AI/Steam/markerutilities.lua`, `lua/AI/Steam/MarkerUtilities/`), MIT, below. maudlin27 also thanks them for the idea of, and
  example code for, giving the land near mass points to zones.

## Thanked in M28AI's files for advice

Azraeel, Balthazar, Hdt80bro, Jip, Mitch (Stack Overflow), Relent0r, Softles, Sprouto. Some small functions are marked there as written by ChatGPT.

## The MIT licence of the navigation mesh and the markers

Copyright (c) 2022, 2023 Willem 'Jip' Wijnia

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"),
to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense,
and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
DEALINGS IN THE SOFTWARE.
''' % (VERSION, COMMIT)

# E1: the navigation mesh by the engine
F = 'lua/AI/LOUD/M28NavGenerator.lua'
change('E1', F, "    GenerateCompressionGrids(CompressionTreeSize, compressionThreshold, mapHasWater)\n",
       "    --Reforged: the engine makes the same grids and graphs (nothing comes back where it does not)\n"
       "    local Native = rawget(_G, 'Remastered')\n"
       "    local cells, trees, labels\n"
       "    if Native and Native.M28NavGrids then\n"
       "        cells, trees, labels = Native.M28NavGrids(NavGrids, NavTrees, NavLeaves, NavLabels, NavLayerData, CompressedLabelTree,\n"
       "            CompressionTreeSize, compressionThreshold, mapHasWater, CellIdentifier, TreeIdentifier, LabelIdentifier, WARN)\n"
       "    end\n"
       "    if cells then\n"
       "        CellIdentifier, TreeIdentifier, LabelIdentifier = cells, trees, labels\n"
       "    else\n"
       "        GenerateCompressionGrids(CompressionTreeSize, compressionThreshold, mapHasWater)\n"
       "    end\n")
change('E1', F, "    GenerateGraphs(mapHasWater)\n    local infoMessage", "    if not cells then GenerateGraphs(mapHasWater) end --Reforged\n    local infoMessage")
change('E1', F, "    ComputeTreeInformation(mapHasWater)\n    local infoMessage",
       "    --Reforged: and the same tree information\n"
       "    local sections\n"
       "    if Native and Native.M28NavSections then\n"
       "        sections = Native.M28NavSections(NavGrids, NavLeaves, NavSections, SectionIdentifier, mapHasWater, table.unhash)\n"
       "    end\n"
       "    if sections then SectionIdentifier = sections else ComputeTreeInformation(mapHasWater) end\n"
       "    local infoMessage")

F = 'lua/AI/LOUD/M28NavUtils.lua'
change('E1', F, "    return GetTerrainLabelXZ(layer, position[1], position[3])\nend\n",
       "    return GetTerrainLabelXZ(layer, position[1], position[3])\nend\n"
       "\n--Reforged: the engine's own way to the same answers, where it has one\n"
       "if rawget(_G, 'Remastered') and Remastered.M28Labels then\n"
       "    GetTerrainLabelXZ, GetTerrainLabel, GetLabel = Remastered.M28Labels(NavGenerator, GetTerrainLabelXZ, GetTerrainLabel, GetLabel)\n"
       "end\n")


class Stop(Exception):
    pass


def checksum(text):
    return hashlib.sha256(text.encode('utf-8')).hexdigest()[:12]


def is_left_out(path):
    return any(path.startswith(p) if p.endswith('/') else path == p for p, _ in LEFT_OUT) or path.startswith('.git/')


def read_clean(source):
    files = {}
    for folder, folders, names in os.walk(source):
        folders.sort()
        if folder == source and '.git' in folders:
            folders.remove('.git')
        for name in sorted(names):
            path = os.path.relpath(os.path.join(folder, name), source).replace('\\', '/')
            with open(os.path.join(folder, name), 'rb') as f:
                files[path] = f.read()
    if 'mod_info.lua' not in files:
        raise Stop('no mod_info.lua in ' + source)
    found = re.search(rb'^version\s*=\s*(\d+)', files['mod_info.lua'], re.M)
    if not found or int(found[1]) != VERSION:
        print('note: written for version %d, this copy says %s' % (VERSION, found and found[1].decode()))
    return files


def make(source, learn=False):
    """The whole folder as {path: bytes}, without what is ours. `learn` prints checksums and counts instead of stopping at a wrong one."""
    clean = read_clean(source)
    problems, used = [], {n: set() for n, _ in NOTES}
    for path, _ in LEFT_OUT:
        if path != '.git' and not any(is_left_out(p) and p.startswith(path) for p in clean):
            problems.append('left out but not there: ' + path)
    texts, raw = {}, {}
    for path, data in clean.items():
        if is_left_out(path) or path.endswith('.scm'):
            continue
        if path.endswith(('.lua', '.bp')):
            text = data.decode('utf-8')
            texts[path] = text.replace('\r\n', '\n')
        else:
            raw[path] = data

    def wrong(message):
        problems.append(message)

    for number, file, first, last, expected, new in CUTS:
        text = texts.get(file, '')
        if text.count(first) != 1:
            wrong('%s %s: %d times instead of once: %r' % (number, file, text.count(first), first[:70]))
            continue
        a = text.index(first)
        b = len(text) if last is None else text.find(last, a)
        if b < 0:
            wrong('%s %s: the end is missing: %r' % (number, file, last[:70]))
            continue
        b += len(last or '')
        found = checksum(text[a:b])
        if found != expected:
            wrong('%s %s: the passage %r is another one (%d lines, checksum %s)' % (number, file, first.strip()[:50], text[a:b].count('\n'), found))
        texts[file] = text[:a] + new + text[b:]
        used[number].add(file)
    for number, file, count, old, new in CHANGES:
        found = texts.get(file, '').count(old)
        if found != count:
            wrong('%s %s: %d times instead of %d: %r' % (number, file, found, count, old[:90]))
        texts[file] = texts.get(file, '').replace(old, new)
        used[number].add(file)
    for number, file, count, pattern, new in PATTERNS:
        texts[file], found = re.subn(pattern, new, texts.get(file, ''))
        if found != count:
            wrong('%s %s: %d times instead of %d: %s' % (number, file, found, count, pattern))
        used[number].add(file)
    locs = paths = 0
    for file in texts:
        texts[file], n = re.subn(LOC_PATTERN, r'\1\2\1', texts[file])
        locs += n
        if n:
            used['P5'].add(file)
        n = texts[file].count(OLD)
        paths += n
        texts[file] = texts[file].replace(OLD, NEW)
        if n:
            used['C1'].add(file)
        if re.search(r'/mods/m28ai/', texts[file], re.I):
            wrong('C1 %s: a path in another spelling' % file)
    if locs != LOC_TEXTS:
        wrong('P5: %d texts behind a tag instead of %d' % (locs, LOC_TEXTS))
    if paths != PATHS:
        wrong('C1: %d paths instead of %d' % (paths, PATHS))
    texts['mod_info.lua'] = MOD_INFO
    used['P7'].add('mod_info.lua')

    for path, _ in LEFT_OUT:  # nothing may still ask for a file that is not there
        name = path.rstrip('/').lower()
        if name.endswith('/ui') or '/' not in name:
            continue
        for file, text in texts.items():
            for line, words in enumerate(text.split('\n'), 1):
                if '/mods/m28ai-reforged/' + name in words.lower():
                    wrong('%s:%d still asks for %s' % (file, line, path))
    kept = {p.lower() for p in list(texts) + list(raw)}
    for file, text in texts.items():
        for path in re.findall(re.escape(NEW) + r"([\w./-]+?\.\w+)", text):
            if path.lower() not in kept and not path.startswith(OURS):
                wrong('%s asks for %s, which is not there' % (file, path))
    if problems:
        print('\n'.join(problems))
        if not learn:
            raise Stop('%d problems: nothing written' % len(problems))

    lines = ['# What was changed in M28AI for Reforged', '',
             'M28AI version %d by maudlin27 (commit %s), CC BY-NC-SA 4.0. Changed %s so that it runs in Reforged; how it thinks, its numbers and its strategy are not touched.'
             % (VERSION, COMMIT, DATE),
             'This list and the folder are both made by `tools/m28_import.py`, where every change stands word for word. In the files our changes are marked `Reforged:`.',
             '', '## Changed', '']
    for number, note in NOTES:
        files = sorted(used[number])
        if not files:
            raise Stop('nothing done for ' + number)
        where = '%d files' % len(files) if len(files) > 5 else ', '.join('`%s`' % f for f in files)
        lines.append('- **%s** %s (%s)' % (number, note, where))
    lines += ['', '## Left out', ''] + ['- `%s`: %s' % (p, why) for p, why in LEFT_OUT if p != '.git'] + ['', '## Replaced', '']
    lines += ['- `%s`: %s' % (p, why) for p, why in REPLACED]
    lines += ['', '## Added', '', '- `reforged/`: our own small helpers and the list of M28\'s options with their types, for the engine',
              '- `CREDITS.md`, `CHANGES.md`', '']
    made = {p: t.replace('\n', '\r\n').encode('utf-8') for p, t in texts.items()}
    made.update(raw)
    made['CREDITS.md'] = CREDITS.encode('utf-8')
    made['CHANGES.md'] = '\n'.join(lines).encode('utf-8')
    return made


def present():
    files = {}
    for folder, _, names in os.walk(TARGET):
        for name in names:
            path = os.path.relpath(os.path.join(folder, name), TARGET).replace('\\', '/')
            if path.startswith(OURS) or path.endswith('.scm'):
                continue
            with open(os.path.join(folder, name), 'rb') as f:
                files[path] = f.read()
    return files


def files_of(folder):
    """{path: checksum}; a text's line ends do not count (a checkout may change them)."""
    out = {}
    for at, _, names in os.walk(folder):
        for name in names:
            path = os.path.join(at, name)
            with open(path, 'rb') as f:
                data = f.read()
            if not name.endswith('.scm'):
                data = data.replace(b'\r\n', b'\n')
            out[os.path.relpath(path, folder).replace('\\', '/')] = hashlib.sha256(data).hexdigest()
    return out


def write_list():
    with open(LIST, 'w', encoding='utf-8', newline='\n') as f:
        f.write('# The files of mods/M28AI-Reforged and their SHA-256 (line ends as LF). Written by tools/m28_import.py --list, looked up by --verify.\n')
        f.writelines('%s  %s\n' % (s, p) for p, s in sorted(files_of(TARGET).items()))


def verify(folder):
    """What is wrong with a copy of the folder, as lines; none: it is the listed one."""
    with open(LIST, encoding='utf-8') as f:
        want = {l[66:].rstrip('\n'): l[:64] for l in f if not l.startswith('#')}
    have = files_of(folder)
    return (['not a file of ours: ' + p for p in sorted(set(have) - set(want))] + ['missing: ' + p for p in sorted(set(want) - set(have))]
            + ['changed: ' + p for p in sorted(set(want) & set(have)) if want[p] != have[p]])


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('source', nargs='?')
    parser.add_argument('--check', action='store_true')
    parser.add_argument('--list', action='store_true')
    parser.add_argument('--verify', metavar='FOLDER')
    args = parser.parse_args()
    if args.list:
        write_list()
        return 0
    if args.verify:
        wrong = verify(args.verify)
        print('\n'.join(wrong) or 'the folder holds exactly the listed files')
        return 1 if wrong else 0
    if not args.source:
        parser.error('a clean copy of M28AI is needed')
    try:
        made = make(args.source)
    except Stop as stop:
        print(stop)
        return 1
    there = present()
    if args.check:
        wrong = sorted(p for p in set(made) | set(there) if made.get(p) != there.get(p))
        print('\n'.join('differs: ' + p for p in wrong) or 'the folder is exactly what this makes (%d files)' % len(made))
        unlisted = verify(TARGET)
        print('\n'.join('m28_files.txt: ' + l for l in unlisted) or 'and what m28_files.txt lists')
        return 1 if wrong or unlisted else 0
    for path in set(there) - set(made):
        os.remove(os.path.join(TARGET, path))
    for path, data in made.items():
        full = os.path.join(TARGET, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, 'wb') as f:
            f.write(data)
    write_list()
    print('%d files written to %s' % (len(made), TARGET))
    return 0


if __name__ == '__main__':
    sys.exit(main())
