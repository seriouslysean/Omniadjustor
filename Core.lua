-- Two keys for the bags: one shows every item a profession or class spell can act on, the other acts
-- on the selected item. Acting is a secure button pressed by the player's key, set up before each press.
local addonName, ns = ...
-- The libraries, looked up once: LibStub names each by its major version.
ns.toolkit = LibStub("JigBoltgripToolkit-1.0")
ns.L = LibStub("AceLocale-3.0"):GetLocale(addonName)
local L = ns.L

ns.BUTTON_NAME = addonName .. "Button"
ns.MARKS_BUTTON_NAME = addonName .. "MarksButton"
ns.BINDING = "CLICK " .. ns.BUTTON_NAME .. ":LeftButton"
ns.MARKS_BINDING = "CLICK " .. ns.MARKS_BUTTON_NAME .. ":LeftButton"
_G["BINDING_NAME_" .. ns.BINDING] = L["Use on Selected Item"]
_G["BINDING_NAME_" .. ns.MARKS_BINDING] = L["Show Usable Items"]

-- With no keys of their own, controller players get the two stick presses while the bags are open: the
-- gamepad bags leave both unbound (Blizzard ContainerFrame.lua, ContainerFrameCombinedBagsMixin:SetupGamepad).
ns.DEFAULT_ACT_KEY = "PADRSTICK"
ns.DEFAULT_MARKS_KEY = "PADLSTICK"

local function GamepadStyle()
	return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() or false
end

-- The bag slot the player means: the gamepad cursor's item, else the item under the mouse.
function ns.TargetSlot()
	local button = GamepadStyle() and SmartNavigation and SmartNavigation:GetCurrentButton() or ns.hovered
	-- The gamepad cursor also lands on bag bar buttons, which have GetBagID but no slot: only a button the
	-- bags themselves hold for that bag and slot counts.
	if button and button.GetBagID and button:IsVisible() then
		local bag, slot = button:GetBagID(), button:GetID()
		if ContainerFrameUtil_GetItemButtonAndContainer(bag, slot) == button then
			return bag, slot, button
		end
	end
end

-- "AnyDown", "AnyUp" follows the player's Cast on Key Down setting, as Tackletron's button does.
local button = CreateFrame("Button", ns.BUTTON_NAME, UIParent, "SecureActionButtonTemplate")
button:RegisterForClicks("AnyDown", "AnyUp")
ns.button = button

local function Clear(self)
	for _, attribute in ipairs({ "type", "spell", "item", "target-bag", "target-slot" }) do
		self:SetAttribute(attribute, nil)
	end
end

-- Insecure code may set a secure button's attributes out of combat, so PreClick picks the action and
-- PostClick clears it: a later press never reuses an old target. In combat nothing is set.
button:SetScript("PreClick", function(self)
	if InCombatLockdown() then
		return
	end
	Clear(self)
	local bag, slot = ns.TargetSlot()
	local action, reason
	if bag then
		action, reason = ns.ActionFor(bag, slot)
	else
		reason = "no bag item selected or hovered"
	end
	ns.Trace(("press: bag %s slot %s: %s"):format(tostring(bag), tostring(slot),
		action and (action.key .. " " .. tostring(action.value)) or reason))
	if not action then
		return
	end
	self:SetAttribute("type", action.type)
	self:SetAttribute(action.type, action.value)
	self:SetAttribute("target-bag", bag)
	self:SetAttribute("target-slot", slot)
end)
button:SetScript("PostClick", function(self)
	if not InCombatLockdown() then
		Clear(self)
	end
end)

-- The marks key needs no secure action: showing marks is plain UI.
local marksButton = CreateFrame("Button", ns.MARKS_BUTTON_NAME, UIParent)
marksButton:RegisterForClicks("AnyDown")
marksButton:SetScript("OnClick", function()
	ns.ToggleMarks()
end)

-- Overrides belong to this frame, so clearing them never touches another addon's.
local owner = CreateFrame("Frame")

local function ApplyBindings()
	if InCombatLockdown() then
		return
	end
	ClearOverrideBindings(owner)
	if not (GamepadStyle() and ns.BagsOpen()) then
		ns.Trace("stick keys off: " .. (GamepadStyle() and "bags closed" or "not controller style"))
		return
	end
	local act, marks = not GetBindingKey(ns.BINDING), not GetBindingKey(ns.MARKS_BINDING)
	if act then
		SetOverrideBindingClick(owner, true, ns.DEFAULT_ACT_KEY, ns.BUTTON_NAME)
	end
	if marks then
		SetOverrideBindingClick(owner, true, ns.DEFAULT_MARKS_KEY, ns.MARKS_BUTTON_NAME)
	end
	ns.Trace(("stick keys on: use %s, marks %s (off where the player bound a key)"):format(tostring(act),
		tostring(marks)))
end
ns.ApplyBindings = ApplyBindings

-- A line in the working build's log while it is logging, nothing in a release (toolkit lib:Trace).
function ns.Trace(line)
	if ns.module then
		ns.toolkit:Trace(ns.module, line)
	end
end

function ns.ActKey()
	return GetBindingKey(ns.BINDING) or (GamepadStyle() and ns.DEFAULT_ACT_KEY) or nil
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("UPDATE_BINDINGS")
events:RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_LOGIN" then
		ns.InitSettings()
		-- The working build's log, defined only in a checkout (Troubleshooting.lua); nil in a release.
		if ns.StartWorkingLog then ns.StartWorkingLog() end
		--@debug@
		ns.toolkit:WatchEvents(ns.module, events)
		--@end-debug@
		ns.InitMarks()
		-- A frame later, once the opened or closed bag has settled into IsAnyBagOpen.
		local function Later()
			RunNextFrame(ApplyBindings)
		end
		EventRegistry:RegisterCallback("ContainerFrame.OpenBag", Later, events)
		EventRegistry:RegisterCallback("ContainerFrame.CloseBag", Later, events)
	elseif event == "PLAYER_REGEN_ENABLED" then
		-- Leaving combat: Clear and the bindings may have been skipped, and the bags may have changed.
		Clear(button)
	end
	-- Our own overrides fire UPDATE_BINDINGS too: reapply only when the player's keys changed.
	if event == "UPDATE_BINDINGS" then
		local keys = table.concat({ tostringall(GetBindingKey(ns.BINDING)) }, " ") .. "|"
			.. table.concat({ tostringall(GetBindingKey(ns.MARKS_BINDING)) }, " ")
		if keys == owner.keys then
			return
		end
		owner.keys = keys
	end
	ApplyBindings()
end)
