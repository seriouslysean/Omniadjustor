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
		"Bags open: " .. tostring(ns.BagsOpen()) .. ", marks on: " .. tostring(ns.MarksOn())
			.. ", takeover on: " .. tostring(ns.TakeoverOn()) .. ", press to toggle: " .. tostring(ns.charDB.takeoverToggle),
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
	UNIT_SPELLCAST_SUCCEEDED = function(unit, _, spellID)
		if unit == "player" then
			toolkit:Trace(ns.module, "spell cast", "spell_id", spellID)
		end
	end,
}

-- What a player's log answers: what the use key chose and why, and whether the keys reached this module. No watched
-- event is listed: each fires far more often than the keys, and the game's error text can hold a name.
ns.module.testerKeep = { press = true, ["marks toggled"] = true, ["marks off"] = true, ["pad keys"] = true }

function ns.module.state()
	local function Bound(binding)
		return GetBindingKey(binding) or "none"
	end
	local pairsList = { "use_key", Bound(ns.BINDING), "marks_key", Bound(ns.MARKS_BINDING),
		"controller_style", toolkit.IsGamepadUI() and true or false,
		"allow_epics", ns.charDB.allowEpics, "allow_item_sets", ns.charDB.allowItemSets,
		"takeover_toggle", ns.charDB.takeoverToggle }
	for _, key in ipairs({ "disenchant", "pickLock", "comprehend" }) do
		table.insert(pairsList, "knows_" .. key:lower())
		table.insert(pairsList, ns.KnownSpell(ns.ACTIONS[key].value) and true or false)
	end
	return unpack(pairsList)
end

-- Test Marks gives every item with no action a stand-in from its item class, in the real action's color, so the marks,
-- the takeover and where a click lands can be checked on any character. A stand-in casts nothing; its press is logged.
local STAND_INS = {
	[Enum.ItemClass.Weapon] = "disenchant",
	[Enum.ItemClass.Armor] = "disenchant",
	[Enum.ItemClass.Miscellaneous] = "pickLock",
	[Enum.ItemClass.Consumable] = "comprehend",
	[Enum.ItemClass.Recipe] = "comprehend",
}
local standIns = {}
for class, key in pairs(STAND_INS) do
	standIns[class] = { key = "test_" .. key, test = true, color = ns.ACTIONS[key].color }
end

local function TestAction(bag, slot, reason)
	local info = C_Container.GetContainerItemInfo(bag, slot)
	if not info or info.isLocked or C_Container.GetContainerItemEquipmentSetInfo(bag, slot) then
		return nil, reason
	end
	local class = select(6, C_Item.GetItemInfoInstant(info.itemID))
	if class == Enum.ItemClass.Questitem then
		return ns.GREYED, "test marks, quest item"
	end
	return standIns[class], standIns[class] and "test marks" or reason
end

local function TestMarks(on)
	ns.TestAction = on and TestAction or nil
	toolkit:Trace(ns.module, "test marks", "on", on)
	ns.RefreshItems()
end

if not toolkit.IsTester(ns.module) then
	ns.testMarksSection = { heading = "Working Build", place = "working", rows = {
		{ kind = "checkbox", key = "testMarks", label = "Test Marks", default = false, onChange = TestMarks,
			tooltip = "Mark every item with no action in a stand-in action's color. A click casts nothing." },
	} }
end

-- Started by Core.lua at login, after the options.
function ns.StartWorkingLog()
	toolkit:StartLog(ns.module, ns.db, handlers)
	if ns.charDB.testMarks then
		ns.TestAction = TestAction
	end
end
--@end-debug@
