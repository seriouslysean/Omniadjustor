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
	client.unset[ADDON .. "DB"], client.unset[ADDON .. "CharDB"] = true, true
	for line in io.lines(ADDON .. ".toc") do
		if line ~= "" and not line:find("^##") then
			assert(loadfile((line:gsub("\\", "/"))))(ADDON, ns)
		end
	end
	client.unset[ADDON .. "DB"], client.unset[ADDON .. "CharDB"] = nil, nil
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

-- The real ActionFor on one weapon in bag 0 slot 1 (a green of item level 20 unless the case says otherwise), on a
-- character that knows Disenchant.
local function disenchantPress(case)
	-- The client's number for epic, the one bag slots report.
	rawset(Enum, "ItemQuality", { Epic = 4 })
	rawset(_G, "ITEM_QUALITY_COLORS", { [4] = { color = {} } })
	local ns = load()
	ns.charDB = { allowEpics = case.allowEpics or false, allowItemSets = case.allowItemSets or false }
	rawset(_G, "C_Container", {
		GetContainerItemInfo = function() return { itemID = 1, quality = case.quality or 2 } end,
		GetContainerItemEquipmentSetInfo = function() return case.equipmentSet or false end,
		GetContainerItemQuestInfo = function() return { isQuestItem = case.quest or false, isActive = false } end,
	})
	rawset(_G, "C_Item", {
		GetItemInfoInstant = function() return 1, nil, nil, nil, nil, 2 end,
		-- The client's return order: the item level is the 4th value, the item set the 16th.
		GetItemInfo = function()
			if case.unloaded then return nil end
			return "name", "link", case.quality or 2, case.level or 20, 1, "", "", 1, "", 1, 1, 2, 7, 1, 0, case.set, false, ""
		end,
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

-- Disenchanting can't be undone: a refused item is never cast on.
describe("Disenchant", function()
	for _, case in ipairs({
		{ "casts on a weapon in the game's item levels", spell = 13262 },
		{ "refuses a weapon below the lowest item level", level = 4 },
		{ "refuses a quest item", quest = true },
		{ "refuses an item whose data has not loaded", unloaded = true },
		{ "refuses an equipment set item with both options on", equipmentSet = true, allowEpics = true, allowItemSets = true },
		{ "refuses a legendary with both options on", quality = 5, level = 60, allowEpics = true, allowItemSets = true },
		{ "refuses an epic while Allow Epics is off", quality = 4, level = 60 },
		{ "casts on an epic while Allow Epics is on", quality = 4, level = 60, allowEpics = true, spell = 13262 },
		{ "refuses an item set piece while Allow Item Sets is off", set = 162 },
		{ "casts on an item set piece while Allow Item Sets is on", set = 162, allowItemSets = true, spell = 13262 },
		{ "refuses an epic item set piece with only Allow Epics on", quality = 4, level = 60, set = 162, allowEpics = true },
		{ "refuses an epic item set piece with only Allow Item Sets on", quality = 4, level = 60, set = 162, allowItemSets = true },
	}) do
		it(case[1], function()
			assert.equals(case.spell, disenchantPress(case))
		end)
	end
end)
