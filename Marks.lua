-- GPL-3.0 with additional terms under section 7: README.md, "License".

-- Marks on bag items: the pet bar's autocast look (AutoCastOverlayTemplate), corners on every item the act
-- key can use, circling lights on the selected one, tinted per action. Shown only while the marks key has
-- them on and the bags are open.
local _, ns = ...

-- The overlays are our own frames, only anchored to Blizzard's item buttons: nothing of ours becomes a
-- child of their frames for gamepad navigation to find (toolkit standards, "Gamepad UI").
local holder = CreateFrame("Frame", nil, UIParent)
-- Above the item button's own textures, cooldown and count.
local OVERLAY_LEVELS = 5

-- Per Blizzard item button, kept here and never as a field on their frame: our overlay, and the button's
-- action (false for none) since the last change to the bags, the spells or the skills.
local overlays = setmetatable({}, { __mode = "k" })
local actions = setmetatable({}, { __mode = "k" })
local hooked = setmetatable({}, { __mode = "k" })
local marksOn = false
-- Marks turned on by holding Alt, so releasing it turns off only those.
local heldOn = false
-- The item button whose lights circle.
local selected

function ns.BagsOpen()
	return IsAnyBagOpen() and true or false
end

local function Overlay(itemButton)
	local overlay = overlays[itemButton]
	if not overlay then
		overlay = CreateFrame("Frame", nil, holder, "AutoCastOverlayTemplate")
		overlay:SetAllPoints(itemButton)
		-- The atlases are gold; desaturated, the vertex color gives each action its own.
		overlay.Corners:SetDesaturated(true)
		overlay.Shine:SetDesaturated(true)
		overlays[itemButton] = overlay
	end
	return overlay
end

local function CachedAction(itemButton)
	local action = actions[itemButton]
	if action == nil then
		action = ns.ActionFor(itemButton:GetBagID(), itemButton:GetID()) or false
		actions[itemButton] = action
	end
	return action
end

local function MarkButton(itemButton)
	local action = marksOn and itemButton:IsVisible() and CachedAction(itemButton)
	if not action then
		if overlays[itemButton] then
			overlays[itemButton]:Hide()
		end
		return
	end
	local overlay = Overlay(itemButton)
	-- Bag frames are raised when clicked, so the layer is read each time.
	overlay:SetFrameStrata(itemButton:GetFrameStrata())
	overlay:SetFrameLevel(itemButton:GetFrameLevel() + OVERLAY_LEVELS)
	local r, g, b = action.color:GetRGB()
	overlay.Corners:SetVertexColor(r, g, b)
	overlay.Shine:SetVertexColor(r, g, b)
	overlay:Show()
	overlay:ShowAutoCastEnabled(itemButton == selected)
end

-- Every open bag's items, read again; and no overlay left on a button that is gone.
function ns.RefreshMarks()
	--@debug@
	local started = debugprofilestop()
	--@end-debug@
	selected = select(3, ns.TargetSlot())
	for itemButton, overlay in pairs(overlays) do
		if not (marksOn and itemButton:IsVisible()) then
			overlay:Hide()
		end
	end
	if marksOn then
		for _, frame in ContainerFrameUtil_EnumerateContainerFrames() do
			if frame:IsShown() then
				for _, itemButton in frame:EnumerateValidItems() do
					MarkButton(itemButton)
				end
			end
		end
	end
	--@debug@
	ns.toolkit:Time(ns.module, "marks", started)
	--@end-debug@
end

-- A cursor move changes only which item's lights circle: the old one and the new one.
function ns.SelectionChanged()
	if not marksOn then
		return
	end
	local _, _, now = ns.TargetSlot()
	if now ~= selected then
		local old = selected
		selected = now
		if old then
			MarkButton(old)
		end
		if now then
			MarkButton(now)
		end
	end
end

