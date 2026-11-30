-- GPL-3.0 with additional terms under section 7: README.md, "License".

-- Two keys for the bags: one shows every item a profession or class spell can act on, the other acts
-- on the selected item. Acting is a secure button pressed by the player's key, set up before each press.
local addonName, ns = ...
-- The libraries, looked up once: LibStub names each by its major version.
ns.toolkit = LibStub("JigBoltgripToolkit-1.0")
ns.L = LibStub("AceLocale-3.0"):GetLocale(addonName)
local L = ns.L
local toolkit = ns.toolkit

--@debug@
-- Where the gamepad binding state first turns tainted: checked at each of this module's entry points, since a
-- blocked action names only the code that read the state, never the code that wrote it (docs/client-notes.md).
-- A tester build ships this block too, and walking the gamepad tables on every cursor move is the working build's cost.
ns.tester = toolkit.IsTester({ addon = addonName })
local taintSeen = {}
function ns.CheckTaint(where)
	if ns.tester then return end
	local new, first, addon = 0, nil, nil
	for _, line in ipairs(toolkit:ScanTaint()) do
		if not taintSeen[line] then
			taintSeen[line] = true
			new = new + 1
			if not first then first, addon = line:match("path=(%S+) addon=(%S+)") end
		end
	end
	-- Before the module exists there is no log to write to: fields tainted by then only count as seen.
	if new > 0 and ns.module then
		toolkit:Trace(ns.module, "taint seen", "where", where, "new_fields", new, "first", first, "addon", addon)
	end
end
ns.CheckTaint("before_module_code")
--@end-debug@

-- The addon's color in the toolkit family is a RAID_CLASS_COLORS key the other modules don't use. The working
-- build's version line names it "omni": the title's one capital alone ("o") reads as nothing.
ns.module = toolkit:NewModule(addonName, "PALADIN")
ns.module.short = "omni"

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

-- The bag slot the player means: the gamepad cursor's item, else the item under the mouse.
function ns.TargetSlot()
	local button = toolkit.IsGamepadUI() and SmartNavigation and SmartNavigation:GetCurrentButton() or ns.hovered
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
button:SetScript("PreClick", function(self, _, down)
	if InCombatLockdown() then
		return
	end
	Clear(self)
	local bag, slot = ns.TargetSlot()
	local action, reason
	-- The use key acts only on what the marks show, so a stray press never casts on an unmarked item.
	if not ns.MarksOn() then
		reason = "marks off"
	elseif bag then
		action, reason = ns.ActionFor(bag, slot)
	else
		reason = "no bag item selected or hovered"
	end
	-- One press runs this twice, down and up, and only one of them acts (SecureActionButton_OnClick).
	toolkit:Trace(ns.module, "press", "down", down, "bag", bag, "slot", slot, "action", action and action.key,
		"value", action and action.value, "reason", reason)
	if not action or action.greyed then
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

-- Overrides belong to this frame, so clearing them never touches another addon's. A fight can start with
-- the bags open, and then only restricted code can drop the stick keys: the state driver does it as combat
-- starts, and PLAYER_REGEN_ENABLED puts them back.
local owner = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
owner:SetAttribute("_onstate-fight", [[
	if newstate == "combat" then
		self:ClearBindings()
	end
]])
RegisterStateDriver(owner, "fight", "[combat]combat;peace")

local function ApplyBindings()
	--@debug@
	ns.CheckTaint("stick_keys_start")
	--@end-debug@
	if InCombatLockdown() then
		return
	end
	ClearOverrideBindings(owner)
	if not (toolkit.IsGamepadUI() and ns.BagsOpen()) then
		toolkit:Trace(ns.module, "stick keys off", "reason", toolkit.IsGamepadUI() and "bags_closed" or "not_controller_style")
		--@debug@
		ns.CheckTaint("stick_keys_off")
		--@end-debug@
		return
	end
	local act, marks = not GetBindingKey(ns.BINDING), not GetBindingKey(ns.MARKS_BINDING)
	-- Each borrowed stick press is told once, the first time it is taken (toolkit standards, "Game settings").
	if marks then
		SetOverrideBindingClick(owner, true, ns.DEFAULT_MARKS_KEY, ns.MARKS_BUTTON_NAME)
		toolkit:SayOnce(ns.module, ns.db, "marksStickTold", ns.voice.marksStick)
	end
	if act then
		SetOverrideBindingClick(owner, true, ns.DEFAULT_ACT_KEY, ns.BUTTON_NAME)
		toolkit:SayOnce(ns.module, ns.db, "actStickTold", ns.voice.actStick)
	end
	-- A stick is false where the player bound a key of their own.
	toolkit:Trace(ns.module, "stick keys on", "use_stick", act, "marks_stick", marks)
	--@debug@
	ns.CheckTaint("stick_keys_on")
	--@end-debug@
end
ns.ApplyBindings = ApplyBindings

function ns.ActKey()
	return GetBindingKey(ns.BINDING) or (toolkit.IsGamepadUI() and ns.DEFAULT_ACT_KEY) or nil
end

-- Our own overrides fire UPDATE_BINDINGS too: reapply only when the player's keys changed.
local boundKeys
local function BindingsChanged()
	local keys = table.concat({ tostringall(GetBindingKey(ns.BINDING)) }, " ") .. "|"
		.. table.concat({ tostringall(GetBindingKey(ns.MARKS_BINDING)) }, " ")
	--@debug@
	ns.CheckTaint("bindings_changed")
	--@end-debug@
	if keys ~= boundKeys then
		boundKeys = keys
		ApplyBindings()
	end
end

-- A frame later, once the opened or closed bag has settled into IsAnyBagOpen.
local function Later()
	RunNextFrame(ApplyBindings)
end

local events
events = toolkit:EventFrame(ns.module, {
	PLAYER_LOGIN = function()
		ns.InitSettings()
		-- The log (Troubleshooting.lua); nil where the debug blocks are stripped.
		if ns.StartWorkingLog then ns.StartWorkingLog() end
		ns.InitMarks()
		EventRegistry:RegisterCallback("ContainerFrame.OpenBag", Later, events)
		EventRegistry:RegisterCallback("ContainerFrame.CloseBag", Later, events)
		ApplyBindings()
		--@debug@
		ns.CheckTaint("login_done")
		--@end-debug@
	end,
	-- Leaving combat: Clear and the bindings may have been skipped, and the bags may have changed.
	PLAYER_REGEN_ENABLED = function()
		Clear(button)
		ApplyBindings()
	end,
	UPDATE_BINDINGS = BindingsChanged,
	INPUT_DEVICE_INTERFACE_TRANSITION = ApplyBindings,
})
--@debug@
ns.CheckTaint("core_loaded")
--@end-debug@
