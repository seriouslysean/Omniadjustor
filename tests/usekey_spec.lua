-- Offline specs: the addon's real files on the kit's stand-in client. Each case names the bug it guards.
-- busted's own names are kept before this file switches to the client's real globals, which the addon
-- files read and busted's private spec environment would hide.
local describe, it, assert = describe, it, assert
setfenv(1, getfenv(0))
local client = dofile("Libs/JigBoltgripToolkit/tests/stubs.lua")

local ADDON = "Omniadjustor"

local function load()
	client.ClearFrames()
	local ns = {}
	client.unset[ADDON .. "DB"] = true
	for line in io.lines(ADDON .. ".toc") do
		if line ~= "" and not line:find("^##") then
			assert(loadfile((line:gsub("\\", "/"))))(ADDON, ns)
		end
	end
	client.unset[ADDON .. "DB"] = nil
	return ns
end

-- The secure button as the client keeps it: attributes are recorded, scripts read back.
local function press(ns, marksOn)
	local attributes = {}
	ns.button.SetAttribute = function(_, key, value) attributes[key] = value end
	ns.MarksOn = function() return marksOn end
	ns.TargetSlot = function() return 0, 1 end
	ns.ActionFor = function() return ns.ACTIONS.disenchant end
	rawset(_G, "InCombatLockdown", function() return false end)
	ns.button:GetScript("PreClick")(ns.button)
	return attributes
end

describe("use key", function()
	-- A stray right stick press with the bags open started Disenchant on an unmarked item.
	it("does nothing while the marks are off", function()
		local attributes = press(load(), false)
		assert.is_nil(attributes.type)
		assert.is_nil(attributes.spell)
	end)
	it("casts the marked item's action while the marks are on", function()
		local ns = load()
		local attributes = press(ns, true)
		assert.equals("spell", attributes.type)
		assert.equals(ns.ACTIONS.disenchant.value, attributes.spell)
	end)
end)

-- The real ActionFor on one green weapon in bag 0 slot 1, on a character that knows Disenchant.
local function disenchantPress(itemLevel, isQuestItem)
	local ns = load()
	rawset(_G, "C_Container", {
		GetContainerItemInfo = function() return { itemID = 1, quality = 2 } end,
		GetContainerItemEquipmentSetInfo = function() return false end,
		GetContainerItemQuestInfo = function() return { isQuestItem = isQuestItem, isActive = false } end,
	})
	rawset(_G, "C_Item", {
		GetItemInfoInstant = function() return 1, nil, nil, nil, nil, 2 end,
		GetItemInfo = function() return nil, nil, nil, itemLevel end,
	})
	rawset(_G, "C_SpellBook", { IsSpellKnown = function(spellID) return spellID == ns.ACTIONS.disenchant.value end })
	local attributes = {}
	ns.button.SetAttribute = function(_, key, value) attributes[key] = value end
	ns.MarksOn = function() return true end
	ns.TargetSlot = function() return 0, 1 end
	rawset(_G, "InCombatLockdown", function() return false end)
	ns.button:GetScript("PreClick")(ns.button)
	return attributes.spell
end

-- Items Disenchant can't take are shown grey and never cast.
describe("Disenchant", function()
	for _, case in ipairs({
		{ "casts on a weapon in the game's item levels", 20, false, 13262 },
		{ "refuses a weapon below the lowest item level", 4, false, nil },
		{ "refuses a quest item", 20, true, nil },
	}) do
		it(case[1], function()
			assert.equals(case[4], disenchantPress(case[2], case[3]))
		end)
	end
end)

