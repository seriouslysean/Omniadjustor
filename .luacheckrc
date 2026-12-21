-- Lint for the client's Lua 5.1; embedded libraries are linted by their own authors.
-- `globals` lists the only globals the addon sets; add each game global it reads to `read_globals`.
std = "lua51"
exclude_files = { "Libs/JigBoltgripToolkit", "Libs/AceLocale-3.0", "Libs/LibStub", ".claude" }
globals = { "OmniadjustorDB", "OmniadjustorCharDB", "SlashCmdList", "SLASH_BOLTGRIP1", "BINDING_HEADER_JIGBOLTGRIPTOOLKIT" }
max_line_length = false
ignore = { "21./self", "212" }
read_globals = {
	"ALT_KEY_TEXT", "C_Spell", "CTRL_KEY_TEXT", "GameTooltip", "GAMEPAD_FACE_BOTTOM", "GAMEPAD_FACE_LEFT", "GAMEPAD_FACE_TOP",
	"GAMEPAD_MODIFIER_TOGGLE", "GAMEPAD_STICK_RIGHT_PRESS", "GameTooltip_AddColoredLine", "CreateSimpleTextureMarkup",
	"TooltipDataProcessor", "C_CVar", "hooksecurefunc", "IsAltKeyDown", "IsControlKeyDown",
	"C_AddOns", "C_Container", "C_Item", "C_SkillInfo", "C_SpellBook", "bit", "ClearOverrideBindings",
	"GamepadBagBar", "KEYRING_CONTAINER", "NUM_TOTAL_BAG_FRAMES",
	"CreateFrame", "debugprofilestop", "Enum", "EventRegistry", "EventUtil", "GetBindingKey",
	"GetBuildInfo", "InCombatLockdown", "ContainerFrameCombinedBags", "ContainerFrameContainer",
	"DISABLED_FONT_COLOR", "ITEM_QUALITY_COLORS", "LibStub", "RAID_CLASS_COLORS", "RegisterStateDriver", "ROLL_DISENCHANT", "RunNextFrame", "SetOverrideBindingClick", "SpellIsTargeting",
	"SETTINGS_KEYBINDINGS_LABEL", "SmartNavigation", "UIParent", "UnitClassBase", "UnitLevel", "wipe",
}
files["tests"] = { std = "+busted" }
