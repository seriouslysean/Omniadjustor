-- Two keys for the bags. One shows every item a profession or class spell can act on, the other acts
-- on the selected item. Acting is a secure button pressed by the player's key, set up before each press.
local addonName, ns = ...
-- The toolkit is already on ns. Its Work.lua loads first. The locale is looked up once.
ns.L = LibStub("AceLocale-3.0"):GetLocale(addonName)
local L = ns.L
local toolkit = ns.toolkit

-- The addon's color in the toolkit family is a RAID_CLASS_COLORS key. The working build's version line names
-- it "omni". The title's one capital alone ("o") reads as nothing.
ns.module = toolkit:NewModule(addonName, "PALADIN")
ns.module.short = "omni"

ns.BUTTON_NAME = addonName .. "Button"
ns.MARKS_BUTTON_NAME = addonName .. "MarksButton"
ns.BINDING = "CLICK " .. ns.BUTTON_NAME .. ":LeftButton"
ns.MARKS_BINDING = "CLICK " .. ns.MARKS_BUTTON_NAME .. ":LeftButton"
_G["BINDING_NAME_" .. ns.BINDING] = L["Use on Selected Item"]
_G["BINDING_NAME_" .. ns.MARKS_BINDING] = L["Toggle Usable Items"]

-- The controller takeover. A right stick press with the bags open starts or ends it, and A acts on the selected item while
-- it lasts. The gamepad bags bind neither stick press, and the right stick only scrolls lists (ContainerFrame.lua,
-- ContainerFrameCombinedBagsMixin:SetupGamepad; SmartNavigation.lua, rightStickScrollBindings).
-- X and Y give Use, Sell and More Actions on an item, and collapse and Manage Bag on a bag button. The takeover takes
-- them, so a dimmed slot answers no button.
-- The mouse button names the right stick, X and Y click the marks button with.
local TAKEOVER_CLICK, BLOCKED_CLICK = "Takeover", "Blocked"

-- Blizzard's own marks on a bag item button, the ones its gamepad footer reads (buttonContext). ContainerFrame.xml has
-- the first up to client 1.60.1, ItemButtonTemplate.xml the second from 1.60.2. Bag buttons, the bag bar's included, carry
-- BAG_CONTEXT.
local ITEM_CONTEXTS = { ButtonContext_ContainerFrameItemButton = true, ButtonContext_ItemButton = true }
local BAG_CONTEXT = "ButtonContext_OpenBagDropdownSettings"

-- The second is on bank and guild bank items too. Of the buttons with a mark above, only a bag's has IsExtended
-- (ContainerFrameItemButtonMixin). A forbidden button, as in the trade window, raises on any other method.
function ns.IsBagItem(button)
	return button and not button:IsForbidden() and ITEM_CONTEXTS[button.buttonContext] and button.IsExtended ~= nil or false
end

-- The bag slot the player means: the gamepad cursor's item, else the item under the mouse.
function ns.TargetSlot()
	local button = toolkit.IsGamepadUI() and SmartNavigation:GetCurrentButton() or ns.hovered
	if ns.IsBagItem(button) and button:IsVisible() then
		return button:GetBagID(), button:GetID(), button
	end
end

-- "AnyDown", "AnyUp" follows the player's Cast on Key Down setting, as Tackletron's button does.
local button = CreateFrame("Button", ns.BUTTON_NAME, UIParent, "SecureActionButtonTemplate")
button:RegisterForClicks("AnyDown", "AnyUp")
ns.button = button

local ACTION_ATTRIBUTES = { "type", "spell", "item", "target-bag", "target-slot" }
local function Clear(self)
	for _, attribute in ipairs(ACTION_ATTRIBUTES) do
		self:SetAttribute(attribute, nil)
	end
end

-- The item the last press acted on, until it is done.
local acted
-- The spell that press casts, until its cast ends. Any other cast is not ours to light up.
local castSpell
-- Per button, the item a press that acts on release began on, or false for none. The item itself, since another can come
-- into its slot while the key is held. Two keys can press one button, and the last press counts for both.
local began = {}
function ns.ItemAt(bag, slot)
	return C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(bag, slot))
end

