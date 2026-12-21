-- English, the default and fallback (toolkit docs/standards.md, "Translations"). Each key is the English
-- text. Translations go in their own Locales file. Working-build lines stay English and are not here.
local addonName = ...
local L = LibStub("AceLocale-3.0"):NewLocale(addonName, "enUS", true)

L["Use on Selected Item"] = true
L["Toggle Usable Items"] = true
L["Disenchant Epics"] = true
L["Allows you to disenchant epic items."] = true
L["Disenchant Item Sets"] = true
L["Allows you to disenchant items that are part of a set."] = true
-- Each checkbox names the other.
L["\"%s\" must also be enabled for epic items that are part of a set."] = true
L["Usable Items"] = true
L["clicks and whirs"] = true
L["Servo-balancers tuned! Augmenting visual acuity of usable items!"] = true
-- The keys' names are the client's own (CTRL_KEY_TEXT, ALT_KEY_TEXT), the same on every platform.
L["Press %s and %s together to show or hide usable items, instead of holding %s."] = true
