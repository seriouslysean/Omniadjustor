-- Marks on bag items: on every item the use key can use, the action bar's spell-proc glow
-- (ActionButtonSpellAlertTemplate) in the action's color, full on the hovered or selected one. Shown only while the marks key has them on
-- or the takeover runs, and the bags are open.
local _, ns = ...

-- The overlays are our own frames, only anchored to Blizzard's item buttons. Nothing of ours becomes a
-- child of their frames for gamepad navigation to find (toolkit docs/rules.md, "Gamepad UI").
local holder = CreateFrame("Frame", nil, UIParent)
-- Blizzard's bag frames are toplevel and are raised above everything else in their MEDIUM strata as they open, so
-- a higher frame level in MEDIUM still draws under the items. HIGH is the strata Blizzard uses above them
-- (ContainerFrame.xml, ContainerFrameCombinedBags.CountContainer).
ns.ABOVE_BAGS = "HIGH"
-- Above the item button's own textures, cooldown and count.
local OVERLAY_LEVELS = 5
-- Blizzard draws the glow at 1.4 times an action button (ActionButtonSpellAlerts.lua), over its edge. Larger, its
-- inner edge clears the slot, so the item's quality border stays in view.
local GLOW_SCALE = 1.6
-- Valid items away from the cursor glow at 30%, so the one under it stands out.
local UNSELECTED_ALPHA = 0.3

-- Per Blizzard item button, kept here and never as a field on their frame: our overlay. Per bag slot: its action (false
-- for none) since the last change to the bags, the spells or the skills. A rebuilt bag hands its buttons to other slots
-- (ContainerFrame.lua, ContainerFrame_GenerateFrame), so an action is never kept by button.
local overlays = setmetatable({}, { __mode = "k" })
local actions = {}
local marksOn = false
-- What each item button shows now: its action, DIM, or nil for nothing. A pass paints only what changed.
local DIM = "dim"
local painted = setmetatable({}, { __mode = "k" })
-- The pass that last reached a button, so the end of a pass clears the ones it did not.
local reached, pass = setmetatable({}, { __mode = "k" }), 0
-- Read once a pass: which bags are collapsed, and Blizzard's colorblind mode.
local collapsed, colorblind = {}, false
-- The use key does nothing in a fight, so the marks go for it and come back after.
local fighting = false
-- The takeover. The bags work for Omniadjustor. Valid items keep their colored marks, every other slot is dimmed and
-- takes no click. markedBefore is whether the marks key had them on, so leaving the takeover puts that back.
local takeover, markedBefore = false, false
-- Per Blizzard item button, our cover for a slot the takeover disables: a plain frame that holds the mouse, so a
-- click on it reaches nothing. Never a child of Blizzard's frames.
local dimmers = setmetatable({}, { __mode = "k" })
-- Blizzard's own dim for an item that does not match (ItemButtonTemplate.lua, UpdateItemContextOverlayTextures).
local DIM_ALPHA = 0.8
-- The colorblind icon's side, in a 37 pixel slot. Large enough to read, small enough to leave the item's own icon seen.
local ICON_SIZE = 20
-- The dark edge around it, which parts it from the item's own art.
local ICON_EDGE = 1
-- The item button that glows in full: the hovered or selected one.
local selected
-- Blizzard lights a bag's items as the cursor rests on the bag's button (ContainerFrame.lua,
-- SetItemsMatchingBagHighlighted), larger than the slot and drawn over the dim and the glow. The takeover hides it on
-- each item it paints, and shows each again as it ends, whether the marks stay on or the bags have closed.
local hiddenHighlights = setmetatable({}, { __mode = "k" })