-- Insecure code may set a secure button's attributes out of combat, so PreClick picks the action and
-- PostClick clears it. A later press never reuses an old target. In combat nothing is set.
local function Prepare(self, bag, slot, down, via)
	if InCombatLockdown() then
		-- Let go after the fight, a press begun in it acts on nothing, and neither does one from before it.
		began[self] = nil
		return
	end
	Clear(self)
	local action, reason
	-- The use key acts only on what the marks show, so a stray press never casts on an unmarked item.
	if not ns.MarksOn() then
		reason = "marks off"
	-- A sharpening stone, a poison or an enchant waits for an item. A Disenchant cast now could destroy the one it is for.
	-- The press cancels the wait instead. Our own spell can be left waiting on an item the game refused, and in the
	-- controller takeover no other button cancels it.
	elseif SpellIsTargeting() then
		reason = "a spell waits for its target"
		self:SetAttribute("type", "stop")
	-- A button pressed over and over is pressed through the cast too. A second cast would go to the item the first one uses.
	elseif UnitCastingInfo("player") then
		reason = "a cast is running"
	-- The cursor rests on a used item until its loot window opens. A second press would cast on an item that is gone.
	elseif acted and acted.looting and bag == acted.bag and slot == acted.slot then
		reason = "its loot is on the way"
	elseif bag then
		-- Read live, never from the marks. The item may have changed since.
		ns.ForgetPlayer()
		action, reason = ns.ActionFor(bag, slot)
	else
		reason = "no bag item selected or hovered"
	end
	-- One press runs this twice, down and up, and only one of them acts (SecureActionButton_OnClick). That one is logged.
	local acts = down == SecureActionButton_ShouldUseOnKeyDown(self)
	-- A press that acts on release acts only on the item it began on, and only if it could act then. The cursor can go on to
	-- the next item in between, and a grey item's data can come.
	if down and not acts then
		began[self] = action and not action.greyed and ns.ItemAt(bag, slot) or false
	elseif acts and not down then
		if action and (not began[self] or began[self] ~= ns.ItemAt(bag, slot)) then
			action, reason = nil, "the press did not begin on this item"
		end
		began[self] = nil
	end
	if acts then
		ns.module.log.beta("press", "via", via, "bag", bag, "slot", slot, "action", action and action.key,
			"value", action and action.value, "as_marked", action and ns.LastMarked(bag, slot) == action, "reason", reason)
	end
	if not action or action.greyed or action.test then
		return
	end
	if acts and action == ns.ACTIONS.disenchant then
		ns.TriedDisenchant(C_Container.GetContainerItemID(bag, slot))
	end
	if acts then
		local info = C_Container.GetContainerItemInfo(bag, slot)
		acted = { bag = bag, slot = slot, itemID = info.itemID, key = action.key, action = action,
			itemButton = self.itemButton or select(3, ns.TargetSlot()) }
		castSpell = action.type == "spell" and action.value or action.itemID and select(2, C_Item.GetItemSpell(action.value)) or nil
	end
	-- Troubleshooting.lua, which no player's build loads.
	if acts and ns.WatchPress then
		ns.WatchPress()
	end
	self:SetAttribute("type", action.type)
	-- The slot itself is used, never the item by name, which could be another stack (SecureTemplates.lua, SecureCmdItemParse).
	if action == ns.ACTIONS.open then
		self:SetAttribute("item", bag .. " " .. slot)
		return
	end
	self:SetAttribute(action.type, action.value)
	self:SetAttribute("target-bag", bag)
	self:SetAttribute("target-slot", slot)
end

local function PostClick(self)
	if not InCombatLockdown() then
		Clear(self)
	end
end

local SetTakeover, ApplyBindings, OnPortrait

-- A vendor opens the bags for selling, so the bags are another module's then and the takeover stays out.
local vendorOpen = false
-- Closed on Buyback, the vendor window took the controller's cursor off the bag items with every bag change. Wanted in
-- either style, since the toolkit asks only as the window closes and the player may go over to the controller after.
toolkit:QuietVendor(ns.module, function() return true end)

-- The marks key needs no secure action. Showing marks is plain UI. The right stick clicks the same button with its own
-- button name, so the takeover needs no global of its own.
local marksButton = CreateFrame("Button", ns.MARKS_BUTTON_NAME, UIParent)
marksButton:RegisterForClicks("AnyDown")
marksButton:SetScript("OnClick", function(_, mouseButton)
	if mouseButton == TAKEOVER_CLICK then
		SetTakeover(not ns.TakeoverOn())
	elseif mouseButton ~= BLOCKED_CLICK then
		ns.ToggleMarks()
	end
end)

