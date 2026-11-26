-- Troubleshooting commands. Shipped in every build and listed in the chat help, not on the settings page.
local addonName, ns = ...
local L = ns.L

local toolkit = ns.toolkit

--@debug@
-- A checkout turns on the toolkit's working-build helpers: Lua error popups and a line naming any
-- action the game blocks (toolkit docs/standards.md, "Working build helpers"). Stripped from releases.
toolkit:EnableWorkingBuild()
--@end-debug@

-- The values that decide what the keys do, in a copyable window.
local function Status()
	local function Keys(binding)
		local keys = { GetBindingKey(binding) }
		return #keys > 0 and table.concat(keys, ", ") or "not bound"
	end
	local bag, slot = ns.TargetSlot()
	local action = bag and ns.ActionFor(bag, slot)
	local lines = {
		addonName .. " " .. (C_AddOns.GetAddOnMetadata(addonName, "Version") or "?"),
		"Client: " .. table.concat({ GetBuildInfo() }, " ", 1, 4),
		"Use key: " .. Keys(ns.BINDING) .. ", marks key: " .. Keys(ns.MARKS_BINDING),
		"Controller style: " .. tostring(InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()),
		"Bags open: " .. tostring(ns.BagsOpen()) .. ", marks on: " .. tostring(ns.MarksOn()),
		("Selected item: bag %s slot %s, action %s"):format(tostring(bag), tostring(slot),
			tostring(action and (action.key .. " " .. tostring(action.value)))),
	}
	for key, known in pairs(ns.ACTIONS) do
		table.insert(lines, ("%s spell %d known: %s"):format(key, known.value, tostring(IsPlayerSpell(known.value))))
	end
	toolkit:ShowText(addonName .. " status: select all, then copy", table.concat(lines, "\n"))
end

ns.commands = ns.commands or {}
table.insert(ns.commands, { action = "status", description = L["Show your keys and the selected item's action"],
	troubleshooting = true, run = Status })

--@debug@
-- The toolkit's working-build log: each press and marks change is traced, with blocked actions and
-- error lines from the game beside them. Stripped from releases.
local device = { addon = addonName, title = addonName, command = addonName:lower() }
local handlers = {
	UI_ERROR_MESSAGE = function(id, message)
		toolkit:Log(device, ("error %s: %s"):format(tostring(id), tostring(message)))
	end,
	UNIT_SPELLCAST_SUCCEEDED = function(unit, _, spellID)
		if unit == "player" then
			toolkit:Log(device, "cast " .. tostring(spellID))
		end
	end,
}

-- Started by Settings.lua once the saved data is ready.
function ns.StartWorkingLog()
	toolkit:StartLog(device, ns.db, handlers)
end
--@end-debug@