-- Blizzard's bag queries (IsAnyBagOpen, ContainerFrameUtil_EnumerateContainerFrames, ContainerFrameUtil_GetItemButtonAndContainer)
-- build one list of bag frames on first use (ContainerFrame.lua, InitializeEnumerateContainerFrames), and the gamepad UI
-- empties that list as it starts. Built first from addon code, the list is tainted, and the gamepad bindings made from it
-- later are too. The frames are read directly.
local shownFrames = {}
local function ShownBagFrames()
	wipe(shownFrames)
	if ContainerFrameCombinedBags:IsShown() then
		shownFrames[1] = ContainerFrameCombinedBags
	end
	for _, frame in ipairs(ContainerFrameContainer.ContainerFrames) do
		if frame:IsShown() then
			shownFrames[#shownFrames + 1] = frame
		end
	end
	return shownFrames
end

function ns.BagsOpen()
	return #ShownBagFrames() > 0
end

-- Blizzard's template ties its OnHide to a call that can restart the loop (ActionButtonSpellAlerts.xml), so the
-- loop is stopped here, not left to hiding.
local function HideOverlay(overlay)
	overlay:Hide()
	overlay.Glow.ProcLoop:Stop()
end

-- Sized from the item button, in our scale. Blizzard scales a crowded bag down (ContainerFrame.lua). Never sized
-- from the overlay, whose size follows the button's anchors, and Blizzard clears those (design.md, "Marks").
local function SizeGlow(overlay, itemButton)
	local width, height = itemButton:GetSize()
	local scale = GLOW_SCALE * itemButton:GetEffectiveScale() / overlay:GetEffectiveScale()
	overlay.Glow:SetSize(width * scale, height * scale)
end

local function Overlay(itemButton)
	local overlay = overlays[itemButton]
	if not overlay then
		overlay = CreateFrame("Frame", nil, holder)
		overlay:SetFrameStrata(ns.ABOVE_BAGS)
		overlay:SetFrameLevel(itemButton:GetFrameLevel() + OVERLAY_LEVELS)
		overlay:SetAllPoints(itemButton)
		local glow = CreateFrame("Frame", nil, overlay, "ActionButtonSpellAlertTemplate")
		overlay.Glow = glow
		glow:SetPoint("CENTER")
		overlay:SetScript("OnSizeChanged", function()
			SizeGlow(overlay, itemButton)
		end)
		-- The loop alone, without the opening burst. The atlas is gold. Desaturated, the vertex color gives
		-- each action its own.
		glow.ProcStartFlipbook:SetAlpha(0)
		glow.ProcLoopFlipbook:SetDesaturated(true)
		-- The template is hidden until shown (ActionButtonSpellAlerts.xml). The overlay shows and hides it with itself.
		glow:Show()
		-- The action's icon in the slot's top left, clear of the stack count at the bottom right. A second signal beside the glow's color while Blizzard's colorblind
		-- mode is on (toolkit docs/rules.md, "Blizzard's form").
		local icon = overlay:CreateTexture(nil, "OVERLAY")
		icon:SetPoint("TOPLEFT", ICON_EDGE, -ICON_EDGE)
		icon:SetSize(ICON_SIZE, ICON_SIZE)
		overlay.Icon = icon
		local edge = overlay:CreateTexture(nil, "ARTWORK")
		edge:SetPoint("TOPLEFT", icon, -ICON_EDGE, ICON_EDGE)
		edge:SetPoint("BOTTOMRIGHT", icon, ICON_EDGE, -ICON_EDGE)
		edge:SetColorTexture(0, 0, 0)
		overlay.IconEdge = edge
		overlays[itemButton] = overlay
	end
	return overlay
end

-- The slot's action as the marks have it, false for none. The hover, the takeover's click button and its tooltip line use it.
-- The press alone reads the item again.
function ns.MarkedAction(itemButton)
	local bag, slot = itemButton:GetBagID(), itemButton:GetID()
	local key = bag * 1000 + slot
	local action = actions[key]
	if action == nil then
		action = ns.ActionFor(bag, slot) or false
		actions[key] = action
	end
	return action
end

-- What the marks last read for a slot, for the log: a press reads the item again, and the two should agree.
function ns.LastMarked(bag, slot)
	return actions[bag * 1000 + slot]
end

-- A collapsed bag's item buttons stay shown but are left out of the layout (ContainerFrame.lua, UpdateItemLayout). A bag's
-- own button stays in it.
local function ItemShown(itemButton)
	return itemButton:IsVisible() and not (ns.IsBagItem(itemButton) and collapsed[itemButton:GetBagID()])
end

local function PaintIcon(overlay, action)
	local icon
	if colorblind then
		icon = select(2, ns.ActionLabel(action))
	end
	if icon then
		overlay.Icon:SetTexture(icon)
	end
	overlay.Icon:SetShown(icon ~= nil)
	overlay.IconEdge:SetShown(icon ~= nil)
end

local function ReadCollapsed(bag)
	local bagButton = GamepadBagBar:GetBagButton(bag)
	collapsed[bag] = bagButton and bagButton.isCollapsed == true
end

-- What every slot shares, read before a pass over the bags.
local function ReadShared()
	ns.ForgetPlayer()
	wipe(collapsed)
	if GamepadBagBar then
		for bag = 0, NUM_TOTAL_BAG_FRAMES do
			ReadCollapsed(bag)
		end
		ReadCollapsed(KEYRING_CONTAINER)
	end
	local now = C_CVar.GetCVarBool("colorblindMode")
	if now ~= colorblind then
		colorblind = now
		for itemButton, action in pairs(painted) do
			if action ~= DIM then
				PaintIcon(overlays[itemButton], action)
			end
		end
	end
end

local function Dimmer(itemButton)
	local dimmer = dimmers[itemButton]
	if not dimmer then
		dimmer = CreateFrame("Frame", nil, holder)
		dimmer:SetFrameStrata(ns.ABOVE_BAGS)
		dimmer:SetFrameLevel(itemButton:GetFrameLevel() + OVERLAY_LEVELS)
		-- The bag's quest border is 37x38 from the slot's top, below a 36 or 37 high slot (ContainerFrame.xml,
		-- IconQuestTexture), so the cover reaches its bottom edge.
		dimmer:SetPoint("TOPLEFT", itemButton)
		dimmer:SetPoint("BOTTOMRIGHT", itemButton.IconQuestTexture or itemButton, "BOTTOMRIGHT")
		dimmer:EnableMouse(true)
		local shade = dimmer:CreateTexture(nil, "OVERLAY")
		shade:SetAllPoints()
		shade:SetColorTexture(0, 0, 0, DIM_ALPHA)
		dimmers[itemButton] = dimmer
	end
	return dimmer
end

-- The loop stops with the interface hidden, and shown again it may not restart (ActionButtonSpellAlerts.xml).
local function KeepPlaying(overlay)
	if not overlay.Glow.ProcLoop:IsPlaying() then
		overlay.Glow.ProcLoop:Play()
	end
end

local function Paint(itemButton, want)
	reached[itemButton] = pass
	local was = painted[itemButton]
	if want == was then
		if want and want ~= DIM then
			KeepPlaying(overlays[itemButton])
		end
		return
	end
	painted[itemButton] = want
	if was == DIM then
		dimmers[itemButton]:Hide()
	elseif was and (not want or want == DIM) then
		HideOverlay(overlays[itemButton])
	end
	if want == DIM then
		Dimmer(itemButton):Show()
	elseif want then
		local overlay = Overlay(itemButton)
		SizeGlow(overlay, itemButton)
		overlay.Glow.ProcLoopFlipbook:SetVertexColor(want.color:GetRGB())
		overlay.Glow:SetAlpha(itemButton == selected and 1 or UNSELECTED_ALPHA)
		PaintIcon(overlay, want)
		overlay:Show()
		overlay.Glow.ProcLoop:Play()
	end
end

-- The item a cast of ours works on fills with light, as Blizzard's action buttons do while their spell casts
-- (ActionButtonCastingAnimFrameTemplate). Two of the template's scripts talk to an action button. They are replaced.
-- The art is drawn for a 45 pixel button.
local CAST_ART = 45
local cast
function ns.ShowCast(itemButton)
	if not cast then
		cast = CreateFrame("Frame", nil, holder, "ActionButtonCastingAnimFrameTemplate")
		cast:SetFrameStrata(ns.ABOVE_BAGS)
		cast:SetScript("OnHide", nil)
		cast.EndBurst.FinishCastAnim:SetScript("OnFinished", function() cast:Hide() end)
	end
	cast.itemButton, cast.running = itemButton, true
	cast:SetFrameLevel(itemButton:GetFrameLevel() + OVERLAY_LEVELS + 1)
	cast:SetScale(itemButton:GetSize() / CAST_ART * itemButton:GetEffectiveScale() / holder:GetEffectiveScale())
	cast:ClearAllPoints()
	cast:SetPoint("CENTER", itemButton)
	cast:Setup()
	return cast
end

function ns.EndCast(landed)
	if not (cast and cast.running) then
		return
	end
	cast.running = false
	if landed then
		cast:FinishAnimAndPlayBurst()
	else
		cast:Hide()
	end
end

local function HideHighlight(itemButton)
	if takeover and itemButton.BagIndicator and not hiddenHighlights[itemButton] then
		itemButton.BagIndicator:SetAlpha(0)
		hiddenHighlights[itemButton] = true
	end
end

local function MarkButton(itemButton)
	HideHighlight(itemButton)
	local want = ItemShown(itemButton) and (ns.MarkedAction(itemButton) or ns.HeldFor(itemButton:GetBagID(), itemButton:GetID())
		or takeover and DIM) or nil
	-- A grey item is dimmed, not marked, while the takeover is on.
	if takeover and want and want ~= DIM and want.greyed then
		want = DIM
	end
	Paint(itemButton, want)
end

-- The gamepad bags lay each bag's own button among the items (ContainerFrame.lua, GamepadBagBar:GetBagButton), the key
-- ring's too. The takeover acts on none of them, so they are dimmed, and A, X and Y on them do nothing.
local function DimBagButton(bag)
	local bagButton = GamepadBagBar:GetBagButton(bag)
	if bagButton then
		HideHighlight(bagButton)
		Paint(bagButton, ItemShown(bagButton) and DIM or nil)
	end
end

local function DimBagButtons()
	if not (takeover and GamepadBagBar) then
		return
	end
	for bag = 0, NUM_TOTAL_BAG_FRAMES do
		DimBagButton(bag)
	end
	DimBagButton(KEYRING_CONTAINER)
end

-- Nothing left on a button the pass did not reach: a closed bag's, or one Blizzard released to its pool.
local function Sweep()
	for itemButton in pairs(painted) do
		if reached[itemButton] ~= pass then
			Paint(itemButton, nil)
		end
	end
end

local function SetStrength(itemButton, alpha)
	local want = itemButton and painted[itemButton]
	if want and want ~= DIM then
		overlays[itemButton].Glow:SetAlpha(alpha)
		KeepPlaying(overlays[itemButton])
	end
end

-- The hovered or selected item glows in full. A move changes the strength of two glows and nothing else.
local function Select(now)
	if now == selected then
		return
	end
	local old = selected
	selected = now
	SetStrength(old, UNSELECTED_ALPHA)
	SetStrength(now, 1)
end

-- One marked item's glow as the game has it, for the working log.
function ns.LogGlow()
	for itemButton, action in pairs(painted) do
		if action ~= DIM then
			local glow = overlays[itemButton].Glow
			ns.module.log.working("glow", "visible", glow:IsVisible(), "width", glow:GetWidth(),
				"playing", glow.ProcLoop:IsPlaying(), "loop_alpha", (glow.ProcLoopFlipbook:GetAlpha()),
				"icon", overlays[itemButton].Icon:IsShown(), "test", action.test or false)
			return
		end
	end
end

-- Paint every open bag's items again, and clear any overlay left on a button that is gone.
function ns.RefreshMarks()
	Select((select(3, ns.TargetSlot())))
	pass = pass + 1
	if marksOn and not fighting then
		ReadShared()
		for _, frame in ipairs(ShownBagFrames()) do
			for _, itemButton in frame:EnumerateValidItems() do
				MarkButton(itemButton)
			end
		end
	end
	DimBagButtons()
	Sweep()
	if cast and (fighting or not cast.itemButton:IsVisible()) then
		ns.EndCast(false)
	end
	ns.PlaceClicker(ns.hovered)
end
ns.RefreshMarks = ns.toolkit:Timed(ns.module, "marks", ns.RefreshMarks)

function ns.SelectionChanged()
	if marksOn then
		Select((select(3, ns.TargetSlot())))
	end
end
ns.SelectionChanged = ns.toolkit:Timed(ns.module, "glow moved", ns.SelectionChanged)

function ns.ToggleMarks()
	if fighting then
		return
	end
	-- Inside the takeover the marks key only sets what is left once it ends.
	if takeover then
		markedBefore = not markedBefore
		return
	end
	marksOn = not marksOn and ns.BagsOpen()
	wipe(actions)
	ns.module.log.beta("marks toggled", "on", marksOn, "bags_open", (ns.BagsOpen()))
	ns.RefreshMarks()
end

-- Whether any item in the open bags has an action now, so Alt starts no takeover where every slot would be dimmed.
-- Its answers are kept for the pass that starts the takeover. With none, also whether an item in them is still loading.
function ns.AnyAction()
	wipe(actions)
	ReadShared()
	local loading = false
	for _, frame in ipairs(ShownBagFrames()) do
		for _, itemButton in frame:EnumerateValidItems() do
			local action = ItemShown(itemButton) and ns.MarkedAction(itemButton)
			if action and not action.greyed then
				return true
			end
			loading = loading or ns.awaited[C_Container.GetContainerItemID(itemButton:GetBagID(), itemButton:GetID())] or false
		end
	end
	return false, loading
end

-- Whether a comes before b as the bags show them: a higher row, or further left in the same one.
local function Before(a, b)
	local rows = a:GetTop() - b:GetTop()
	if math.abs(rows) > 1 then
		return rows > 0
	end
	return a:GetLeft() < b:GetLeft()
end

-- The next item the same action works on, past this one and then from the first. A mark means every rule and option
-- allowed it.
function ns.NextItem(from, key)
	local after, first
	for _, frame in ipairs(ShownBagFrames()) do
		for _, itemButton in frame:EnumerateValidItems() do
			local action = itemButton ~= from and ItemShown(itemButton) and ns.MarkedAction(itemButton)
			if action and action.key == key then
				if Before(from, itemButton) and (not after or Before(itemButton, after)) then
					after = itemButton
				end
				if not first or Before(itemButton, first) then
					first = itemButton
				end
			end
		end
	end
	return after or first
end

function ns.MarksOn()
	return marksOn
end

function ns.MarksInFight(on)
	fighting = on
	if marksOn then
		wipe(actions)
		ns.RefreshMarks()
	end
end

function ns.TakeoverOn()
	return takeover
end

-- The marks' side of starting or ending the takeover (Core.lua, SetTakeover). Ending it leaves the marks as the marks key
-- had them.
function ns.MarkTakeover(on)
	on = on and ns.BagsOpen() or false
	if on == takeover then
		return
	end
	if on then
		markedBefore, takeover, marksOn = marksOn, true, true
	else
		takeover, marksOn = false, markedBefore and ns.BagsOpen()
		for itemButton in pairs(hiddenHighlights) do
			itemButton.BagIndicator:SetAlpha(1)
		end
		wipe(hiddenHighlights)
	end
	ns.RefreshMarks()
end

-- What an item's action depends on changed. Read every item again, once for a burst (a loot or a move sends
-- several in one frame).
local Refresh = ns.toolkit:Coalesce(ns.module, function()
	if marksOn then
		wipe(actions)
		ns.RefreshMarks()
		ns.MoveOn()
	end
end, nil, "marks events")
ns.RefreshItems = Refresh

