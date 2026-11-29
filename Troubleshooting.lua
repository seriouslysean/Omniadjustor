-- GPL-3.0 with additional terms under section 7: README.md, "License".

-- Troubleshooting commands. Shipped in every build and listed in the chat help, not on the settings page.
local addonName, ns = ...
local L = ns.L

local toolkit = ns.toolkit

-- The values that decide what the keys do, in a copyable window.
local function Status()
	local function Keys(binding)
		local keys = { GetBindingKey(binding) }
		return #keys > 0 and table.concat(keys, ", ") or "not bound"
	end
	local bag, slot = ns.TargetSlot()
	local action, reason
	if bag then action, reason = ns.ActionFor(bag, slot) end
	local lines = {
		addonName .. " " .. (C_AddOns.GetAddOnMetadata(addonName, "Version") or "?"),
		"Client: " .. table.concat({ GetBuildInfo() }, " ", 1, 4),
		"Use key: " .. Keys(ns.BINDING) .. ", marks key: " .. Keys(ns.MARKS_BINDING),
		"Controller style: " .. tostring(toolkit.IsGamepadUI()),
		"Bags open: " .. tostring(ns.BagsOpen()) .. ", marks on: " .. tostring(ns.MarksOn()),
		("Selected item: bag %s slot %s, action %s"):format(tostring(bag), tostring(slot),
			action and (action.key .. " " .. tostring(action.value or reason)) or tostring(reason)),
	}
	for key, known in pairs(ns.ACTIONS) do
		table.insert(lines, ("%s spell %d known: %s"):format(key, known.value, tostring(ns.KnownSpell(known.value))))
	end
	toolkit:ShowText(addonName .. " status: select all, then copy", table.concat(lines, "\n"))
end

ns.commands = ns.commands or {}
table.insert(ns.commands, { action = "status", description = L["Show your keys and the selected item's action"],
	troubleshooting = true, run = Status })

--@debug@
-- The toolkit's working-build log: each press and marks change is traced, with blocked actions and
-- error lines from the game beside them. A tester build, which every release is, keeps only the lines in testerKeep.
local handlers = {
	UI_ERROR_MESSAGE = function(id, message)
		toolkit:Trace(ns.module, "game error", "id", id, "message", message)
	end,
	-- Checkpoints for ns.CheckTaint between this module's own entry points.
	GAME_PAD_ACTIVE_CHANGED = function() ns.CheckTaint("gamepad_active_changed") end,
	INPUT_DEVICE_INTERFACE_TRANSITION = function() ns.CheckTaint("interface_transition") end,
	PLAYER_ENTERING_WORLD = function() ns.CheckTaint("entering_world") end,
	UNIT_SPELLCAST_SUCCEEDED = function(unit, _, spellID)
		if unit == "player" then
			toolkit:Trace(ns.module, "spell cast", "spell_id", spellID)
		end
	end,
}

-- What a player's log answers: what the use key chose and why, and whether the keys reached this module. No watched
-- event is listed: each fires far more often than the keys, and the game's error text can hold a name.
ns.module.testerKeep = { press = true, ["marks toggled"] = true, ["marks off"] = true, ["stick keys on"] = true }

function ns.module.state()
	local function Bound(binding)
		return GetBindingKey(binding) or "none"
	end
	local pairsList = { "use_key", Bound(ns.BINDING), "marks_key", Bound(ns.MARKS_BINDING),
		"controller_style", toolkit.IsGamepadUI() and true or false,
		"allow_epics", ns.charDB.allowEpics, "allow_item_sets", ns.charDB.allowItemSets }
	for _, key in ipairs({ "disenchant", "pickLock", "comprehend" }) do
		table.insert(pairsList, "knows_" .. key:lower())
		table.insert(pairsList, ns.KnownSpell(ns.ACTIONS[key].value) and true or false)
	end
	return unpack(pairsList)
end

-- Started by Core.lua at login, after the options.
function ns.StartWorkingLog()
	toolkit:StartLog(ns.module, ns.db, handlers)
end
--@end-debug@
