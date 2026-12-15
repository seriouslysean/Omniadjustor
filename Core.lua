-- GPL-3.0 with additional terms under section 7: README.md, "License".

-- Two keys for the bags: one shows every item a profession or class spell can act on, the other acts
-- on the selected item. Acting is a secure button pressed by the player's key, set up before each press.
local addonName, ns = ...
-- The toolkit is already on ns: its Work.lua loads first. The locale is looked up once.
ns.L = LibStub("AceLocale-3.0"):GetLocale(addonName)
local L = ns.L
local toolkit = ns.toolkit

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
local function Prepare(self, bag, slot, down, via)
	if InCombatLockdown() then
		return
	end
	Clear(self)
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
	toolkit:Trace(ns.module, "press", "via", via, "down", down, "bag", bag, "slot", slot, "action", action and action.key,
		"value", action and action.value, "reason", reason)
	if not action or action.greyed then
		return
	end
	self:SetAttribute("type", action.type)
	self:SetAttribute(action.type, action.value)
	self:SetAttribute("target-bag", bag)
	self:SetAttribute("target-slot", slot)
end

local function PostClick(self)
	if not InCombatLockdown() then
		Clear(self)
	end
end

button:SetScript("PreClick", function(self, _, down)
	local bag, slot = ns.TargetSlot()
	Prepare(self, bag, slot, down, "key")
end)
button:SetScript("PostClick", PostClick)

-- Holding Alt over a marked item makes a click act on it, the way bag addons commonly work, with no key to bind.
-- A click on Blizzard's item button cannot cast for us, so a secure button of ours lies over the marked item while
-- Alt is held; it never covers an unmarked item, so every other click stays Blizzard's. Out of combat only: the
-- state driver below hides it as a fight starts.
local clicker = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
clicker:RegisterForClicks("LeftButtonUp")
clicker:Hide()
ns.clicker = clicker
local altHeld = false

clicker:SetScript("PreClick", function(self, _, down)
	Prepare(self, self.bag, self.slot, down, "alt click")
end)
clicker:SetScript("PostClick", PostClick)
-- Covering the item takes its tooltip away, so the clicker shows the same one.
clicker:SetScript("OnEnter", function(self)
	if self.bag then
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetBagItem(self.bag, self.slot)
		GameTooltip:Show()
	end
end)
clicker:SetScript("OnLeave", function(self)
	GameTooltip:Hide()
	-- Leaving ours is leaving the item: Blizzard's button never heard the mouse go.
	if ns.hovered and ns.hovered == self.itemButton then
		ns.hovered = nil
		ns.SelectionChanged()
	end
	if not InCombatLockdown() then
		self:Hide()
		self.bag, self.slot, self.itemButton = nil, nil, nil
	end
end)

-- Over the item under the mouse while Alt is held, if that item is marked and not greyed; hidden otherwise.
function ns.PlaceClicker(itemButton)
	if InCombatLockdown() then
		return
	end
	local action = altHeld and ns.MarksOn() and itemButton and itemButton:IsVisible()
		and ns.ActionFor(itemButton:GetBagID(), itemButton:GetID())
	if not action or action.greyed then
		clicker:Hide()
		clicker.bag, clicker.slot, clicker.itemButton = nil, nil, nil
		return
	end
	clicker.bag, clicker.slot, clicker.itemButton = itemButton:GetBagID(), itemButton:GetID(), itemButton
	clicker:SetFrameStrata(itemButton:GetFrameStrata())
	clicker:SetFrameLevel(itemButton:GetFrameLevel() + 10)
	clicker:ClearAllPoints()
	clicker:SetAllPoints(itemButton)
	clicker:Show()
end

-- The item the clicker lies over, so leaving Blizzard's button for ours does not count as leaving the item.
function ns.ClickerOver(itemButton)
	return clicker:IsShown() and clicker.itemButton == itemButton
end

