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

-- A release keeps its debug blocks: the taint scan walked the gamepad tables on every cursor move for players.
describe("a tester build", function()
	it("never scans for taint", function()
		load()
		-- Each load makes its own toolkit; the scan is the core's, which all of them share.
		local core = LibStub("JigBoltgripToolkit-2.0")
		local scans, scan = 0, core.ScanTaint
		local addOns = C_AddOns
		rawset(_G, "C_AddOns", setmetatable({ GetAddOnMetadata = function(addon, field)
			return field == "X-Toolkit-Build" and "tester" or addOns.GetAddOnMetadata(addon, field)
		end }, { __index = addOns }))
		core.ScanTaint = function() scans = scans + 1 return {} end
		load()
		rawset(_G, "C_AddOns", addOns)
		core.ScanTaint = scan
		assert.equals(0, scans)
	end)
end)

-- The first scan runs before the module exists: a field another addon had already tainted stopped the file there.
describe("a working build", function()
	it("loads when a field is tainted before it", function()
		load()
		local core = LibStub("JigBoltgripToolkit-2.0")
		local scan = core.ScanTaint
		core.ScanTaint = function() return { "path=SmartNavigation.x addon=Other" } end
		local loaded, problem = pcall(load)
		core.ScanTaint = scan
		assert.is_true(loaded, problem)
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

-- The real ActionFor on a Golden Skeleton Key's lock (skill 125) for a character with no Pick Lock.
local function keyPress(case)
	local ns = load()
	rawset(_G, "C_Container", {
		GetContainerItemInfo = function() return { itemID = 4636 } end,
		GetContainerItemEquipmentSetInfo = function() return false end,
	})
	rawset(_G, "C_Item", { GetItemCount = function(itemID) return case.keys[itemID] and 1 or 0 end })
	rawset(_G, "C_SpellBook", { IsSpellKnown = function() return false end })
	rawset(_G, "C_SkillInfo", { GetSkillLineInfoByID = function(skillLine)
		return skillLine == 164 and { rank = case.blacksmithing, modifier = 0 } or nil
	end })
	rawset(_G, "UnitLevel", function() return case.level or 60 end)
	rawset(_G, "UnitClassBase", function() return "", case.class or 4 end)
	-- The client's bit library, which plain Lua 5.1 lacks.
	rawset(_G, "bit", {
		lshift = function(value, by) return value * 2 ^ by end,
		band = function(mask, flag) return math.floor(mask / flag) % 2 == 1 and flag or 0 end,
	})
	local attributes = {}
	ns.button.SetAttribute = function(_, key, value) attributes[key] = value end
	ns.MarksOn = function() return true end
	ns.TargetSlot = function() return 0, 1 end
	rawset(_G, "InCombatLockdown", function() return false end)
	ns.button:GetScript("PreClick")(ns.button)
	return attributes.item
end

-- A key the player can't use was offered, and chosen over one they could.
describe("keys", function()
	local GOLDEN, TRUESILVER, ARCANITE, SCROLL = 15870, 15871, 15872, 277492
	for _, case in ipairs({
		{ "uses a key at its skill rank", keys = { [GOLDEN] = true }, blacksmithing = 125, item = "item:15870" },
		{ "refuses a key below its skill rank", keys = { [GOLDEN] = true }, blacksmithing = 124 },
		{ "refuses a key below its level", keys = { [SCROLL] = true }, level = 24, class = 8 },
		{ "uses a key at its level and class", keys = { [SCROLL] = true }, level = 25, class = 8, item = "item:277492" },
		{ "refuses a key for another class", keys = { [SCROLL] = true }, class = 4 },
		{ "skips an unusable key for a usable one that opens more", keys = { [SCROLL] = true, [TRUESILVER] = true },
			blacksmithing = 175, class = 4, item = "item:15871" },
		{ "keeps the better of two usable keys", keys = { [TRUESILVER] = true, [ARCANITE] = true }, blacksmithing = 250,
			item = "item:15871" },
	}) do
		it(case[1], function()
			assert.equals(case.item, keyPress(case))
		end)
	end
end)

-- The real ActionFor on a lockbox (skill 125) or scroll (rank 50) for a character that knows the case's spell.
local function skillAction(case)
	local ns = load()
	rawset(_G, "C_Container", {
		GetContainerItemInfo = function() return { itemID = case.item } end,
		GetContainerItemEquipmentSetInfo = function() return false end,
	})
	rawset(_G, "C_Item", { GetItemCount = function(itemID) return itemID == case.key and 1 or 0 end })
	rawset(_G, "C_SpellBook", { IsSpellKnown = function(spellID) return spellID == case.knows end })
	rawset(_G, "C_SkillInfo", { GetSkillLineInfoByID = function(skillLine)
		return skillLine == case.skill and { rank = case.rank, modifier = 0 }
			or skillLine == 164 and { rank = 300, modifier = 0 } or nil
	end })
	local action = ns.ActionFor(0, 1)
	return action and action.key
end

-- An item above the player's skill had no mark, and a greyed one must not hide a key that opens it.
describe("skill too low", function()
	local PICK_LOCK, COMPREHEND, BOX, SCROLL = 1804, 1296017, 4636, 213543
	for _, case in ipairs({
		{ "greys a lockbox", item = BOX, knows = PICK_LOCK, skill = 633, rank = 124, action = "greyed" },
		{ "picks a lockbox at its skill", item = BOX, knows = PICK_LOCK, skill = 633, rank = 125, action = "pickLock" },
		{ "uses a key before greying a lockbox", item = BOX, knows = PICK_LOCK, skill = 633, rank = 124, key = 15870, action = "key" },
		{ "leaves a lockbox unmarked without Pick Lock", item = BOX },
		{ "greys a scroll", item = SCROLL, knows = COMPREHEND, skill = 3012, rank = 49, action = "greyed" },
		{ "comprehends a scroll at its rank", item = SCROLL, knows = COMPREHEND, skill = 3012, rank = 50, action = "comprehend" },
		{ "leaves a scroll unmarked without Comprehend Scroll", item = SCROLL },
	}) do
		it(case[1], function()
			assert.equals(case.action, skillAction(case))
		end)
	end
end)

-- Disenchanting can't be undone: a refused item is never cast on.
describe("Disenchant", function()
	for _, case in ipairs({
		{ "casts on a weapon in the game's item levels", spell = 13262 },
		{ "refuses a weapon below the lowest item level", level = 4 },
		{ "refuses a weapon above the highest item level", level = 100 },
		{ "refuses a quest item", quest = true },
		{ "refuses an item whose data has not loaded", unloaded = true },
		{ "refuses an equipment set item with both options on", equipmentSet = true, allowEpics = true, allowItemSets = true },
		{ "refuses a legendary with both options on", quality = 5, level = 60, allowEpics = true, allowItemSets = true },
		{ "refuses an epic while Disenchant Epics is off", quality = 4, level = 60 },
		{ "casts on an epic while Disenchant Epics is on", quality = 4, level = 60, allowEpics = true, spell = 13262 },
		{ "refuses an item set piece while Disenchant Item Sets is off", set = 162 },
		{ "casts on an item set piece while Disenchant Item Sets is on", set = 162, allowItemSets = true, spell = 13262 },
		{ "refuses an epic item set piece with only Disenchant Epics on", quality = 4, level = 60, set = 162, allowEpics = true },
		{ "refuses an epic item set piece with only Disenchant Item Sets on", quality = 4, level = 60, set = 162, allowItemSets = true },
	}) do
		it(case[1], function()
			assert.equals(case.spell, disenchantPress(case))
		end)
	end
end)
