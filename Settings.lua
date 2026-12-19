-- GPL-3.0 with additional terms under section 7: README.md, "License".

local addonName, ns = ...
local L = ns.L

-- Player commands; Troubleshooting.lua adds diagnostics. One table drives the chat help and the
-- Commands rows; the kit adds the options entry.
ns.commands = ns.commands or {}

-- Saved data upgrades, one function per step, in order (toolkit docs/standards.md, "Data").
local SCHEMA = 0
local MIGRATIONS = {}

-- Per character, and off: a wrong press destroys the item.
local CHARACTER_DEFAULTS = { allowEpics = false, allowItemSets = false, takeoverToggle = false }

EventUtil.ContinueOnAddOnLoaded(addonName, function()
	ns.db, ns.charDB = ns.toolkit:LoadSaved(ns.module, addonName .. "DB", { schema = SCHEMA, migrations = MIGRATIONS,
		defaults = {}, character = addonName .. "CharDB", characterDefaults = CHARACTER_DEFAULTS })
	-- Listed at load, so the toolkit's Once-Only Lines reset clears them before a stick is ever borrowed.
	ns.toolkit:RememberOnce(ns.module, ns.db, "marksStickTold")
	ns.toolkit:RememberOnce(ns.module, ns.db, "actStickTold")
end)

-- Called at login, once the client has read Bindings.xml.
function ns.InitSettings()
	local toolkit = ns.toolkit
	local module = toolkit:RegisterModule(addonName)
	toolkit:BuildOptions(module, ns.charDB, {
		{ heading = ROLL_DISENCHANT, place = "features", rows = {
			{ kind = "checkbox", key = "allowEpics", label = L["Disenchant Epics"], default = CHARACTER_DEFAULTS.allowEpics,
				tooltip = L["Lets your use key disenchant epic items."],
				note = L["An epic in an item set also needs Disenchant Item Sets."], onChange = ns.RefreshItems },
			{ kind = "checkbox", key = "allowItemSets", label = L["Disenchant Item Sets"],
				default = CHARACTER_DEFAULTS.allowItemSets,
				tooltip = L["Lets your use key disenchant pieces of item sets."],
				note = L["An epic in an item set also needs Disenchant Epics."], onChange = ns.RefreshItems },
		} },
		-- Blizzard's own words and default for the same choice on its HUD Modifier (Gamepad.lua): hold unless checked.
		{ heading = L["Bag Takeover"], place = "features", rows = {
			{ kind = "checkbox", key = "takeoverToggle", label = GAMEPAD_MODIFIER_TOGGLE, default = CHARACTER_DEFAULTS.takeoverToggle,
				tooltip = L["Press %s and %s together to start and end the takeover, instead of holding %s."]:format(CTRL_KEY_TEXT, ALT_KEY_TEXT, ALT_KEY_TEXT) },
		} },
		{ heading = SETTINGS_KEYBINDINGS_LABEL, place = "blizzard", rows = {
			-- A key binding row shows no tooltip or note; the binding's name says what the key does.
			{ kind = "keybinding", binding = ns.MARKS_BINDING },
			{ kind = "keybinding", binding = ns.BINDING },
		} },
		ns.testMarksSection, -- Troubleshooting.lua, a working build only
	})
	toolkit:RegisterCommands(module, ns.commands)
	toolkit:FinishModule(module)
end