-- The takeover. With the bags open, the bags work for Omniadjustor. Valid items keep their colored marks, every other slot
-- is dimmed and takes no click, and a left click on a valid item acts on it. Keyboard and mouse enter it by holding Alt,
-- or, with Press to Toggle checked, by pressing Ctrl and Alt together. It stays on through each action and ends as the
-- bags close or a fight starts. A click on Blizzard's item button cannot cast for an addon, so a secure button of ours lies
-- over the valid item under the mouse. The state driver below hides it as a fight starts.
local clicker = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
-- On release, as Blizzard's bag buttons act (ContainerFrame.lua), so sliding off the item cancels the click. Without the
-- attribute the template takes the player's Cast on Key Down setting (SecureTemplates.lua,
-- SecureActionButton_ShouldUseOnKeyDown), and a release does nothing. The press is heard too, only to know the item the click
-- began on (Prepare). The template does nothing on it.
clicker:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
clicker:SetAttribute("useOnKeyDown", false)
clicker:Hide()
ns.clicker = clicker

-- Hold: Alt let go with no event for it, as outside the game window. The takeover is still on, and a plain click would act.
local function AltLost()
	return ns.TakeoverOn() and not toolkit.IsGamepadUI() and not ns.options.takeoverToggle and not IsAltKeyDown()
end

-- A lost hold ends before the press is read, so the use key acts only on marks the marks key had on.
button:SetScript("PreClick", function(self, _, down)
	if AltLost() then
		SetTakeover(false, "alt_up")
	end
	local bag, slot = ns.TargetSlot()
	Prepare(self, bag, slot, down, "key")
end)
button:SetScript("PostClick", PostClick)

-- Only the slot the button shows now. A bag closed or redrawn under a held Alt can leave ours over another or no item.
clicker:SetScript("PreClick", function(self, _, down)
	local itemButton = self.itemButton
	local live = ns.TakeoverOn() and not AltLost() and itemButton and itemButton:IsVisible() and itemButton:GetBagID() == self.bag
		and itemButton:GetID() == self.slot
	Prepare(self, live and self.bag or nil, live and self.slot or nil, down, "takeover click")
end)
clicker:SetScript("PostClick", function(self, _, down)
	PostClick(self)
	if not down and AltLost() then
		SetTakeover(false, "alt_up")
	end
end)

-- Covering the item takes its tooltip away, so the clicker shows the same one.
clicker:SetScript("OnEnter", function(self)
	if not self.bag then
		return
	end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetBagItem(self.bag, self.slot)
	GameTooltip:Show()
end)

-- The bag item button a tooltip is for during the takeover: the one under the clicker on the mouse,
-- the button that shows the tooltip on a controller.
local function TooltipItem(owner)
	if owner == clicker then
		return clicker.itemButton
	end
	if ns.IsBagItem(owner) then
		return owner
	end
end

-- During the takeover an item's tooltip ends with what the use key does, by the game's own name: the spell, or the key
-- used on the box. The text is a second signal beside the glow's color. Blizzard's instruction line is green, in angle
-- brackets for a click and with the button's icon on a controller (QuestMapFrame.lua, QuestMapLogTitleButton_OnEnter).
-- The game rebuilds a bag item's tooltip from its data every 0.2 s and runs this each time, so the line stays (game.md,
-- "Tooltips").
function ns.AddActionLine(tooltip)
	if tooltip ~= GameTooltip or not ns.TakeoverOn() then
		return
	end
	local itemButton = TooltipItem(tooltip:GetOwner())
	local action = itemButton and ns.MarkedAction(itemButton)
	local name = ns.ActionLabel(action)
	if not name then
		return
	end
	if toolkit.IsGamepadUI() then
		GameTooltip_AddLineWithInputIcon(tooltip, action.itemID and L["Use %s"]:format(name) or name, GREEN_FONT_COLOR, GAMEPAD_FACE_BOTTOM)
	else
		GameTooltip_AddInstructionLine(tooltip, (action.itemID and L["<Click to Use %s>"] or L["<Click to %s>"]):format(name))
	end