-- Alt pressed or released: the marks follow it while the bags are open, on keyboard and mouse, out of combat. Marks the
-- player turned on with the marks key stay on when Alt is released.
local function AltChanged()
	local down = IsAltKeyDown() and true or false
	if down == altHeld then
		return
	end
	altHeld = down
	if down and (InCombatLockdown() or toolkit.IsGamepadUI() or not ns.BagsOpen()) then
		altHeld = false
		return
	end
	toolkit:Trace(ns.module, "alt marks", "held", altHeld)
	ns.HoldMarks(altHeld)
	ns.PlaceClicker(altHeld and ns.hovered or nil)
end
ns.AltChanged = AltChanged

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
owner:SetFrameRef("clicker", clicker)
owner:SetAttribute("_onstate-fight", [[
	if newstate == "combat" then
		self:ClearBindings()
		self:GetFrameRef("clicker"):Hide()
	end
]])
RegisterStateDriver(owner, "fight", "[combat]combat;peace")

local function ApplyBindings()
	if InCombatLockdown() then
		return
	end
	ClearOverrideBindings(owner)
	if not (toolkit.IsGamepadUI() and ns.BagsOpen()) then
		toolkit:Trace(ns.module, "stick keys off", "reason", toolkit.IsGamepadUI() and "bags_closed" or "not_controller_style")
		return
	end
	-- A keyboard key bound at a computer is in the same saved set, and leaves the controller without one: only pad keys count.
	local act = #toolkit.KeysHere(GetBindingKey(ns.BINDING)) == 0
	local marks = #toolkit.KeysHere(GetBindingKey(ns.MARKS_BINDING)) == 0
	-- Each borrowed stick press is told once, the first time it is taken (toolkit standards, "Game settings").
	if marks then
		SetOverrideBindingClick(owner, true, ns.DEFAULT_MARKS_KEY, ns.MARKS_BUTTON_NAME)
		toolkit:SayOnce(ns.module, ns.db, "marksStickTold", ns.voice.marksStick)
	end
	if act then
		SetOverrideBindingClick(owner, true, ns.DEFAULT_ACT_KEY, ns.BUTTON_NAME)
		toolkit:SayOnce(ns.module, ns.db, "actStickTold", ns.voice.actStick)
	end
	-- A stick is false where the player bound a pad key of their own.
	toolkit:Trace(ns.module, "stick keys on", "use_stick", act, "marks_stick", marks)
end

-- Our own overrides fire UPDATE_BINDINGS too: reapply only when the player's keys changed.
local boundKeys
local function BindingsChanged()
	local keys = table.concat({ tostringall(GetBindingKey(ns.BINDING)) }, " ") .. "|"
		.. table.concat({ tostringall(GetBindingKey(ns.MARKS_BINDING)) }, " ")
	if keys ~= boundKeys then
		boundKeys = keys
		ApplyBindings()
	end
end

-- A frame later, once the opened or closed bag has settled into IsAnyBagOpen. Closing the bags ends an Alt hold.
local function Later()
	RunNextFrame(function()
		ApplyBindings()
		if not ns.BagsOpen() and altHeld then
			altHeld = false
			ns.HoldMarks(false)
			ns.PlaceClicker(nil)
		end
	end)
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
	end,
	-- Leaving combat: Clear and the bindings may have been skipped, and the bags may have changed.
	PLAYER_REGEN_ENABLED = function()
		Clear(button)
		Clear(clicker)
		ApplyBindings()
	end,
	-- A fight ends any Alt hold; Alt is read again at the next press or release.
	PLAYER_REGEN_DISABLED = function()
		if altHeld then
			altHeld = false
			ns.HoldMarks(false)
		end
	end,
	MODIFIER_STATE_CHANGED = function(_, key)
		if key == "LALT" or key == "RALT" then
			AltChanged()
		end
	end,
	UPDATE_BINDINGS = BindingsChanged,
	INPUT_DEVICE_INTERFACE_TRANSITION = ApplyBindings,
})