function ns.ToggleMarks()
	marksOn = not marksOn and ns.BagsOpen()
	heldOn = false
	wipe(actions)
	ns.toolkit:Trace(ns.module, "marks toggled", "on", marksOn, "bags_open", (ns.BagsOpen()))
	ns.RefreshMarks()
end

function ns.MarksOn()
	return marksOn
end

-- Holding Alt shows the marks; releasing it hides them again unless the marks key had them on already.
function ns.HoldMarks(held)
	if held and not marksOn and ns.BagsOpen() then
		marksOn, heldOn = true, true
		wipe(actions)
		ns.RefreshMarks()
	elseif not held and heldOn then
		marksOn, heldOn = false, false
		ns.RefreshMarks()
	end
end

-- A bag frame redrew its items (new contents, a sort): read them again.
local function ItemsUpdated(frame)
	if not marksOn then
		return
	end
	for _, itemButton in frame:EnumerateValidItems() do
		actions[itemButton] = nil
	end
	ns.RefreshMarks()
end

-- Each container frame copies its mixin's methods when it is made (CreateFromMixins), so the hook goes on
-- every frame, not on ContainerFrameMixin. Frames are hooked once, when bags first open.
local function HookFrames()
	for _, frame in ContainerFrameUtil_EnumerateContainerFrames() do
		if not hooked[frame] then
			hooked[frame] = true
			hooksecurefunc(frame, "UpdateItems", ItemsUpdated)
		end
	end
end

-- What an item's action depends on changed: read every item again, once for a burst (a loot or a move sends
-- several in one frame).
local Refresh = ns.toolkit:Coalesce(ns.module, function()
	if marksOn then
		wipe(actions)
		ns.RefreshMarks()
	end
end, nil, "marks events")
ns.RefreshItems = Refresh

function ns.InitMarks()
	-- The mouse's bag item: Blizzard announces each enter and leave of a bag item button
	-- (ContainerFrameItemButtonMixin:OnEnter and OnLeave), once each, with the button.
	EventRegistry:RegisterCallback("ContainerFrameItemButton.EnterButton", function(_, itemButton)
		ns.hovered = itemButton
		ns.SelectionChanged()
		ns.PlaceClicker(itemButton)
	end, ns)
	EventRegistry:RegisterCallback("ContainerFrameItemButton.ExitButton", function(_, itemButton)
		-- The Alt clicker laid over this item takes the mouse from it; the mouse is still on the item.
		if ns.hovered == itemButton and not ns.ClickerOver(itemButton) then
			ns.hovered = nil
		end
		ns.SelectionChanged()
	end, ns)
	if SmartNavigation and SmartNavigation.RegisterCallback then
		SmartNavigation:RegisterCallback("SelectedButtonUpdated", ns.SelectionChanged, ns)
	end
	EventRegistry:RegisterCallback("ContainerFrame.OpenBag", HookFrames, ns)
	-- A closed bag's overlays go at once; closing the last bag turns the marks off, so they never wait unseen
	-- for the next open.
	EventRegistry:RegisterCallback("ContainerFrame.CloseBag", function()
		if not marksOn then
			return
		end
		ns.RefreshMarks()
		RunNextFrame(function()
			if marksOn and not ns.BagsOpen() then
				marksOn, heldOn = false, false
				ns.toolkit:Trace(ns.module, "marks off", "reason", "bags_closed")
				ns.RefreshMarks()
			end
		end)
	end, ns)
	ns.toolkit:EventFrame(ns.module, { BAG_UPDATE_DELAYED = Refresh, SKILL_LINES_CHANGED = Refresh,
		SPELLS_CHANGED = Refresh, EQUIPMENT_SETS_CHANGED = Refresh, ITEM_LOCK_CHANGED = Refresh,
		-- A failed load is not read again: reading asks for it once more, and it would fail in a loop.
		GET_ITEM_INFO_RECEIVED = function(_, success)
			if success then
				Refresh()
			end
		end })
end