end
TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, toolkit:Timed(ns.module, "tooltip line", ns.AddActionLine))
clicker:SetScript("OnLeave", function(self)
	GameTooltip:Hide()
	-- Leaving ours is leaving the item. Blizzard's button never heard the mouse go.
	if ns.hovered and ns.hovered == self.itemButton then
		ns.hovered = nil
		ns.SelectionChanged()
	end
	if not InCombatLockdown() then
		ns.HideClicker()
	end
end)

-- A hidden protected frame is also let go of the item button it lay over (toolkit decision 0083).
function ns.HideClicker()
	clicker:Hide()
	clicker:ClearAllPoints()
	clicker.bag, clicker.slot, clicker.itemButton = nil, nil, nil
end

-- Over the item under the mouse during the takeover, if that item is valid. Hidden otherwise. A controller acts with A,
-- and the gamepad cursor sends the bags' enter events too, so the clicker is the mouse's alone.
function ns.PlaceClicker(itemButton)
	if InCombatLockdown() then
		return
	end
	local action = ns.TakeoverOn() and not toolkit.IsGamepadUI() and itemButton and itemButton:IsVisible()
		and (ns.MarkedAction(itemButton) or ns.HeldFor(itemButton:GetBagID(), itemButton:GetID()))
	if not action or action.greyed then
		ns.HideClicker()
		return
	end
	clicker.bag, clicker.slot, clicker.itemButton = itemButton:GetBagID(), itemButton:GetID(), itemButton
	clicker:SetFrameStrata(ns.ABOVE_BAGS)
	clicker:SetFrameLevel(itemButton:GetFrameLevel() + 10)
	clicker:ClearAllPoints()
	clicker:SetAllPoints(itemButton)
	clicker:Show()
end

-- The item the clicker lies over, so leaving Blizzard's button for ours does not count as leaving the item.
function ns.ClickerOver(itemButton)
	return clicker:IsShown() and clicker.itemButton == itemButton
end

-- Asked for before the items' data had come, when no item has an action yet. Any later start or end forgets it.
local asked = false

function SetTakeover(on, reason)
	asked = false
	if on == ns.TakeoverOn() then
		return
	end
	if on and not ns.BagsOpen() then
		return
	end
	local refused = on and (InCombatLockdown() and "combat" or vendorOpen and "vendor") or nil
	if on and not refused then
		local any, loading = ns.AnyAction()
		if not any then
			asked = loading
			refused = loading and "still loading" or "nothing to do"
		end
	end
	if refused then
		ns.module.log.beta("takeover refused", "reason", reason, "why", refused)
		return
	end
	ns.MarkTakeover(on)
	acted, castSpell = nil, nil
	ns.EndCast(false)
	if ns.TakeoverOn() then
		-- On a controller ApplyBindings logs it, once the pad keys are set.
		if ns.module.log.WORKING and not toolkit.IsGamepadUI() then
			ns.LogGlow()
		end
		toolkit:SayOnce(ns.module, ns.db, "takeoverTold", ns.voice.takeover)
	end
	ns.module.log.beta("takeover", "on", ns.TakeoverOn(), "toggle", ns.options and ns.options.takeoverToggle or false,
		"reason", reason)
	ns.PlaceClicker(ns.TakeoverOn() and ns.hovered or nil)
	ApplyBindings()
end

-- Hold: the takeover lasts while Alt is held. Press to Toggle: Ctrl and Alt down together switch it, once until either
-- is released, so holding them never flickers it. Waiting for both would lose a press after one let go unseen.
local comboDown = false
local function ModifiersChanged()
	-- Controller style presses the right stick instead. A controller has no mouse to click the item with.
	if toolkit.IsGamepadUI() then
		return
	end
	if ns.options and ns.options.takeoverToggle then
		local both = IsAltKeyDown() and IsControlKeyDown()
		if both and not comboDown then
			SetTakeover(not ns.TakeoverOn())
		end
		comboDown = both
	else
		SetTakeover(IsAltKeyDown())
	end
end

-- An item's data came, once for a burst. Alt may have been let go with no event for it.
ns.ItemLoaded = toolkit:Coalesce(ns.module, function()
	if asked then
		SetTakeover(toolkit.IsGamepadUI() or ns.options.takeoverToggle or IsAltKeyDown(), "items_loaded")
	end
end, nil, "items loaded")

