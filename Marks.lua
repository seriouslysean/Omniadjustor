-- Marks on bag items: the pet bar's autocast look (AutoCastOverlayTemplate), corners on every item the act
-- key can use, circling lights on the selected one, tinted per action. Shown only while the marks key has
-- them on and the bags are open.
local _, ns = ...

-- Our overlay per Blizzard item button, kept here and never as a field on their frame.
local overlays = setmetatable({}, { __mode = "k" })
local hooked = setmetatable({}, { __mode = "k" })
local marksOn = false

function ns.BagsOpen()
	return IsAnyBagOpen() and true or false
end

local function Overlay(itemButton)
	local overlay = overlays[itemButton]
	if not overlay then
		overlay = CreateFrame("Frame", nil, itemButton, "AutoCastOverlayTemplate")
		overlay:SetAllPoints(itemButton)
		-- The atlases are gold; desaturated, the vertex color gives each action its own.
		overlay.Corners:SetDesaturated(true)
		overlay.Shine:SetDesaturated(true)
		overlays[itemButton] = overlay
	end
	return overlay
end

local function MarkButton(itemButton, selected)
	local action = marksOn and itemButton:IsVisible() and ns.ActionFor(itemButton:GetBagID(), itemButton:GetID())
	if not action then
		if overlays[itemButton] then
			overlays[itemButton]:Hide()
		end
		return
	end
	local overlay = Overlay(itemButton)
	local r, g, b = action.color:GetRGB()
	overlay.Corners:SetVertexColor(r, g, b)
	overlay.Shine:SetVertexColor(r, g, b)
	overlay:Show()
	overlay:ShowAutoCastEnabled(itemButton == selected)
end

local function MarkFrame(frame)
	if not frame:IsShown() then
		return
	end
	local _, _, selected = ns.TargetSlot()
	for _, itemButton in frame:EnumerateValidItems() do
		MarkButton(itemButton, selected)
	end
end

function ns.RefreshMarks()
	local started = debugprofilestop()
	for _, frame in ContainerFrameUtil_EnumerateContainerFrames() do
		MarkFrame(frame)
	end
	if ns.module then
		ns.toolkit:Time(ns.module, "marks", started)
	end
end

function ns.ToggleMarks()
	marksOn = not marksOn and ns.BagsOpen()
	ns.Trace("marks " .. (marksOn and "on" or ns.BagsOpen() and "off" or "off: bags closed"))
	ns.RefreshMarks()
end

function ns.MarksOn()
	return marksOn
end

-- Each container frame copies its mixin's methods when it is made (CreateFromMixins), so the hook goes on
-- every frame, not on ContainerFrameMixin. Frames are hooked once, when bags first open.
local function HookFrames()
	for _, frame in ContainerFrameUtil_EnumerateContainerFrames() do
		if not hooked[frame] then
			hooked[frame] = true
			hooksecurefunc(frame, "UpdateItems", MarkFrame)
		end
	end
end

function ns.InitMarks()
	-- The mouse's bag item: the bag tooltip the game opens for it (ContainerFrameItemButtonMixin:OnEnter).
	hooksecurefunc(GameTooltip, "SetBagItem", function(_, bag, slot)
		local itemButton = ContainerFrameUtil_GetItemButtonAndContainer(bag, slot)
		ns.hovered = itemButton
		if marksOn then
			ns.RefreshMarks()
		end
	end)
	GameTooltip:HookScript("OnHide", function()
		if ns.hovered then
			ns.hovered = nil
			if marksOn then
				ns.RefreshMarks()
			end
		end
	end)
	if SmartNavigation and SmartNavigation.RegisterCallback then
		SmartNavigation:RegisterCallback("SelectedButtonUpdated", function()
			if marksOn then
				ns.RefreshMarks()
			end
		end, ns)
	end
	EventRegistry:RegisterCallback("ContainerFrame.OpenBag", HookFrames, ns)
	-- Closing the bags turns the marks off, so they never wait unseen for the next open.
	EventRegistry:RegisterCallback("ContainerFrame.CloseBag", function()
		RunNextFrame(function()
			if marksOn and not ns.BagsOpen() then
				marksOn = false
				ns.Trace("marks off: bags closed")
				ns.RefreshMarks()
			end
		end)
	end, ns)
	local events = CreateFrame("Frame")
	for _, event in ipairs({ "BAG_UPDATE_DELAYED", "SKILL_LINES_CHANGED", "SPELLS_CHANGED",
		"EQUIPMENT_SETS_CHANGED", "ITEM_LOCK_CHANGED" }) do
		events:RegisterEvent(event)
	end
	--@debug@
	ns.toolkit:WatchEvents(ns.module, events)
	--@end-debug@
	events:SetScript("OnEvent", function()
		if marksOn then
			ns.RefreshMarks()
		end
	end)
end
