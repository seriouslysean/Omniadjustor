-- Development commands and probes. Only a checkout or a test copy loads this file (Omniadjustor.toc).
local addonName, ns = ...

local toolkit = ns.toolkit

-- The values that decide what the keys do, in a copyable window.
local function Status()
	local function Keys(binding)
		local keys = { GetBindingKey(binding) }
		return #keys > 0 and table.concat(keys, ", ") or "not bound"
	end
	local bag, slot = ns.TargetSlot()
	local action, reason
	ns.ForgetPlayer()
	if bag then action, reason = ns.ActionFor(bag, slot) end
	local lines = {
		addonName .. " " .. (C_AddOns.GetAddOnMetadata(addonName, "Version") or "?"),
		"Client: " .. table.concat({ GetBuildInfo() }, " ", 1, 4),
		"Use key: " .. Keys(ns.BINDING) .. ", marks key: " .. Keys(ns.MARKS_BINDING),
		"Controller style: " .. tostring(toolkit.IsGamepadUI()),
		"Bags open: " .. tostring(ns.BagsOpen()) .. ", marks on: " .. tostring(ns.MarksOn())
			.. ", takeover on: " .. tostring(ns.TakeoverOn()) .. ", press to toggle: " .. tostring(ns.options.takeoverToggle),
		("Selected item: bag %s slot %s, action %s"):format(tostring(bag), tostring(slot),
			action and (action.key .. " " .. tostring(action.value or reason)) or tostring(reason)),
	}
	for _, key in ipairs(ns.ACTION_KEYS) do
		local value = ns.ACTIONS[key].value
		table.insert(lines, ("%s spell %d known: %s"):format(key, value, tostring(ns.KnownSpell(value))))
	end
	toolkit:ShowText(addonName .. " status: select all, then copy", table.concat(lines, "\n"))
end

table.insert(ns.commands, { action = "status", description = "Show your keys and the selected item's action",
	troubleshooting = true, run = Status })

-- What the game did with a press of ours. Core.lua starts these with the log. Any other cast or error is not ours to log.
-- question game error: what the game answered to a press that cast nothing
-- question glow: whether a glow the player can't see has no size, or a loop that stopped or shows nothing
-- question spell cast: whether a press cast its spell
-- question loot closed: whether the bags kept the controller after loot, have it now, and need our help for it
-- question cast light: whether the item being worked on is lit halfway through its cast
-- question next item: where the cursor went once an item was done
-- Long enough for a press's cast to end, in seconds. The first cast after a press ends the wait.
local PRESS_WAIT = 10
local pressedAt
function ns.WatchPress()
	pressedAt = GetTime()
end

local function AfterPress()
	return pressedAt ~= nil and GetTime() - pressedAt <= PRESS_WAIT
end

ns.workingEvents = {
	UI_ERROR_MESSAGE = function(id, message)
		if AfterPress() then
			ns.module.log.working("game error", "id", id, "message", message)
		end
	end,
	UNIT_SPELLCAST_SUCCEEDED = function(unit, _, spellID)
		if unit == "player" and AfterPress() then
			pressedAt = nil
			ns.module.log.working("spell cast", "spell_id", spellID)
		end
	end,
}

-- Halfway through a cast the light is easiest to see. From the second cast on, the marks left and the cursor's move to the
-- next item show too.
local ShowCast, lit = ns.ShowCast, false
function ns.ShowCast(itemButton)
	local cast, again = ShowCast(itemButton), lit
	lit = true
	local _, _, _, starts, ends = UnitCastingInfo("player")
	if not ends then
		return cast
	end
	C_Timer.After((ends - starts) / 2000, function()
		if cast.running then
			ns.module.log.working("cast light", "visible", cast:IsVisible(), "again", again)
		end
	end)
	return cast
end

-- The moments the open test steps are about. The toolkit takes a screenshot of each, once a session.
toolkit:PictureWhen(ns.module, {
	{ "om-next", "cast light", again = true },
	{ "om-next-lost", "loot closed", focus_now = false },
	{ "om-rings", "glow", visible = true, test = true },
	{ "om-icon", "glow", icon = true },
})

-- Test Marks gives every item with no action a stand-in from its item class, with the real action's color, icon and
-- tooltip line, so the marks, the takeover and where a click lands can be checked on any character. A stand-in casts
-- nothing. Its press is logged.
local STAND_INS = {
	[Enum.ItemClass.Weapon] = "disenchant",
	[Enum.ItemClass.Armor] = "disenchant",
	[Enum.ItemClass.Miscellaneous] = "pickLock",
	[Enum.ItemClass.Consumable] = "comprehend",
	[Enum.ItemClass.Recipe] = "comprehend",
}
local standIns = {}
for class, key in pairs(STAND_INS) do
	standIns[class] = { key = "test_" .. key, test = true, value = ns.ACTIONS[key].value, color = ns.ACTIONS[key].color }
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
	ns.module.log.working("test marks", "on", on)
	ns.RefreshItems()
end

ns.testMarksSection = { heading = "Working Build", place = "working", rows = {
	{ kind = "checkbox", key = "testMarks", label = "Test Marks", default = false, onChange = TestMarks,
		tooltip = "Mark every item with no action in a stand-in action's color. A click casts nothing." },
} }

-- Test Marks left on keeps its marks through a reload.
function ns.StartTestMarks()
	if ns.options.testMarks then
		ns.TestAction = TestAction
	end
end