-- Overrides belong to this frame, so clearing them never touches another addon's. A binding call fires UPDATE_BINDINGS
-- inside the code that made it (KeyBindingsDocumentation.lua, SynchronousEvent), so addon code only sets state-pad and
-- this frame's snippets bind, which run securely even when addon code sets the attribute (RestrictedExecution.lua,
-- CallRestrictedClosure). A fight drops the pad keys as it starts, and its end puts back the ones set before it.
local owner = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
owner:SetFrameRef("clicker", clicker)
-- The keys for a pad state: the right stick in the bags, and in the takeover A for the use button and X and Y for nothing.
local BIND = ([[
	if pad == "none" then
		return
	end
	self:SetBindingClick(true, %q, %q, %q)
	if pad == "takeover" then
		self:SetBindingClick(true, %q, %q)
		self:SetBindingClick(true, %q, %q, %q)
		self:SetBindingClick(true, %q, %q, %q)
	end
]]):format(GAMEPAD_STICK_RIGHT_PRESS, ns.MARKS_BUTTON_NAME, TAKEOVER_CLICK, GAMEPAD_FACE_BOTTOM, ns.BUTTON_NAME,
	GAMEPAD_FACE_LEFT, ns.MARKS_BUTTON_NAME, BLOCKED_CLICK, GAMEPAD_FACE_TOP, ns.MARKS_BUTTON_NAME, BLOCKED_CLICK)
owner:SetAttribute("_apply", [[
	local pad = ...
	self:ClearBindings()
	if self:GetAttribute("state-fight") == "combat" then
		return
	end
]] .. BIND)
owner:SetAttribute("_onstate-pad", [[
	self:RunAttribute("_apply", newstate)
]])
-- The same keys again without clearing them first, after Blizzard's footer has bound its own.
owner:SetAttribute("_retake", [[
	local pad = self:GetAttribute("state-pad")
	if self:GetAttribute("state-fight") == "combat" then
		return
	end
]] .. BIND)
owner:SetAttribute("_onstate-fight", [[
	if newstate == "combat" then
		local clicker = self:GetFrameRef("clicker")
		clicker:Hide()
		clicker:ClearAllPoints()
	end
	self:RunAttribute("_apply", self:GetAttribute("state-pad"))
]])
RegisterStateDriver(owner, "fight", "[combat]combat;peace")

-- The bag frame's own portrait button holds Blizzard's cleanup and bag settings (ContainerFrame.xml, PortraitButton). It
-- carries the bag buttons' context, and is never dimmed, so the takeover leaves it Blizzard's.
function OnPortrait()
	local current = SmartNavigation:GetCurrentButton()
	if not current or current:IsForbidden() then
		return false
	end
	local parent = current:GetParent()
	return parent ~= nil and parent.PortraitButton == current
end

-- Every bag open and close reapplies. Log a line only when the pad keys change.
local padState

-- Controller style with the cursor in the bags: the right stick, and A, X and Y while the takeover lasts. Elsewhere, such
-- as another window beside the bags, all stay Blizzard's. retake binds them again with no change.
-- The bags' footer binds A again on each cursor move, bag update and item click (ContainerFrame.lua,
-- ContainerFrameCombinedBagsMixin:Update and Gamepad_OnItemClicked; PromptedBindingFooter.lua, Refresh).
function ApplyBindings(retake)
	if InCombatLockdown() then
		return
	end
	local pad = "none"
	local context = toolkit.IsGamepadUI() and SmartNavigation:GetCurrentButtonContext()
	local inBags = context == BAG_CONTEXT or context and ns.IsBagItem(SmartNavigation:GetCurrentButton())
	if inBags and ns.BagsOpen() and not vendorOpen then
		pad = ns.TakeoverOn() and not OnPortrait() and "takeover" or "bags"
	end
	if pad ~= padState then
		padState = pad
		owner:SetAttribute("state-pad", pad)
		ns.module.log.working("pad keys", "state", pad)
		if pad == "takeover" and ns.module.log.WORKING then
			ns.LogGlow()
		end
	-- Blizzard binds no stick press, so only the takeover's face buttons need taking back.
	elseif retake and pad == "takeover" then
		owner:Execute([[ self:RunAttribute("_retake") ]])
	end
end
ApplyBindings = toolkit:Timed(ns.module, "pad keys", ApplyBindings)

