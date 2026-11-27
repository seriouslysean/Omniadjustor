local addonName, ns = ...
local L = ns.L

-- Player commands; Troubleshooting.lua adds diagnostics. One table drives the chat help and the
-- Commands rows; the kit adds the options entry.
ns.commands = ns.commands or {}

-- Saved data upgrades, one function per step, in order (toolkit docs/standards.md, "Data").
local SCHEMA = 0
local MIGRATIONS = {}

EventUtil.ContinueOnAddOnLoaded(addonName, function()
	ns.db = ns.toolkit:LoadSaved(ns.module, addonName .. "DB", { schema = SCHEMA, migrations = MIGRATIONS, defaults = {} })
end)

-- Called at login, once the client has read Bindings.xml.
function ns.InitSettings()
	local toolkit = ns.toolkit
	local module = toolkit:RegisterModule(addonName)
	toolkit:BuildOptions(module, ns.db, {
		{ heading = SETTINGS_KEYBINDINGS_LABEL, place = "blizzard", rows = {
			{ kind = "keybinding", binding = ns.MARKS_BINDING,
				note = L["With your bags open, marks every item you can disenchant, unlock or read."] },
			{ kind = "keybinding", binding = ns.BINDING,
				note = L["Uses the marked item you have selected or are pointing at."] },
		} },
	})
	toolkit:RegisterCommands(module, ns.commands)
	toolkit:FinishModule(module)
end
