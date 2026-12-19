-- Lint for the client's Lua 5.1; embedded libraries are linted by their own authors.
-- `globals` lists the only globals the addon sets; add each game global it reads to `read_globals`.
std = "lua51"
exclude_files = { "Libs/JigBoltgripToolkit", "Libs/AceLocale-3.0", "Libs/LibStub", ".claude" }
globals = { "OmniadjustorDB", "OmniadjustorCharDB", "SlashCmdList", "SLASH_BOLTGRIP1", "BINDING_HEADER_JIGBOLTGRIPTOOLKIT" }
max_line_length = false
ignore = { "21./self", "212" }
read_globals = {
	"ALT_KEY_TEXT", "C_Spell", "CTRL_KEY_TEXT", "GameTooltip", "GAMEPAD_MODIFIER_TOGGLE", "IsAltKeyDown", "IsControlKeyDown",
	"C_AddOns", "C_Container", "C_Item", "C_SkillInfo", "C_SpellBook", "bit", "ClearOverrideBindings",
	"ContainerFrameUtil_EnumerateContainerFrames", "ContainerFrameUtil_GetItemButtonAndContainer",
	"CreateFrame", "debugprofilestop", "Enum", "EventRegistry", "EventUtil", "GetBindingKey",
	"GetBuildInfo", "hooksecurefunc", "InCombatLockdown", "ContainerFrameCombinedBags", "ContainerFrameContainer",
	"DISABLED_FONT_COLOR", "ITEM_QUALITY_COLORS", "LibStub", "RAID_CLASS_COLORS", "RegisterStateDriver", "ROLL_DISENCHANT", "RunNextFrame", "SetOverrideBindingClick",
	"SETTINGS_KEYBINDINGS_LABEL", "SmartNavigation", "tostringall", "UIParent", "UnitClassBase", "UnitLevel", "wipe",
}
files["tests"] = { std = "+busted" }