-- The item is gone, opened, learned or refused for good. One the game holds for a cast or a loot window is not done yet.
-- After a failed cast only a refusal counts, so nothing that happens to the item later moves the cursor.
local function Done(item)
	if item.failed then
		return ns.Refused(item.itemID)
	end
	if item.spent then
		return true
	end
	local info = C_Container.GetContainerItemInfo(item.bag, item.slot)
	if not info or info.itemID ~= item.itemID then
		return true
	end
	if info.isLocked then
		return false
	end
	local action = ns.ActionFor(item.bag, item.slot)
	return not action or action.key ~= item.key
end

-- The action the slot's item is held for. The game holds an item while a cast works on it, and its mark stays.
function ns.HeldFor(bag, slot)
	if not acted or acted.failed or acted.bag ~= bag or acted.slot ~= slot then
		return
	end
	local info = C_Container.GetContainerItemInfo(bag, slot)
	return info and info.isLocked and info.itemID == acted.itemID and acted.action or nil
end

-- On a controller, in the takeover, once the item is done the cursor goes to the next one the same action works on, so one
-- button works through them all.
-- It goes once, after the item's loot is over. Until then the press is kept too, so a second one on its item does nothing.
-- With the loot window still up, the next item is only named as the bags' target, and the bags come back on it. It waits
-- while any other window has the cursor, and leaves a cursor the player has moved.
-- SetTargetButtonForFrame is Blizzard's door for addons (SecureHelper.lua, WrapFunction). It moves the cursor in the frame
-- that has it, and only names the target in one that has not. The game drops the target as the bags close.
function ns.MoveOn()
	if not acted or acted.looting or InCombatLockdown() or not Done(acted) then
		return
	end
	local moves = ns.TakeoverOn() and toolkit.IsGamepadUI()
	local bag, slot, itemButton = ns.TargetSlot()
	if moves and not bag and not acted.left then
		if not acted.waits then
			acted.waits = true
			ns.module.log.working("next item", "why", "no_cursor_in_bags")
		end
		return
	end
	local last = acted
	acted = nil
	if not moves then
		return
	end
	if bag and (bag ~= last.bag or slot ~= last.slot) then
		ns.module.log.working("next item", "why", "cursor_moved", "bag", bag, "slot", slot)
		return
	end
	local nextButton = ns.NextItem(itemButton or last.left, last.key)
	ns.module.log.working("next item", "why", nextButton and "went_on" or "none_left", "bag", nextButton and nextButton:GetBagID(),
		"slot", nextButton and nextButton:GetID(), "in_loot", not bag)
	if nextButton then
		SmartNavigation:SetTargetButtonForFrame(ContainerFrameCombinedBags, nextButton)
	end
end

-- The bags come back from a loot window on the button they were left on, and no door for addons changes which. Left with
-- none selected, they come back on their target (SmartNavigation.lua, SetActiveFrame and SelectFirstButton). So a used item
-- is made the target and let go of as its loot window opens. MoveOn names the next item once this one is done.
-- Blizzard hides the bags' footer just before the window takes the cursor (FrameControlsManager.lua, FocusFrame;
-- ContainerFrame.lua, UnfocusGamepad), so this runs after that (HookFooter).
local function BagsLeft()
	if not acted or not LootFrame:IsShown() or not ns.TakeoverOn() then
		return
	end
	local bag, slot, itemButton = ns.TargetSlot()
	if bag == acted.bag and slot == acted.slot then
		SmartNavigation:SetTargetButtonForFrame(ContainerFrameCombinedBags, itemButton)
		SmartNavigation:HideCursor()
		-- Last, since the SelectButton hook forgets it while the cursor is on an item.
		acted.left = itemButton
	end
end

-- As a loot window closes the game gives the controller to the character, even out of open bags, unless the loot came out
-- of an item (LootFrame.lua, OnShow; FrameControlsManager.lua, returnToPlayerControl). The bags stay open with no cursor,
-- and no button works in them. Loot out of an item gives it to the leftmost window, such as the character's, and not to the
-- one it came from (FrameHidden). In the takeover the bags take it back, if they had it as the loot window opened.
local events
local bagsHad, lootOpen, lootHad, bagsDue = false, false, false, false
-- The window the game gave the controller to as the loot window closed.
local given
local function BagsHaveController(manager)
	return manager.isUIFocused and manager:GetActiveFrame() == ContainerFrameCombinedBags
end

