-- English, the default and fallback (toolkit docs/standards.md, "Translations"). Each key is the English
-- text; translations go in their own Locales file. Working-build lines stay English and are not here.
local addonName = ...
local L = LibStub("AceLocale-3.0"):NewLocale(addonName, "enUS", true)

L["Use on Selected Item"] = true
L["Show Usable Items"] = true
L["Open the options"] = true
L["With your bags open, marks every item you can disenchant, unlock or read."] = true
L["Uses the marked item you have selected or are pointing at."] = true
L["Show your keys and the selected item's action"] = true