-- A bag collapsed or expanded rebuilds the combined bag with no event of its own, and changes how many slots it shows
-- (ContainerFrameCombinedBagsMixin:SetBagSize, shownSlots). Asked after each footer refresh, which a rebuild runs.
local shownSlots
function ns.LayoutChanged()
	local now = ContainerFrameCombinedBags.shownSlots
	if now ~= shownSlots then
		shownSlots = now
		Refresh()
	end
end

function ns.InitMarks()
	fighting = InCombatLockdown()
	-- The mouse's bag item. Blizzard announces each enter and leave of a bag item button
	-- (ContainerFrameItemButtonMixin:OnEnter and OnLeave), once each, with the button.
	EventRegistry:RegisterCallback("ContainerFrameItemButton.EnterButton", function(_, itemButton)
		ns.hovered = itemButton
		ns.SelectionChanged()
		ns.PlaceClicker(itemButton)
	end, ns)
	EventRegistry:RegisterCallback("ContainerFrameItemButton.ExitButton", function(_, itemButton)
		-- The Alt clicker laid over this item takes the mouse from it. The mouse is still on the item.
		if ns.hovered == itemButton and not ns.ClickerOver(itemButton) then
			ns.hovered = nil
		end
		ns.SelectionChanged()
	end, ns)
	SmartNavigation:RegisterCallback("SelectedButtonUpdated", ns.SelectionChanged, ns)
	-- An opened bag may hand its item buttons to other slots (ContainerFrame.lua, UpdateItemSlots), so its items are read
	-- again. Contents changes come by event, and a rebuild by the footer's refresh (ns.LayoutChanged).
	EventRegistry:RegisterCallback("ContainerFrame.OpenBag", function() Refresh() end, ns)
	-- A closed bag's overlays go at once. Closing the last bag turns the marks off, so they never wait unseen
	-- for the next open.
	EventRegistry:RegisterCallback("ContainerFrame.CloseBag", function()
		if not marksOn then
			return
		end
		ns.RefreshMarks()
		RunNextFrame(function()
			-- The takeover ends on Core's own close handler, which puts the marks back as they were.
			if marksOn and not takeover and not ns.BagsOpen() then
				marksOn, markedBefore = false, false
				ns.module.log.beta("marks off", "reason", "bags_closed")
				ns.RefreshMarks()
			end
		end)
	end, ns)
	ns.toolkit:EventFrame(ns.module, { BAG_UPDATE_DELAYED = Refresh, SKILL_LINES_CHANGED = Refresh,
		SPELLS_CHANGED = Refresh, EQUIPMENT_SETS_CHANGED = Refresh, ITEM_LOCK_CHANGED = Refresh,
		-- A fishing pole put on or taken off (Actions.lua, PoleOn).
		PLAYER_EQUIPMENT_CHANGED = Refresh,
		-- Nothing opens beside a window that would take the item (Actions.lua, WindowTakesItems). These come as one opens or
		-- closes, and no bag event has to (PlayerInteractionFrameManager.lua; TradeFrame.lua).
		PLAYER_INTERACTION_MANAGER_FRAME_SHOW = Refresh, PLAYER_INTERACTION_MANAGER_FRAME_HIDE = Refresh,
		TRADE_SHOW = Refresh, TRADE_CLOSED = Refresh,
		-- The client loads items for anything that shows one. Only one the marks wait for changes them.
		-- A failed load is not read again. Reading asks for it once more, and it would fail in a loop.
		GET_ITEM_INFO_RECEIVED = function(itemID, success)
			if success and ns.awaited[itemID] then
				ns.awaited[itemID] = nil
				Refresh()
				ns.ItemLoaded()
			end
		end,
		-- Blizzard's colorblind mode turned on or off shows or hides the marks' icons.
		CVAR_UPDATE = function(name)
			if name == "colorblindMode" then
				Refresh()
			end
		end })
end