-- Blizzard tells of each change of focus. One with the loot window still open is the player's own, as to walk off or to go
-- back to the bags, and it stays.
local function FocusChanged()
	local manager = GamepadMode.FrameControlsManager
	local has = BagsHaveController(manager)
	if not LootFrame:IsShown() then
		bagsHad, lootOpen = has, false
		return
	end
	lootHad = manager:GetActiveFrame() == LootFrame
	if not lootOpen then
		lootOpen, bagsDue = true, bagsHad
	elseif has or not manager.isUIFocused then
		bagsDue = false
	end
end

-- Hidden and shown again to the manager alone, the bags take the cursor back on the slot it was on. Both calls are
-- Blizzard's doors for addons (SecureHelper.lua, WrapFunction). FocusFrame is not one.
-- A frame later, since inside the loot window's own OnHide the bags do not keep it (docs/design.md, the takeover).
local TakeBack = toolkit:Coalesce(ns.module, function()
	local manager = GamepadMode.FrameControlsManager
	-- A window that took the controller by itself keeps it, as a question over the bags does.
	local kept = BagsHaveController(manager) or manager.isUIFocused and manager:GetActiveFrame() ~= given
	if not kept and not LootFrame:IsShown() and ns.TakeoverOn() and ns.BagsOpen() and toolkit.IsGamepadUI()
		and not InCombatLockdown() then
		manager:FrameHidden(ContainerFrameCombinedBags)
		manager:FrameShown(ContainerFrameCombinedBags)
	end
	ns.module.log.working("loot closed", "from_item", LootFrame.acquiredFromItem, "auto", LootFrame.isAutoLoot,
		"focus_kept", kept, "focus_now", BagsHaveController(manager), "game_fixed", false)
end, nil, "bags take the controller back")

-- Once the game leaves the bags the controller by itself, this is not needed and stops listening until the next login.
local function LootClosed()
	local due = bagsDue and ns.TakeoverOn() and toolkit.IsGamepadUI() and not InCombatLockdown()
	bagsDue = false
	if not due then
		return
	end
	local manager = GamepadMode.FrameControlsManager
	given = lootHad and manager:GetActiveFrame() or nil
	if BagsHaveController(manager) and not LootFrame.acquiredFromItem then
		EventRegistry:UnregisterCallback("LootFrame.Hide", events)
		EventRegistry:UnregisterCallback("Gamepad.RefreshFrameFocus", events)
		ns.module.log.working("loot closed", "focus_kept", true, "focus_now", true, "game_fixed", true)
		return
	end
	TakeBack()
end

local function CastEnded(spellID, landed)
	if not castSpell or spellID ~= castSpell then
		return
	end
	castSpell = nil
	if acted then
		acted.landed, acted.failed = landed, not landed
		ns.module.log.beta("action done", "action", acted.key, "item", acted.itemID, "landed", landed)
	end
	ns.EndCast(landed)
end
local function CastFailed(_, _, spellID)
	CastEnded(spellID, false)
end

-- The footer exists once the gamepad bags are set up (ContainerFrameCombinedBagsMixin:SetupGamepad), so it is hooked on
-- first sight. A hook runs after Blizzard's own and leaves its state untouched.
local footerHooked = false
local function HookFooter()
	local footer = not footerHooked and ContainerFrameCombinedBags.gamepadFooter
	if footer then
		footerHooked = true
		hooksecurefunc(footer, "Refresh", function()
			ApplyBindings(true)
			ns.LayoutChanged()
		end)
		hooksecurefunc(footer, "HideAndDeactivateBindings", BagsLeft)
	end
end

-- A frame later, once the opened or closed bags have settled, and once for all of them. Closing the bags ends an Alt hold.
local Later = toolkit:Coalesce(ns.module, function()
	ApplyBindings()
	if not ns.BagsOpen() then
		SetTakeover(false, "bags_closed")
	-- Hold: Alt already down as the bags open hands them over, with no second press.
	elseif not toolkit.IsGamepadUI() and not ns.options.takeoverToggle and IsAltKeyDown() then
		SetTakeover(true)
	end
end, nil, "bags opened or closed")

