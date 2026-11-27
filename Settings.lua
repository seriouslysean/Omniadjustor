local addonName, ns = ...
local L = ns.L

-- Player commands; Troubleshooting.lua adds diagnostics. One table drives the chat help and the
-- Commands rows.
ns.commands = ns.commands or {}
-- Settings.OpenToCategory taints the Gamepad UI (toolkit docs/standards.md, "Gamepad UI").
function ns.OpenOptions()
	ns.toolkit:OpenOptions(ns.module)
end
table.insert(ns.commands, 1, { action = "", description = L["Open the options"], run = ns.OpenOptions })

-- The addon's color in the toolkit family, a RAID_CLASS_COLORS key the other modules don't use.
local DEVICE_CLASS = "PALADIN"

-- Saved data upgrades, one function per step, in order (toolkit docs/standards.md, "Data").
local SCHEMA = 0
local MIGRATIONS = {}

EventUtil.ContinueOnAddOnLoaded(addonName, function()
	AutoOmniadjustorDB = AutoOmniadjustorDB or {}
	local db = AutoOmniadjustorDB
	for step = (db.schema or 0) + 1, SCHEMA do
		MIGRATIONS[step](db)
	end
	db.schema = SCHEMA
	ns.db = db
end)

-- Called at login, once the client has read Bindings.xml.
function ns.InitSettings()
	local toolkit = ns.toolkit
	local module = toolkit:RegisterModule(addonName, DEVICE_CLASS)
	ns.module = module
	module.build = ns.build
	-- The working build's version line names the module; the title's capitals alone ("ao") read as nothing.
	module.short = "omni"
	toolkit:BuildOptions(module, ns.db, {
		{ heading = SETTINGS_KEYBINDINGS_LABEL, place = "blizzard", rows = {
			{ kind = "keybinding", binding = ns.MARKS_BINDING,
				note = L["With your bags open, marks every item you can disenchant, unlock or read."] },
			{ kind = "keybinding", binding = ns.BINDING,
				note = L["Uses the marked item you have selected or are pointing at."] },
		} },
	})
	toolkit:RegisterCommands(module, addonName:lower(), ns.commands)
	toolkit:FinishModule(module)
end
