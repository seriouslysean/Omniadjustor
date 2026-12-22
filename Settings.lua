local addonName, ns = ...
local L = ns.L

-- Player commands. Troubleshooting.lua adds its own. One table drives the chat help and the
-- Commands rows. The kit adds the options entry.
ns.commands = ns.commands or {}

-- Saved data upgrades, one function per step, in order (toolkit docs/rules.md, "Saved data").
local SCHEMA = 0
local MIGRATIONS = {}

-- Per character, and off. A wrong press destroys the item.
local CHARACTER_DEFAULTS = { allowEpics = false, allowItemSets = false, takeoverToggle = false }

EventUtil.ContinueOnAddOnLoaded(addonName, function()
	ns.db, ns.charDB = ns.toolkit:LoadSaved(ns.module, addonName .. "DB", { schema = SCHEMA, migrations = MIGRATIONS,
		defaults = {}, character = addonName .. "CharDB", characterDefaults = CHARACTER_DEFAULTS })
	-- Listed at load, so the toolkit's Once-Only Lines reset clears it before the takeover ever starts.
	ns.toolkit:RememberOnce(ns.module, ns.db, "takeoverTold")
end)

-- An epic in an item set needs both checkboxes, so each names the other.
local BOTH_NEEDED = L["\"%s\" must also be enabled for epic items that are part of a set."]

-- Called at login, once the client has read Bindings.xml.
function ns.InitSettings()
	local toolkit = ns.toolkit
	local module = toolkit:RegisterModule(addonName)
	toolkit:BuildOptions(module, ns.charDB, {
		{ heading = ROLL_DISENCHANT, place = "features", rows = {
			{ kind = "checkbox", key = "allowEpics", label = L["Disenchant Epics"], default = CHARACTER_DEFAULTS.allowEpics,
				tooltip = L["Allows you to disenchant epic items."],
				note = BOTH_NEEDED:format(L["Disenchant Item Sets"]), onChange = ns.RefreshItems },
			{ kind = "checkbox", key = "allowItemSets", label = L["Disenchant Item Sets"],
				default = CHARACTER_DEFAULTS.allowItemSets,
				tooltip = L["Allows you to disenchant items that are part of a set."],
				note = BOTH_NEEDED:format(L["Disenchant Epics"]), onChange = ns.RefreshItems },
		} },
		-- Blizzard's own words and default for the same choice on its HUD Modifier (Gamepad.lua). Hold unless checked.
		{ heading = L["Usable Items"], place = "features", rows = {
			{ kind = "checkbox", key = "takeoverToggle", label = GAMEPAD_MODIFIER_TOGGLE, default = CHARACTER_DEFAULTS.takeoverToggle,
				tooltip = L["Press %s and %s together to show or hide usable items, instead of holding %s."]:format(CTRL_KEY_TEXT, ALT_KEY_TEXT, ALT_KEY_TEXT) },
			-- A key binding row shows no tooltip or note. The binding's name says what the key does.
			{ kind = "keybinding", binding = ns.MARKS_BINDING },
			{ kind = "keybinding", binding = ns.BINDING },
		} },
		ns.testMarksSection, -- Troubleshooting.lua, a working build only
	})
	toolkit:RegisterCommands(module, ns.commands)
	toolkit:FinishModule(module)
end

-- What a player's log says about their setup, again when it changes (toolkit docs/rules.md, "What a report needs").
function ns.module.state()
	local function Bound(binding)
		return GetBindingKey(binding) or "none"
	end
	local pairsList = { "use_key", Bound(ns.BINDING), "marks_key", Bound(ns.MARKS_BINDING),
		"controller_style", ns.toolkit.IsGamepadUI() and true or false,
		"allow_epics", ns.charDB.allowEpics, "allow_item_sets", ns.charDB.allowItemSets,
		"takeover_toggle", ns.charDB.takeoverToggle }
	for _, key in ipairs(ns.ACTION_KEYS) do
		table.insert(pairsList, "knows_" .. key:lower())
		table.insert(pairsList, ns.KnownSpell(ns.ACTIONS[key].value) and true or false)
	end
	return unpack(pairsList)
end