events = toolkit:EventFrame(ns.module, {
	PLAYER_LOGIN = function()
		ns.InitSettings()
		-- Troubleshooting.lua, which no player's build loads.
		if ns.StartTroubleshooting then
			ns.StartTroubleshooting()
		end
		toolkit:StartLog(ns.module, ns.db, { working = ns.workingEvents })
		ns.InitMarks()
		EventRegistry:RegisterCallback("ContainerFrame.OpenBag", Later, events)
		EventRegistry:RegisterCallback("ContainerFrame.CloseBag", Later, events)
		-- Every cursor move goes through SelectButton, separate bags included, which have no footer.
		hooksecurefunc(SmartNavigation, "SelectButton", function()
			HookFooter()
			ApplyBindings()
			if acted and ns.TargetSlot() then
				acted.left = nil
			end
			-- The marks may be older than the change that made the item done, so they are read again first. A used item changes
			-- no other mark, so its loot window costs no second read.
			if acted and not acted.looting and Done(acted) then
				ns.RefreshItems()
			end
		end)
		EventRegistry:RegisterCallback("LootFrame.Hide", LootClosed, events)
		EventRegistry:RegisterCallback("Gamepad.RefreshFrameFocus", FocusChanged, events)
	end,
	-- Leaving combat. Clear and the bindings may have been skipped, and the bags may have changed.
	PLAYER_REGEN_ENABLED = function()
		Clear(button)
		Clear(clicker)
		ns.MarksInFight(false)
		ApplyBindings()
	end,
	-- A fight ends the takeover. The state driver has already hidden the clicker and dropped the keys.
	PLAYER_REGEN_DISABLED = function()
		SetTakeover(false, "combat")
		-- The game may keep a cast's spell from addons in a fight (UnitDocumentation.lua, SecretWhenUnitSpellCastRestricted).
		castSpell = nil
		ns.MarksInFight(true)
	end,
	UI_ERROR_MESSAGE = function(...) ns.GameError(...) end,
	UNIT_SPELLCAST_START = function(_, _, spellID)
		if castSpell and spellID == castSpell and acted and acted.itemButton then
			ns.ShowCast(acted.itemButton)
		end
	end,
	-- Blizzard's action buttons read a cast that lands as this one, then a stop (ActionButton.lua, StopSpellCastAnim).
	UNIT_SPELLCAST_SUCCEEDED = function(_, _, spellID) CastEnded(spellID, true) end,
	-- A disenchanted item is used up, though the game takes it out of its slot later. The cursor stays until the loot is
	-- over, or it would go on, leave for the loot window and come back. A press has one loot. A stack stays under the cursor
	-- once its first is opened, and later loot is not its.
	LOOT_READY = function()
		if acted and acted.looted then
			return
		end
		local spent = acted and acted.landed and acted.action == ns.ACTIONS.disenchant
		if spent or acted and acted.action == ns.ACTIONS.open then
			acted.spent, acted.looting = spent, true
		end
	end,
	-- Sent before the loot window fades, and with no window at all.
	LOOT_CLOSED = function()
		if acted and acted.looting then
			acted.looting, acted.looted = nil, true
			ns.MoveOn()
		end
	end,
	UNIT_SPELLCAST_STOP = function(_, _, spellID)
		if castSpell and spellID == castSpell then
			ns.EndCast(false)
		end
	end,
	UNIT_SPELLCAST_FAILED = CastFailed,
	UNIT_SPELLCAST_FAILED_QUIET = CastFailed,
	UNIT_SPELLCAST_INTERRUPTED = CastFailed,
	MERCHANT_SHOW = function()
		vendorOpen = true
		SetTakeover(false, "vendor")
		ApplyBindings()
	end,
	MERCHANT_CLOSED = function()
		vendorOpen = false
		ApplyBindings()
	end,
	-- The toolkit passes the event's own arguments: key, then down.
	MODIFIER_STATE_CHANGED = function(key)
		if key == "LALT" or key == "RALT" or key == "LCTRL" or key == "RCTRL" then
			ModifiersChanged()
		end
	end,
	-- Each style starts and ends the takeover its own way, so a switch ends it. Alt released on a controller, or the right
	-- stick unbound on a keyboard, would leave it on.
	INPUT_DEVICE_INTERFACE_TRANSITION = function()
		SetTakeover(false, "style_switch")
		ApplyBindings()
		-- A collapsed bag's items show again with the mouse.
		ns.RefreshItems()
	end,
}, { unit = { UNIT_SPELLCAST_START = "player", UNIT_SPELLCAST_SUCCEEDED = "player", UNIT_SPELLCAST_STOP = "player",
	UNIT_SPELLCAST_FAILED = "player", UNIT_SPELLCAST_FAILED_QUIET = "player", UNIT_SPELLCAST_INTERRUPTED = "player" } })
