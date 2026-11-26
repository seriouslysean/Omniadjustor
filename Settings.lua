local addonName, ns = ...
local L = ns.L

-- Player commands; Troubleshooting.lua adds diagnostics. One table drives the chat help and the
-- Commands rows.
ns.commands = ns.commands or {}
function ns.OpenOptions()
	Settings.OpenToCategory(ns.module.category:GetID())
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
	-- Development builds only; nil in a release.
	if ns.StartWorkingLog then
		ns.StartWorkingLog()
	end
end)

-- Called at login, once the client has read Bindings.xml.
function ns.InitSettings()
	local toolkit = ns.toolkit
	local module = toolkit:RegisterModule(addonName, DEVICE_CLASS)
	ns.module = module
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
