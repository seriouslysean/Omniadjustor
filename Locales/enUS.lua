-- GPL-3.0 with additional terms under section 7: README.md, "License".

-- English, the default and fallback (toolkit docs/standards.md, "Translations"). Each key is the English
-- text; translations go in their own Locales file. Working-build lines stay English and are not here.
local addonName = ...
local L = LibStub("AceLocale-3.0"):NewLocale(addonName, "enUS", true)

L["Use on Selected Item"] = true
L["Show Usable Items"] = true
L["Disenchant Epics"] = true
L["Lets your use key disenchant epic items."] = true
L["An epic in an item set also needs Disenchant Item Sets."] = true
L["Disenchant Item Sets"] = true
L["Lets your use key disenchant pieces of item sets."] = true
L["An epic in an item set also needs Disenchant Epics."] = true
L["Bag Takeover"] = true
-- The keys' names are the client's own (CTRL_KEY_TEXT, ALT_KEY_TEXT), the same on every platform.
L["Press %s and %s together to start and end the takeover, instead of holding %s."] = true
L["Show your keys and the selected item's action"] = true
L["clicks and whirs"] = true
L["Servo-balancers tuned! Marking usable items while the bags are open!"] = true
L["Servo-balancers calibrated! Using the selected item while the bags are open!"] = true
