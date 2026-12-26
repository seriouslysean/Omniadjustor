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
-- question loot settled: whether the bags still have the controller a second after the loot window closed
-- question cast light: whether the item being worked on is lit halfway through its cast
-- question next item: where the cursor went once an item was done, or why it did not go on
-- question box: whether the game marks a box that is still locked as one that opens
-- question cursor: how often the cursor moved around one press, to which slot, and what moved it
-- question focus trace: which code moved the controller's focus, and how long after a loot window closed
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
	{ "om-next-lost", "loot settled", in_bags = false },
	{ "om-rings", "glow", visible = true, test = true },
	{ "om-icon", "glow", icon = true },
	{ "om-open", "press", action = "open" },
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

-- In the takeover, each call that moves the controller's focus, with the files that led to it, nearest first. The time is
-- in milliseconds since the last loot window closed.
local STACK_LINES = 16
-- By then, in seconds, whatever takes the controller back from the bags has done so.
local SETTLED = 1
local lootClosedAt
-- Called from a hook. The stack starts past this function, the hook and what ran it.
local function Callers()
	local callers = {}
	for file, line in debugstack(4, STACK_LINES, 0):gmatch("([%w_]+)%.lua[^:]*:(%d+)") do
		callers[#callers + 1] = file .. ":" .. line
	end
	return table.concat(callers, "<")
end

local function Trace(owner, name)
	hooksecurefunc(owner, name, function(_, value)
		if not ns.TakeoverOn() then
			return
		end
		if type(value) == "table" then
			value = value.frame and value.frame:GetDebugName()
		end
		ns.module.log.working("focus trace", "call", name, "value", tostring(value),
			"ms", lootClosedAt and ("%.1f"):format(debugprofilestop() - lootClosedAt), "from", (Callers()))
	end)
end

-- In the takeover, one line for each button the cursor is put on. SmartNavigation's Navigate in the callers is the player's
-- own move. A cursor put away and shown again on its button writes none.
local cursorOn
local function TraceCursor()
	local now = SmartNavigation:GetCurrentButton()
	if not now or now == cursorOn or not ns.TakeoverOn() then
		return
	end
	cursorOn = now
	local bag, slot = ns.TargetSlot()
	ns.module.log.working("cursor", "bag", bag, "slot", slot, "in_bags", bag ~= nil, "from", (Callers()))
end

-- Each lockbox and each item the game marks as one that opens, once for each state it is seen in.
local boxes = {}
local LogBoxes = toolkit:Coalesce(ns.module, function()
	for bag = 0, NUM_BAG_SLOTS do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and (info.hasLoot or ns.LOCKBOXES[info.itemID]) then
				local locked = ns.StillLocked(bag, slot)
				local state = ("%d %s %s"):format(info.itemID, tostring(info.hasLoot), tostring(locked))
				if not boxes[state] then
					boxes[state] = true
					ns.module.log.working("box", "item", info.itemID, "lockbox", ns.LOCKBOXES[info.itemID] ~= nil, "opens", info.hasLoot,
						"locked", locked)
				end
			end
		end
	end
end, nil, "boxes")

function ns.StartTroubleshooting()
	EventRegistry:RegisterCallback("ContainerFrame.OpenBag", LogBoxes, boxes)
	-- Test Marks left on keeps its marks through a reload.
	if ns.options.testMarks then
		ns.TestAction = TestAction
	end
	hooksecurefunc(SmartNavigation, "SelectButton", TraceCursor)
	Trace(GamepadMode.FrameControlsManager, "SetUIFocusState")
	Trace(SmartNavigation, "SetActiveFrame")
	Trace(SmartNavigation, "HideCursor")
	Trace(SmartNavigation, "SuspendCursor")
	EventRegistry:RegisterCallback("LootFrame.Hide", function()
		lootClosedAt = debugprofilestop()
		if not ns.TakeoverOn() or not toolkit.IsGamepadUI() then
			return
		end
		C_Timer.After(SETTLED, function()
			-- Closed bags and the next loot window take the controller by right.
			if not ns.TakeoverOn() or LootFrame:IsShown() then
				return
			end
			local manager = GamepadMode.FrameControlsManager
			ns.module.log.working("loot settled", "in_bags", manager.isUIFocused and manager:GetActiveFrame() == ContainerFrameCombinedBags
				or false, "cursor", (SmartNavigation:IsShown()))
		end)
	end, ns)
end
