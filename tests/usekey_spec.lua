-- Offline specs: the addon's real files on the toolkit's stand-in client. Each case names the bug it guards.
-- busted's own names are kept before this file switches to the client's real globals, which the addon
-- files read and busted's private spec environment would hide.
local insulate, it, assert = insulate, it, assert
setfenv(1, getfenv(0))
local client = dofile("Libs/JigBoltgripToolkit/tests/stubs.lua")

local ADDON = "Omniadjustor"
rawset(_G, "SpellIsTargeting", function() return false end)
rawset(_G, "UnitCastingInfo", function() end)
rawset(_G, "SecureActionButton_ShouldUseOnKeyDown", function() return false end)
local makeFrame = CreateFrame
rawset(_G, "CreateFrame", function(...)
	local frame = makeFrame(...)
	frame.GetEffectiveScale = function() return 1 end
	return frame
end)
local cvars = C_CVar
rawset(cvars, "GetCVarBool", function() return false end)
rawset(_G, "C_CVar", cvars)
-- The game's numbers for the item kinds the addon names (ItemConstantsDocumentation.lua).
rawset(Enum, "ItemClass", { Consumable = 0, Weapon = 2, Armor = 4, Recipe = 9, Questitem = 12, Miscellaneous = 15 })
rawset(Enum, "ItemWeaponSubclass", { Fishingpole = 20 })
rawset(_G, "NUM_TOTAL_BAG_FRAMES", 5)
rawset(_G, "KEYRING_CONTAINER", -2)
rawset(_G, "GamepadBagBar", { GetBagButton = function() end })
-- The game's windows that take a used item, all closed but the one a case names.
local openWindow
for _, name in ipairs({ "MerchantFrame", "BankFrame", "GuildBankFrame", "MailFrame", "TradeFrame" }) do
	rawset(_G, name, { IsShown = function() return name == openWindow end, HookScript = function() end })
end

-- The use key pressed and let go, with Cast on Key Down off. The client sends both halves, and the release acts. The caller
-- reads what the release set.
local function pressKey(ns)
	-- What the client answers for any item, where the case has no answer of its own.
	for name, answer in pairs({ GetItemGUID = function() return "item" end, GetItemSpell = function() end }) do
		if rawget(C_Item, name) == nil then rawset(C_Item, name, answer) end
	end
	ns.button:GetScript("PreClick")(ns.button, "LeftButton", true)
	ns.button:GetScript("PostClick")(ns.button, "LeftButton", true)
	ns.button:GetScript("PreClick")(ns.button, "LeftButton", false)
end

-- A lockbox as the client answers for it, seen on the Deck on build 71619: with loot while it is still locked, and told from
-- an open one by its tooltip alone, in the client's language. The item functions a case needs beside these are its own.
-- The item is in bag 2 slot 7, where the case's press is. Every other slot says the opposite.
local BOX_BAG, BOX_SLOT = 2, 7
local function boxAPI(case, items)
	rawset(_G, "LOCKED", "Verschlossen")
	rawset(_G, "C_TooltipInfo", { GetBagItem = function(bag, slot)
		local opened = case.opened or false
		if bag ~= BOX_BAG or slot ~= BOX_SLOT then opened = not opened end
		return { lines = { { leftText = "Lockbox" }, { leftText = opened and "" or LOCKED } } }
	end })
	items.IsItemDataCachedByID = function() return not case.unloaded end
	items.GetItemInfo = items.GetItemInfo or function() end
	items.GetItemGUID = items.GetItemGUID or function(slot) return "item" .. slot end
	rawset(_G, "ItemLocation", { CreateFromBagAndSlot = function(_, _, slot) return slot end })
	rawset(_G, "C_Item", items)
	return { itemID = case.item, hasLoot = true, isLocked = false }
end

local function load()
	client.ClearFrames()
	local ns = {}
	client.unset[ADDON .. "DB"], client.unset[ADDON .. "CharDB"] = true, true
	for line in io.lines(ADDON .. ".toc") do
		if line ~= "" and not line:find("^#") then
			assert(loadfile((line:gsub("\\", "/"))))(ADDON, ns)
		end
	end
	client.unset[ADDON .. "DB"], client.unset[ADDON .. "CharDB"] = nil, nil
	return ns
end

-- Runs what the toolkit left for the next frame (Work.lua, Coalesce), with timers that end at once.
rawset(_G, "C_Timer", { After = function(_, fn) fn() end, NewTicker = function() return {} end })
local function nextFrame()
	for _, frame in ipairs(client.frames) do
		if frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame, 0) end
	end
end

-- The secure button as the client keeps it. Attributes are recorded, scripts read back.
local function press(ns, marksOn)
	local attributes = {}
	ns.button.SetAttribute = function(_, key, value) attributes[key] = value end
	ns.MarksOn = function() return marksOn end
	ns.TargetSlot = function() return 0, 1 end
	ns.ActionFor = function() return ns.ACTIONS.disenchant end
	rawset(_G, "InCombatLockdown", function() return false end)
	pressKey(ns)
	return attributes
end

insulate("use key", function()
	-- A stray use key press with the bags open started Disenchant on an unmarked item.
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
	-- A sharpening stone waited for a weapon, and the press on it set up Disenchant.
	-- Refused with no cancel, our own spell left waiting would leave every later press dead.
	it("cancels a spell that waits for its target, and casts nothing", function()
		rawset(_G, "SpellIsTargeting", function() return true end)
		local waiting, off = press(load(), true), press(load(), false)
		rawset(_G, "SpellIsTargeting", function() return false end)
		assert.same({ type = "stop" }, waiting)
		assert.same({}, off)
	end)
	-- A target left behind would be acted on by the next press, and the client blocks a change in a fight.
	it("clears itself after a press, and sets nothing in a fight", function()
		local ns = load()
		local attributes = press(ns, true)
		ns.button:GetScript("PostClick")(ns.button)
		assert.same({}, attributes)
		local writes = 0
		ns.button.SetAttribute = function() writes = writes + 1 end
		rawset(_G, "InCombatLockdown", function() return true end)
		pressKey(ns)
		ns.button:GetScript("PostClick")(ns.button)
		rawset(_G, "InCombatLockdown", function() return false end)
		assert.equals(0, writes)
	end)
	-- The down and the up of one key press each wrote a line. Only the half that acts writes one.
	it("logs one line a press", function()
		rawset(_G, "InCombatLockdown", function() return false end)
		for _, onDown in ipairs({ true, false }) do
			local ns = load()
			local half, logged = nil, {}
			ns.module.log = { beta = function(event) if event == "press" then logged[#logged + 1] = half end end }
			rawset(_G, "SecureActionButton_ShouldUseOnKeyDown", function() return onDown end)
			ns.TargetSlot = function() return 0, 1 end
			for _, down in ipairs({ true, false }) do
				half = down
				ns.button:GetScript("PreClick")(ns.button, "LeftButton", down)
			end
			assert.same({ onDown }, logged)
		end
		rawset(_G, "SecureActionButton_ShouldUseOnKeyDown", function() return false end)
	end)
	-- 281 of 404 log lines on one run were casts and errors no press of ours caused. A player's build has none of this.
	it("logs only the cast and the errors that follow a press", function()
		local ns = load()
		if not ns.workingEvents then return end
		local logged, now = {}, 100
		ns.module.log = { beta = function() end, working = function(event) logged[#logged + 1] = event end }
		rawset(_G, "GetTime", function() return now end)
		local function both()
			ns.workingEvents.UI_ERROR_MESSAGE(1, "")
			ns.workingEvents.UNIT_SPELLCAST_SUCCEEDED("player", nil, 1)
		end
		both()
		press(ns, false)
		both()
		assert.same({}, logged)
		press(ns, true)
		ns.workingEvents.UNIT_SPELLCAST_SUCCEEDED("party1", nil, 1)
		both()
		both()
		assert.same({ "game error", "spell cast" }, logged)
		press(ns, true)
		now = now + 11
		both()
		assert.equals(2, #logged)
	end)
	-- The seed misses items the game refuses, so one kept glowing however often it was pressed.
	it("learns an item the game refuses to disenchant", function()
		local ns, now, build = load(), 100, "71619"
		ns.db, ns.module.log, ns.RefreshItems = {}, { beta = function() end }, function() end
		rawset(_G, "GetTime", function() return now end)
		rawset(_G, "GetBuildInfo", function() return "1.60.1", build end)
		rawset(_G, "SPELL_FAILED_CANT_BE_DISENCHANTED", "refused")
		rawset(_G, "C_Container", { GetContainerItemID = function() return 1 end,
			GetContainerItemInfo = function() return { itemID = 1, isLocked = true } end })
		rawset(_G, "C_Item", { GetItemInfoInstant = function() return 1, nil, nil, nil, nil, 2 end })
		rawset(_G, "C_SpellBook", { IsSpellKnown = function(id) return id == 13262 end })
		local ActionFor = ns.ActionFor
		local function reason() return (select(2, ActionFor(0, 1))) end
		-- Any other error, and an answer too late to be ours, teach nothing.
		press(ns, true)
		ns.GameError(57, "Interrupted")
		now = now + 3
		ns.GameError(57, "refused")
		assert.equals("item busy", reason())
		press(ns, true)
		ns.GameError(57, "refused")
		assert.equals("no action for this item", reason())
		-- A new client build is asked again.
		build = "71700"
		assert.equals("item busy", reason())
	end)
	-- Test Marks paints stand-ins on items no spell is for. A cast from one would act on the wrong item.
	it("casts nothing for a Test Marks stand-in", function()
		local ns = load()
		local attributes = {}
		ns.button.SetAttribute = function(_, key, value) attributes[key] = value end
		ns.MarksOn = function() return true end
		ns.TargetSlot = function() return 0, 1 end
		ns.ActionFor = function() return { key = "test_disenchant", test = true, type = "spell", value = 13262 } end
		rawset(_G, "InCombatLockdown", function() return false end)
		pressKey(ns)
		assert.is_nil(attributes.type)
		assert.is_nil(attributes.spell)
	end)
end)

-- What the character holds: a fishing pole (item class 2, subclass 20) or a sword.
local POLE, SWORD = 6256, 25

-- The real ActionFor on one weapon in bag 0 slot 1 (a green of item level 20 unless the case says otherwise), on a
-- character that knows Disenchant.
local function disenchantPress(case)
	-- The client's number for epic, the one bag slots report.
	rawset(Enum, "ItemQuality", { Epic = 4 })
	rawset(_G, "ITEM_QUALITY_COLORS", { [4] = { color = {} } })
	local ns = load()
	ns.options = { allowEpics = case.allowEpics or false, allowItemSets = case.allowItemSets or false }
	rawset(_G, "C_Container", {
		GetContainerItemID = function() return case.id or 1 end,
		GetContainerItemInfo = function() return { itemID = case.id or 1, quality = case.quality or 2 } end,
		GetContainerItemEquipmentSetInfo = function() return case.equipmentSet or false end,
		GetContainerItemQuestInfo = function() return { isQuestItem = case.quest or false, questID = case.questID, isActive = false } end,
	})
	rawset(_G, "GetInventoryItemID", function(_, slot) return slot == INVSLOT_MAINHAND and (case.pole and POLE or SWORD) or nil end)
	rawset(_G, "C_Item", {
		GetItemInfoInstant = function(itemID)
			if itemID == POLE then return POLE, "", "", "INVTYPE_2HWEAPON", 1, 2, 20 end
			if itemID == SWORD then return SWORD, "", "", "INVTYPE_WEAPON", 1, 2, 7 end
			return itemID, "", "", case.worn or "INVTYPE_WEAPON", 1, case.class or 2, case.subclass or 7
		end,
		-- The client's return order. The item level is the 4th value, the item set the 16th.
		GetItemInfo = function()
			if case.unloaded then return nil end
			return "name", "link", case.quality or 2, case.level or 20, 1, "", "", 1, "", 1, 1, 2, 7, 1, 0, case.set, false, ""
		end,
	})
	local learned = not case.learnsLate
	rawset(_G, "C_SpellBook", { IsSpellKnown = function(spellID) return learned and spellID == ns.ACTIONS.disenchant.value end })
	-- The marks read the player before the press does.
	ns.ActionFor(0, 1)
	learned = true
	local attributes = {}
	ns.button.SetAttribute = function(_, key, value) attributes[key] = value end
	ns.MarksOn = function() return true end
	ns.TargetSlot = function() return 0, 1 end
	rawset(_G, "InCombatLockdown", function() return false end)
	pressKey(ns)
	return attributes.spell
end

-- The real ActionFor on a Golden Skeleton Key's lock (skill 125) for a character with no Pick Lock.
local function keyPress(case)
	local ns = load()
	local info = boxAPI({ item = 4636 }, { GetItemCount = function(itemID) return case.keys[itemID] and 1 or 0 end })
	rawset(_G, "C_Container", {
		GetContainerItemID = function() return 4636 end,
		GetContainerItemInfo = function() return info end,
		GetContainerItemEquipmentSetInfo = function() return false end,
	})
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
	ns.TargetSlot = function() return BOX_BAG, BOX_SLOT end
	rawset(_G, "InCombatLockdown", function() return false end)
	pressKey(ns)
	return attributes
end

-- A key the player can't use was offered, and chosen over one they could.
insulate("keys", function()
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
			local attributes = keyPress(case)
			assert.equals(case.item, attributes.item)
			-- The box the key goes to.
			assert.equals(case.item and BOX_BAG, attributes["target-bag"])
			assert.equals(case.item and BOX_SLOT, attributes["target-slot"])
		end)
	end
end)

-- The real ActionFor on a lockbox (skill 125) or scroll (rank 50) for a character that knows the case's spell.
local function skillAction(case)
	local ns = load()
	local info = boxAPI(case, { GetItemCount = function(itemID) return itemID == case.key and 1 or 0 end })
	info.hasLoot = ns.LOCKBOXES[case.item] ~= nil and not case.empty
	rawset(_G, "C_Container", {
		GetContainerItemID = function() return case.item end,
		GetContainerItemInfo = function() return info end,
		GetContainerItemEquipmentSetInfo = function() return false end,
	})
	rawset(_G, "C_SpellBook", { IsSpellKnown = function(spellID) return spellID == case.knows end })
	rawset(_G, "C_SkillInfo", { GetSkillLineInfoByID = function(skillLine)
		return skillLine == case.skill and { rank = case.rank, modifier = 0 }
			or skillLine == 164 and { rank = 300, modifier = 0 } or nil
	end })
	local action = ns.ActionFor(BOX_BAG, BOX_SLOT)
	return action and action.key, ns.awaited[case.item]
end

-- An item above the player's skill had no mark, and a greyed one must not hide a key that opens it.
insulate("skill too low", function()
	local PICK_LOCK, COMPREHEND, BOX, SCROLL = 1804, 1296017, 4636, 213543
	for _, case in ipairs({
		{ "greys a lockbox", item = BOX, knows = PICK_LOCK, skill = 633, rank = 124, action = "greyed" },
		{ "picks a lockbox at its skill", item = BOX, knows = PICK_LOCK, skill = 633, rank = 125, action = "pickLock" },
		{ "uses a key before greying a lockbox", item = BOX, knows = PICK_LOCK, skill = 633, rank = 124, key = 15870, action = "key" },
		{ "leaves a lockbox unmarked without Pick Lock", item = BOX },
		{ "opens a lockbox that is already picked", item = BOX, knows = PICK_LOCK, skill = 633, rank = 300, key = 15870, opened = true,
			action = "open" },
		{ "leaves a picked lockbox with nothing in it", item = BOX, knows = PICK_LOCK, skill = 633, rank = 300, opened = true, empty = true },
		-- Read before the game has loaded the box, its tooltip has no line for the lock.
		{ "waits for a lockbox the game has not loaded", item = BOX, knows = PICK_LOCK, skill = 633, rank = 300, unloaded = true, waits = true },
		{ "greys a scroll", item = SCROLL, knows = COMPREHEND, skill = 3012, rank = 49, action = "greyed" },
		{ "comprehends a scroll at its rank", item = SCROLL, knows = COMPREHEND, skill = 3012, rank = 50, action = "comprehend" },
		{ "leaves a scroll unmarked without Comprehend Scroll", item = SCROLL },
	}) do
		it(case[1], function()
			local action, waits = skillAction(case)
			assert.equals(case.action, action)
			assert.equals(case.waits, waits)
		end)
	end
end)

-- The real press on an item with loot in it. Returns the slot the secure button uses.
insulate("Open", function()
	local CLAM, BOX, PICK_LOCK = 5523, 4636, 1804
	for _, case in ipairs({
		{ "opens a clam with no spell known", item = CLAM, opened = true, uses = "2 7" },
		{ "opens a lockbox once it is picked", item = BOX, opened = true, knows = PICK_LOCK, uses = "2 7" },
		-- The game marks a locked box as one that opens too.
		{ "picks a lockbox that is still locked", item = BOX, knows = PICK_LOCK },
		{ "leaves a locked box with no way to unlock it", item = BOX },
		{ "leaves a locked box the seed does not know", item = CLAM },
		{ "leaves an item the game is busy with", item = CLAM, opened = true, busy = true },
		{ "leaves an item in an equipment set", item = CLAM, opened = true, equipmentSet = true },
		-- The game sells, banks, mails or trades a used item while one of these is open.
		{ "opens nothing at a vendor", item = CLAM, opened = true, window = "MerchantFrame" },
		{ "opens nothing at a bank", item = CLAM, opened = true, window = "BankFrame" },
		{ "opens nothing at a guild bank", item = CLAM, opened = true, window = "GuildBankFrame" },
		{ "opens nothing at a mailbox", item = CLAM, opened = true, window = "MailFrame" },
		{ "opens nothing in a trade", item = CLAM, opened = true, window = "TradeFrame" },
	}) do
		it(case[1], function()
			local ns, attributes = load(), {}
			local info = boxAPI(case, { GetItemCount = function() return 0 end })
			info.isLocked = case.busy or false
			for name, value in pairs({
				C_Container = { GetContainerItemID = function() return case.item end,
					GetContainerItemInfo = function() return info end,
					GetContainerItemEquipmentSetInfo = function() return case.equipmentSet or false end },
				C_SpellBook = { IsSpellKnown = function(spellID) return spellID == case.knows end },
				C_SkillInfo = { GetSkillLineInfoByID = function() return { rank = 300, modifier = 0 } end },
				InCombatLockdown = function() return false end,
			}) do rawset(_G, name, value) end
			ns.button.SetAttribute = function(_, key, value) attributes[key] = value end
			ns.MarksOn = function() return true end
			ns.TargetSlot = function() return BOX_BAG, BOX_SLOT end
			openWindow = case.window
			pressKey(ns)
			openWindow = nil
			assert.same({}, client.errors)
			assert.equals(case.uses, attributes.item)
			local picks = not case.uses and case.knows or nil
			assert.equals(case.uses and "item" or picks and "spell" or nil, attributes.type)
			assert.equals(picks, attributes.spell)
			assert.equals(picks and BOX_BAG, attributes["target-bag"])
			assert.equals(picks and BOX_SLOT, attributes["target-slot"])
		end)
	end
end)

-- Each read of a lock builds the item's tooltip, 0.8 ms on the Deck. Six clams made each bag change a slow frame.
-- One item after another in one slot. Each read says which item is there and whether it is locked.
insulate("the lock on an item with loot", function()
	local CLAM, BOX, PICK_LOCK = 5523, 4636, 1804
	for _, case in ipairs({
		{ "is read once on an item that opens", item = CLAM, reads = { { "a" }, { "a" }, { "a" } }, tooltips = 1,
			actions = { "open", "open", "open" } },
		{ "is read on the next item in the slot", item = CLAM, reads = { { "a" }, { "b", locked = true } }, tooltips = 2,
			actions = { "open", "none" } },
		{ "is read again while it holds", item = CLAM, reads = { { "a", locked = true }, { "a" } }, tooltips = 2,
			actions = { "none", "open" } },
		-- Just after login a box could show no lock yet.
		{ "is read each time on a lockbox", item = BOX, reads = { { "a" }, { "a", locked = true } }, tooltips = 2,
			actions = { "open", "pickLock" } },
	}) do
		it(case[1], function()
			local ns, box, tooltips, found = load(), { item = case.item }, 0, {}
			local info = boxAPI(box, { GetItemCount = function() return 0 end, GetItemGUID = function() return box.guid end })
			local tooltip = C_TooltipInfo.GetBagItem
			for name, value in pairs({
				C_TooltipInfo = { GetBagItem = function(bag, slot)
					tooltips = tooltips + 1
					return tooltip(bag, slot)
				end },
				C_Container = { GetContainerItemID = function() return case.item end, GetContainerItemInfo = function() return info end,
					GetContainerItemEquipmentSetInfo = function() return false end },
				C_SpellBook = { IsSpellKnown = function(spellID) return spellID == PICK_LOCK end },
				C_SkillInfo = { GetSkillLineInfoByID = function() return { rank = 300, modifier = 0 } end },
			}) do rawset(_G, name, value) end
			for _, read in ipairs(case.reads) do
				box.guid, box.opened = read[1], not read.locked
				local action = ns.ActionFor(BOX_BAG, BOX_SLOT)
				found[#found + 1] = action and action.key or "none"
			end
			assert.same(case.actions, found)
			assert.equals(case.tooltips, tooltips)
		end)
	end
end)

-- Disenchanting can't be undone. A refused item is never cast on.
insulate("Disenchant", function()
	for _, case in ipairs({
		{ "casts on a weapon in the game's item levels", spell = 13262 },
		-- Fails if a press answers from the spells the last marks pass read.
		{ "reads the player again at each press", learnsLate = true, spell = 13262 },
		{ "refuses a weapon below the lowest item level", level = 4 },
		{ "refuses a weapon above the highest item level", level = 100 },
		-- The game refuses these, one alone in the seed and one inside a run.
		{ "refuses an item the game never disenchants", id = 268484 },
		{ "refuses an item inside a run of them", id = 11288 },
		{ "casts on the item after a run of them", id = 11290, spell = 13262 },
		{ "refuses a quest item", quest = true },
		{ "refuses an item that starts a quest", questID = 7810 },
		{ "refuses an item whose data has not loaded", unloaded = true },
		{ "refuses an equipment set item with both options on", equipmentSet = true, allowEpics = true, allowItemSets = true },
		-- The usual weapons wait in the bags while a fishing pole is on, and glowed there.
		{ "refuses a weapon while a fishing pole is on", pole = true },
		{ "refuses a two-handed weapon while a fishing pole is on", pole = true, worn = "INVTYPE_2HWEAPON", subclass = 8 },
		{ "refuses a shield while a fishing pole is on", pole = true, class = 4, worn = "INVTYPE_SHIELD", subclass = 6 },
		{ "refuses a held item while a fishing pole is on", pole = true, class = 4, worn = "INVTYPE_HOLDABLE", subclass = 0 },
		{ "casts on other armor while a fishing pole is on", pole = true, class = 4, worn = "INVTYPE_CHEST", subclass = 1, spell = 13262 },
		{ "refuses a fishing pole put away", worn = "INVTYPE_2HWEAPON", subclass = 20 },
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

-- A binding change runs Blizzard's UPDATE_BINDINGS handlers inside the code that made it. The pad keys are asked of the
-- owner frame's state, whose snippet makes the call.
insulate("pad keys", function()
	local ITEM, BAG = "ButtonContext_ContainerFrameItemButton", "ButtonContext_OpenBagDropdownSettings"
	-- Runs the module with the cursor on context, then one footer refresh. Returns the state and the keys the refresh
	-- bound again, each as key = button and mouse button, from the frame's real snippet.
	local function run(case)
		local real, state, called, kept = CreateFrame, {}, {}, {}
		local retaken
		rawset(_G, "CreateFrame", function(kind, name, parent, template, ...)
			local frame = real(kind, name, parent, template, ...)
			if template == "SecureHandlerStateTemplate" then
				frame.SetAttribute = function(_, key, value) state[key] = value end
				frame.Execute = function()
					retaken = {}
					local self = { GetAttribute = function(_, key) return state[key] end,
						SetBindingClick = function(_, _, key, button, mouseButton)
							retaken[key] = button .. " " .. (mouseButton or "LeftButton")
						end }
					-- The client runs a snippet with self as the frame.
					assert(loadstring("local self = ...\n" .. state._retake))(self)
				end
			end
			return frame
		end)
		local ns = load()
		rawset(_G, "CreateFrame", real)
		ns.db, ns.options = {}, {}
		ns.BagsOpen = function() return not case.closed end
		ns.TakeoverOn = function() return case.takeover or false end
		local footer = { Refresh = function() end }
		-- The cursor's button, the bag frame's portrait or another, by its parent.
		local frame = {}
		local current = { buttonContext = case.context, IsForbidden = function() return false end, GetParent = function() return frame end,
			IsVisible = function() return true end, GetBagID = function() return 0 end, GetID = function() return 1 end,
			IsExtended = not case.bank and function() return false end or nil }
		if case.portrait then frame.PortraitButton = current end
		for name, value in pairs({
			SetOverrideBindingClick = function() called[#called + 1] = "SetOverrideBindingClick" end,
			ClearOverrideBindings = function() called[#called + 1] = "ClearOverrideBindings" end,
			InputUtil = { IsGamepadUIEnabled = function() return true end },
			InCombatLockdown = function() return false end,
			SmartNavigation = { SelectButton = function() end, RegisterCallback = function() end,
				GetCurrentButtonContext = function() return case.context end,
				GetCurrentButton = function() return current end },
			ContainerFrameCombinedBags = { gamepadFooter = footer, IsShown = function() return not case.closed end },
			-- The client's hook on a method. The method first, then the hook. A global function's hook is not modeled.
			hooksecurefunc = function(target, method, hook)
				if type(target) == "string" then
					return
				end
				local first = target[method]
				target[method] = function(...) first(...) hook(...) end
			end,
		}) do
			kept[name] = rawget(_G, name) or false
			rawset(_G, name, value)
		end
		client.Fire("PLAYER_LOGIN")
		if case.vendor then client.Fire("MERCHANT_SHOW") end
		SmartNavigation:SelectButton()
		retaken = nil
		footer:Refresh()
		for name, value in pairs(kept) do rawset(_G, name, value or nil) end
		assert.same({}, client.errors)
		-- Fails if addon code calls a binding function itself.
		assert.same({}, called)
		return state["state-pad"], retaken
	end
	for _, case in ipairs({
		{ "give the right stick to the takeover on a bag item", context = ITEM, pad = "bags" },
		{ "add A while the takeover lasts", context = ITEM, takeover = true, pad = "takeover" },
		{ "are let go as the bags close", context = ITEM, closed = true, pad = "none" },
		-- X on a dimmed bag button collapsed the bag during the takeover.
		{ "take every face button on a bag button in the takeover", context = BAG, takeover = true, pad = "takeover" },
		{ "leave a bag button to Blizzard outside the takeover", context = BAG, pad = "bags" },
		-- Y on the portrait opens Blizzard's cleanup and bag settings.
		{ "leave the bag frame's portrait to Blizzard in the takeover", context = BAG, portrait = true, takeover = true,
			pad = "bags" },
		-- Another window beside the bags may bind the right stick press itself.
		{ "leave both to Blizzard outside the bags", context = nil, takeover = true, pad = "none" },
		-- From client 1.60.2 a bank item carries the same mark as a bag item.
		{ "leave a bank item to Blizzard in the takeover", context = "ButtonContext_ItemButton", bank = true, takeover = true,
			pad = "none" },
		-- A vendor's bags belong to the module that sells.
		{ "leave every key to Blizzard while a vendor is open", context = ITEM, vendor = true, pad = "none" },
	}) do
		it(case[1], function()
			assert.equals(case.pad, (run(case)))
		end)
	end
	-- The footer bound A back to pick-up after each bag update, so A picked up the next item after a Disenchant.
	it("are taken back after the bags' footer binds its own", function()
		local _, retaken = run({ context = ITEM, takeover = true })
		assert.same({ [GAMEPAD_STICK_RIGHT_PRESS] = "OmniadjustorMarksButton Takeover",
			[GAMEPAD_FACE_BOTTOM] = "OmniadjustorButton LeftButton",
			[GAMEPAD_FACE_LEFT] = "OmniadjustorMarksButton Blocked",
			[GAMEPAD_FACE_TOP] = "OmniadjustorMarksButton Blocked" }, retaken)
	end)
end)

-- The marks binding clicked a button that no longer existed, so the marks key did nothing on any device.
insulate("marks key", function()
	it("clicks a button that toggles the marks", function()
		local real, named = CreateFrame, {}
		rawset(_G, "CreateFrame", function(kind, name, ...)
			local frame = real(kind, name, ...)
			if name then named[name] = frame end
			return frame
		end)
		local ns = load()
		rawset(_G, "CreateFrame", real)
		local toggled = 0
		ns.ToggleMarks = function() toggled = toggled + 1 end
		-- The stand-in client keeps no globals for named frames, so the name the binding clicks is looked up here.
		local marks = named[ns.MARKS_BUTTON_NAME]
		assert.is_truthy(marks)
		marks:GetScript("OnClick")(marks, "LeftButton", true)
		assert.equals(1, toggled)
	end)
	-- X and Y click the same button in the takeover, and must do nothing.
	it("does nothing for the takeover's blocked keys", function()
		local real, named = CreateFrame, {}
		rawset(_G, "CreateFrame", function(kind, name, ...)
			local frame = real(kind, name, ...)
			if name then named[name] = frame end
			return frame
		end)
		local ns = load()
		rawset(_G, "CreateFrame", real)
		local toggled = 0
		ns.ToggleMarks = function() toggled = toggled + 1 end
		local marks = named[ns.MARKS_BUTTON_NAME]
		marks:GetScript("OnClick")(marks, "Blocked", true)
		assert.equals(0, toggled)
		assert.is_false(ns.TakeoverOn())
	end)
end)

-- Blizzard's IsAnyBagOpen builds its bag frame list on first use. Built first from addon code at login, the list was
-- tainted and the gamepad UI's next press was blocked.
insulate("login", function()
	it("never asks Blizzard's bag functions whether a bag is open", function()
		local ns, asked, kept = load(), {}, {}
		ns.db, ns.options = {}, {}
		for name, value in pairs({
			IsAnyBagOpen = function() asked[#asked + 1] = "IsAnyBagOpen" end,
			IsBagOpen = function() asked[#asked + 1] = "IsBagOpen" end,
			ContainerFrameUtil_EnumerateContainerFrames = function() asked[#asked + 1] = "Enumerate" return ipairs({}) end,
			ContainerFrameCombinedBags = { IsShown = function() return false end },
			ContainerFrameContainer = { ContainerFrames = { { IsShown = function() return false end } } },
			InputUtil = { IsGamepadUIEnabled = function() return true end },
			InCombatLockdown = function() return false end,
		}) do
			kept[name] = rawget(_G, name) or false
			rawset(_G, name, value)
		end
		client.Fire("PLAYER_LOGIN")
		client.Fire("INPUT_DEVICE_INTERFACE_TRANSITION")
		for name, value in pairs(kept) do rawset(_G, name, value or nil) end
		-- An error would end the login path before it reached the bag code.
		assert.same({}, client.errors)
		-- Fails if the login path calls one of Blizzard's bag queries.
		assert.same({}, asked)
	end)
end)

-- The takeover. With the bags open, keyboard and mouse enter it by holding Alt (or, with Press to Toggle, by pressing
-- Ctrl and Alt together), and a left click on a valid item acts on it.
local function item(slot)
	return { buttonContext = "ButtonContext_ContainerFrameItemButton", IsForbidden = function() return false end,
		IsExtended = function() return false end,
		IsVisible = function() return true end, GetBagID = function() return 0 end, GetID = function() return slot end,
		GetFrameStrata = function() return "MEDIUM" end, GetFrameLevel = function() return 1 end,
		GetSize = function() return 37, 37 end, GetEffectiveScale = function() return 1 end,
		BagIndicator = { SetAlpha = function(self, alpha) self.alpha = alpha end } }
end

-- Loads the addon and keeps what the takeover's own button asks of the client: the clicks it hears, and its attributes.
local function loadClicker()
	local real, clicks, attributes = CreateFrame, {}, {}
	rawset(_G, "CreateFrame", function(kind, name, parent, template, ...)
		local frame = real(kind, name, parent, template, ...)
		if template == "SecureActionButtonTemplate" and not name then
			frame.RegisterForClicks = function(_, ...)
				for _, click in ipairs({ ... }) do clicks[click] = true end
			end
			frame.SetAttribute = function(_, key, value) attributes[key] = value end
		end
		return frame
	end)
	local ns = load()
	rawset(_G, "CreateFrame", real)
	return ns, clicks, attributes
end

-- One mouse click as the client sends it. The button gets only the halves it asked for, and the template acts on one of
-- them (SecureTemplates.lua, SecureActionButton_OnClick). Returns what each half that acted had set.
local function clickMouse(ns, clicks, attributes, whileHeld)
	local acted = {}
	for _, half in ipairs({ "LeftButtonDown", "LeftButtonUp" }) do
		local down = half == "LeftButtonDown"
		if clicks[half] then
			ns.clicker:GetScript("PreClick")(ns.clicker, "LeftButton", down)
			if down == attributes.useOnKeyDown and attributes.type then
				acted[#acted + 1] = { type = attributes.type, spell = attributes.spell, ["target-bag"] = attributes["target-bag"],
					["target-slot"] = attributes["target-slot"] }
			end
			ns.clicker:GetScript("PostClick")(ns.clicker, "LeftButton", down)
		end
		if down and whileHeld then whileHeld() end
	end
	return acted
end

local function takeoverCase(case)
	local ns, clicks, attributes = loadClicker()
	ns.options, ns.db = { takeoverToggle = case.toggle or false }, {}
	local shown = false
	ns.clicker.Show = function() shown = true end
	ns.clicker.Hide = function() shown = false end
	ns.clicker.IsShown = function() return shown end
	ns.RefreshMarks = function() end
	local hovered = item(3)
	rawset(_G, "ContainerFrameCombinedBags", { IsShown = function() return case.bagsOpen ~= false end,
		EnumerateValidItems = function() return ipairs({ item(1), hovered }) end })
	rawset(_G, "ContainerFrameContainer", { ContainerFrames = {} })
	ns.toolkit.IsGamepadUI = function() return case.gamepad or false end
	-- Slot 3 is the hovered item. Slot 1 is another item in the same bag, with case.other's action.
	ns.ActionFor = function(_, slot) if slot == 3 then return case.action end return case.other end
	rawset(_G, "InCombatLockdown", function() return case.combat or false end)
	local alt, ctrl = false, false
	rawset(_G, "IsAltKeyDown", function() return alt end)
	rawset(_G, "IsControlKeyDown", function() return ctrl end)
	ns.hovered = hovered
	-- Through the real event, as the client sends it. One key per event, with 1 down or 0 up.
	local function keys(a, c)
		if a ~= alt then
			alt = a
			client.Fire("MODIFIER_STATE_CHANGED", "LALT", a and 1 or 0)
		end
		if c ~= ctrl then
			ctrl = c
			client.Fire("MODIFIER_STATE_CHANGED", "LCTRL", c and 1 or 0)
		end
	end
	local result = {}
	if case.toggle then
		keys(false, true)
		keys(true, true)
		keys(false, false)
	else
		keys(true, false)
	end
	result.on, result.shown, result.told = ns.TakeoverOn(), shown, ns.db.takeoverTold
	if shown and not case.noClick then
		-- The bag closes, or Blizzard gives the button to another slot, while Alt is still held.
		if case.closed then hovered.IsVisible = function() return false end end
		if case.reused then hovered.GetID = function() return 5 end end
		-- Alt let go outside the game window sends no event.
		if case.altLost then alt = false end
		local held = "first"
		rawset(_G, "ItemLocation", { CreateFromBagAndSlot = function(_, _, slot) return slot end })
		rawset(_G, "C_Item", { GetItemGUID = function(slot) return held .. slot end })
		result.acted = clickMouse(ns, clicks, attributes, function()
			if case.swapped then held = "second" end
			if case.altLostHeld then alt = false end
			result.onWhileHeld = ns.TakeoverOn()
		end)
		result.onAfterClick = ns.TakeoverOn()
	end
	if case.useKey then
		local set = {}
		ns.button.SetAttribute = function(_, key, value) set[key] = value end
		rawset(_G, "ItemLocation", { CreateFromBagAndSlot = function(_, _, slot) return slot end })
		rawset(_G, "C_Item", { GetItemGUID = function(slot) return "item" .. slot end })
		if case.marks then ns.ToggleMarks() end
		alt = not case.useKey.altLost
		pressKey(ns)
		result.keySpell, result.onAfterKey = set.spell, ns.TakeoverOn()
	end
	keys(false, false)
	result.onAfterRelease = ns.TakeoverOn()
	return result
end

insulate("takeover", function()
	it("holding Alt starts it and releasing Alt ends it", function()
		local ns = load()
		local result = takeoverCase({ action = ns.ACTIONS.disenchant })
		assert.is_true(result.on)
		assert.is_false(result.onAfterRelease)
	end)
	-- Fails if the first takeover says nothing, or the line is said where none starts.
	it("says its line the first time it starts", function()
		local ns = load()
		assert.is_true(takeoverCase({ action = ns.ACTIONS.disenchant }).told)
		assert.is_nil(takeoverCase({ action = false }).told)
	end)
	-- Fails if Press to Toggle ends the takeover as the keys come up, or never starts it.
	it("with Press to Toggle, Ctrl and Alt together start it and it stays", function()
		local ns = load()
		local result = takeoverCase({ action = ns.ACTIONS.disenchant, toggle = true })
		assert.is_true(result.on)
		assert.is_true(result.onAfterRelease)
	end)
	-- Fails if a click on the item under the mouse acts on some other item, or on nothing.
	it("a click casts the valid item's action on that item", function()
		local ns = load()
		local result = takeoverCase({ action = ns.ACTIONS.disenchant })
		assert.same({ { type = "spell", spell = ns.ACTIONS.disenchant.value, ["target-bag"] = 0, ["target-slot"] = 3 } }, result.acted)
	end)
	-- Each row fails if a click casts on a slot the button no longer shows.
	for _, case in ipairs({ { "a click after the bag closes casts nothing", { closed = true } },
		{ "a click after the button moves to another slot casts nothing", { reused = true } },
		-- The release acted on whatever item was in the slot by then.
		{ "a click held while another item comes into the slot casts nothing", { swapped = true } },
		{ "a click with Alt let go unseen while it is held casts nothing", { altLostHeld = true } },
		{ "a click with Alt let go unseen casts nothing", { altLost = true } } }) do
		it(case[1], function()
			local ns = load()
			case[2].action = ns.ACTIONS.disenchant
			local result = takeoverCase(case[2])
			assert.same({}, client.errors)
			assert.same({}, result.acted)
			-- A lost Alt also ends the takeover it left on, once the click is over.
			assert.is_true(result.onWhileHeld)
			assert.equals(not (case[2].altLost or case[2].altLostHeld), result.onAfterClick)
		end)
	end
	-- The use key acted in a dimmed view whose Alt was let go outside the game window. A click there does nothing.
	for _, case in ipairs({ { "the use key acts while Alt is held", { useKey = {} }, acts = true, on = true },
		{ "the use key with Alt let go unseen casts nothing", { useKey = { altLost = true } } },
		{ "the use key with Alt let go unseen acts on marks the marks key had on", { useKey = { altLost = true }, marks = true }, acts = true },
	}) do
		it(case[1], function()
			local ns = load()
			case[2].action, case[2].noClick = ns.ACTIONS.disenchant, true
			local result = takeoverCase(case[2])
			assert.same({}, client.errors)
			assert.equals(case.acts and ns.ACTIONS.disenchant.value or nil, result.keySpell)
			assert.equals(case.on or false, result.onAfterKey)
		end)
	end
	-- With Cast on Key Down on, the click destroyed the item on the press, with no sliding off to cancel.
	it("a click acts on release, whatever Cast on Key Down says", function()
		local _, clicks, attributes = loadClicker()
		assert.is_true(clicks.LeftButtonUp)
		assert.is_false(attributes.useOnKeyDown)
	end)
	-- Each row fails if our button lies over an item the takeover must leave disabled, or the takeover starts where it must not.
	for _, case in ipairs({
		{ "an item with no action takes no click", { action = false, other = "disenchant" }, true },
		{ "a grey item takes no click", { action = { greyed = true }, other = "disenchant" }, true },
		{ "nothing starts when no item has an action", { action = false }, false },
		{ "nothing starts when every action is grey", { action = { greyed = true }, other = { greyed = true } }, false },
		{ "nothing starts in combat", { combat = true }, false },
		{ "nothing starts with the bags closed", { bagsOpen = false }, false },
		{ "nothing starts on the controller", { gamepad = true }, false },
	}) do
		it(case[1], function()
			local ns = load()
			local opts = case[2]
			if opts.action == nil then opts.action = ns.ACTIONS.disenchant end
			if opts.other == "disenchant" then opts.other = ns.ACTIONS.disenchant end
			local result = takeoverCase(opts)
			assert.is_false(result.shown)
			assert.equals(case[3], result.on)
		end)
	end
end)

-- A controller press on slot 2 of a bag of greens, one row of slots, and what became of it. Returns the slot the cursor
-- is on, through the real action rules. Slot 3 is a blue. Slot 4 is an epic, which the options leave out.
insulate("next item", function()
	-- The bag, its buttons and the addon, with the item functions the rules read. more: a case's own globals.
	local function bagOfGreens(case, more)
		rawset(Enum, "ItemQuality", { Epic = 4 })
		rawset(_G, "ITEM_QUALITY_COLORS", { [4] = { color = {} } })
		local ns = load()
		ns.options, ns.db, ns.RefreshMarks = {}, {}, function() end
		local bag, buttons = {}, {}
		for slot = 1, 4 do
			bag[slot] = { itemID = slot, quality = math.max(slot, 2) }
			buttons[slot] = item(slot)
			buttons[slot].GetTop, buttons[slot].GetLeft = function() return 0 end, function() return slot end
		end
		for _, slot in ipairs(case.empty or {}) do bag[slot] = nil end
		for _, slot in ipairs(case.loots or {}) do bag[slot].hasLoot = true end
		for name, value in pairs({
			C_Container = { GetContainerItemID = function(_, slot) return bag[slot] and bag[slot].itemID end,
				GetContainerItemInfo = function(_, slot) return bag[slot] end,
				GetContainerItemEquipmentSetInfo = function() return false end,
				GetContainerItemQuestInfo = function() return {} end },
			C_TooltipInfo = { GetBagItem = function() return { lines = {} } end },
			ItemLocation = { CreateFromBagAndSlot = function(_, _, slot) return slot end },
			C_Item = { IsItemDataCachedByID = function() return true end, GetItemGUID = function(slot) return "item" .. slot end,
				GetItemInfoInstant = function() return 1, nil, nil, nil, nil, 2 end,
				GetItemInfo = function() return "name", "link", 2, 20, 1, "", "", 1, "", 1, 1, 2, 7, 1, 0, nil, false, "" end },
			C_SpellBook = { IsSpellKnown = function(id) return id == 13262 end },
			InCombatLockdown = function() return false end,
			ContainerFrameCombinedBags = { IsShown = function() return true end, EnumerateValidItems = function() return ipairs(buttons) end },
			ContainerFrameContainer = { ContainerFrames = {} },
		}) do rawset(_G, name, value) end
		for name, value in pairs(more) do rawset(_G, name, value) end
		ns.toolkit.IsGamepadUI = function() return true end
		return ns, bag, buttons
	end
	local function cursorAfter(case)
		local current
		local ns, bag, buttons = bagOfGreens(case, { SmartNavigation = { GetCurrentButton = function() return current end,
			SetTargetButtonForFrame = function(_, _, button) current = button end } })
		current = buttons[2]
		ns.MarkTakeover(true)
		pressKey(ns)
		if case.moved then current = buttons[case.moved] end
		if case.cast then client.Fire(case.cast, "player", "guid", 13262) end
		if case.refused then ns.db.refused = { [2] = select(2, GetBuildInfo()) } end
		if case.held then bag[2].isLocked = true elseif not case.stays then bag[2] = nil end
		if case.loot then client.Fire("LOOT_READY", true) client.Fire("LOOT_CLOSED") else ns.MoveOn() end
		assert.same({}, client.errors)
		return current:GetID()
	end
	for _, case in ipairs({
		{ "is the one after the item that is done", slot = 3 },
		{ "is the first again after the last", empty = { 3 }, slot = 1 },
		-- Pressing one button over and over would have destroyed an epic the options keep.
		{ "is never one the options leave out", empty = { 1, 3 }, slot = 2 },
		{ "waits while the game holds the item", held = true, slot = 2 },
		{ "waits while its item is still there", stays = true, slot = 2 },
		-- The item sold or moved long after a failed cast took the cursor along.
		{ "never comes after a cast that failed", cast = "UNIT_SPELLCAST_FAILED", slot = 2 },
		{ "never comes after a cast that failed quietly", cast = "UNIT_SPELLCAST_FAILED_QUIET", slot = 2 },
		{ "never comes after a cast cut short", cast = "UNIT_SPELLCAST_INTERRUPTED", slot = 2 },
		{ "comes once the game refuses the item for good", cast = "UNIT_SPELLCAST_FAILED", stays = true, refused = true, slot = 3 },
		-- The game takes a disenchanted item out of its slot up to a second after its loot.
		{ "comes once a Disenchant's loot is over, with the item still held", cast = "UNIT_SPELLCAST_SUCCEEDED", held = true, loot = true,
			slot = 3 },
		-- Sooner, a press could start the next cast while this loot was still on its way.
		{ "waits for the loot of a Disenchant that landed", cast = "UNIT_SPELLCAST_SUCCEEDED", held = true, slot = 2 },
		{ "never comes with other loot before the cast lands", held = true, loot = true, slot = 2 },
		{ "leaves a cursor the player moved", moved = 1, slot = 1 },
		-- Opening one clam after another would have gone on to disenchant the green beside them.
		{ "is the next to open after one is opened, past an item to disenchant", loots = { 2, 4 }, slot = 4 },
		{ "stops once nothing is left to open", loots = { 2 }, slot = 2 },
		{ "stays on a stack until its last one is opened", loots = { 2, 4 }, stays = true, slot = 2 },
	}) do
		it(case[1], function() assert.equals(case.slot, cursorAfter(case)) end)
	end
	-- Deck: the cursor went to the next item, off to the loot window, and back again. Each case is one press on slot 2, from
	-- the cast to the bags having the controller back. The path is every button the cursor was put on, L the loot window's and
	-- P the bags' portrait.
	local function cursorPath(case)
		local path, kept, callbacks, attributes = {}, {}, {}, {}
		local nav, manager, lootShown, hides, reads = { infos = {} }, {}, false, 0, 0
		-- Blizzard's cursor as far as this needs it (SmartNavigation.lua, SetActiveFrame, SelectFirstButton, HideCursor).
		function nav:GetCurrentButton() return self.current end
		function nav:GetCurrentButtonContext() return self.current and self.current.buttonContext end
		function nav.RegisterCallback() end
		function nav:SelectButton(button)
			if not self.active or button == self.current then return end
			self.current = button
			if button then path[#path + 1] = button.name or button:GetID() end
		end
		function nav:HideCursor()
			hides = hides + 1
			self:SelectButton(nil)
		end
		function nav:SetTargetButtonForFrame(frame, button)
			self.infos[frame].target = button
			if self.active == self.infos[frame] and button then self:SelectButton(button) end
		end
		local function Activate(frame)
			if nav.active then nav.active.last = nav.current end
			nav:SelectButton(nil)
			nav.active = frame and nav.infos[frame]
			if frame then nav:SelectButton(nav.active.last or nav.active.target) end
		end
		-- And its manager (FrameControlsManager.lua, FocusFrame, SetUIFocusState).
		function manager:GetActiveFrame() return self.active end
		local function Focus(frame)
			if manager.active and manager.active.gamepadFooter then manager.active.gamepadFooter:HideAndDeactivateBindings() end
			manager.active, manager.isUIFocused = frame or manager.active, frame ~= nil
			Activate(frame)
			callbacks["Gamepad.RefreshFrameFocus"]()
		end
		function manager:FrameHidden() self.active = nil end
		function manager:FrameShown(frame) Focus(frame) end
		local bags = { IsShown = function() return true end, shownSlots = 4,
			gamepadFooter = { Refresh = function() end, HideAndDeactivateBindings = function() end } }
		local loot = { IsShown = function() return lootShown end, acquiredFromItem = case.loots ~= nil }
		local globals = { SmartNavigation = nav, LootFrame = loot, GamepadMode = { FrameControlsManager = manager },
			EventRegistry = { RegisterCallback = function(_, event, fn) callbacks[event] = fn end, UnregisterCallback = function() end },
			hooksecurefunc = function(owner, name, fn)
				if type(owner) == "string" then return end
				local first = owner[name]
				owner[name] = function(...) first(...) fn(...) end
			end }
		for name in pairs(globals) do kept[name] = rawget(_G, name) or false end
		local ns, bag, buttons = bagOfGreens(case, globals)
		bags.EnumerateValidItems = function() return ipairs(buttons) end
		rawset(_G, "ContainerFrameCombinedBags", bags)
		local lootButton = { name = "L", IsForbidden = function() return false end, GetParent = function() end }
		local portrait = { name = "P", IsForbidden = lootButton.IsForbidden, GetParent = function() return bags end }
		bags.PortraitButton = portrait
		nav.infos[bags], nav.infos[loot] = { last = buttons[2] }, { target = lootButton }
		for _, button in ipairs(buttons) do button.GetParent = function() return bags end end
		client.Fire("PLAYER_LOGIN")
		ns.options, ns.RefreshMarks = {}, function() end
		ns.RefreshItems = function() reads = reads + 1 end
		Focus(bags)
		if case.normal then ns.ToggleMarks() else ns.MarkTakeover(true) end
		local function Press()
			pressKey(ns)
		end
		ns.button.SetAttribute = function(_, key, value) attributes[key] = value end
		local function Gone(when)
			if case.gone == when then
				bag[2] = nil
				client.Fire("BAG_UPDATE_DELAYED")
				nextFrame()
			end
		end
		Press()
		if case.moved then nav:SelectButton(buttons[case.moved]) end
		if not case.loots then client.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 13262) end
		if not case.other then client.Fire("LOOT_READY", true) end
		nextFrame()
		local function Refused()
			Press()
			assert.is_nil(attributes.type)
		end
		if case.again then Refused() end
		Gone("before the window")
		if not case.windowless then
			lootShown = not case.other
			Focus(loot)
			nextFrame()
			Gone("in the window")
			if case.back then
				Focus(bags)
				Refused()
			end
		end
		if case.other then Focus(bags) else client.Fire("LOOT_CLOSED") end
		if lootShown then
			lootShown = false
			if not case.back then Focus(loot.acquiredFromItem and bags or nil) end
			callbacks["LootFrame.Hide"]()
		end
		nextFrame()
		Gone("after the window")
		if case.corpse then
			client.Fire("LOOT_READY", true)
			Press()
			assert.equals("item", attributes.type)
		end
		if case.sorted then
			nav:SelectButton(portrait)
			bag[2] = nil
			client.Fire("BAG_UPDATE_DELAYED")
			nextFrame()
		end
		for name, value in pairs(kept) do rawset(_G, name, value or nil) end
		assert.same({}, client.errors)
		return table.concat(path, " "), hides, reads
	end
	for _, case in ipairs({
		{ "is where the bags come back from a Disenchant's loot, in one move", gone = "after the window", path = "2 L 3" },
		{ "is one move with the item gone before the loot window opens", gone = "before the window", path = "2 L 3" },
		{ "is one move with no loot window", windowless = true, gone = "after the window", path = "2 3", hides = 0 },
		{ "is one move from a clam", loots = { 2, 3 }, gone = "in the window", path = "2 L 3" },
		{ "is one move from a clam gone before its loot window opens", loots = { 2, 3 }, gone = "before the window", path = "2 L 3" },
		{ "never comes while a stack has more to open", loots = { 2, 3 }, path = "2 L 2" },
		{ "never comes with nothing left, and the bags come back on the item", empty = { 1, 3 }, path = "2 L 2" },
		{ "leaves the bags to come back where the player moved the cursor", moved = 1, path = "2 1 L 1", hides = 0 },
		-- The cursor rests on the used item until its loot window opens.
		{ "is one move after a press too many on the used item", again = true, path = "2 L 3" },
		{ "is one move after a press too many on a clam", loots = { 2, 3 }, again = true, gone = "in the window", path = "2 L 3" },
		-- The next item was named while the loot was still in its window, and a press there was taken.
		{ "waits for the loot to end with the player back in the bags", back = true, gone = "in the window", path = "2 L 2 3" },
		{ "waits for a clam's loot to end with the player back in the bags", loots = { 2, 3 }, back = true, gone = "in the window",
			path = "2 L 2 3" },
		-- A stack stays the last press's own. The next corpse's loot was taken for its loot, and the press refused.
		{ "is still to come for a stack, and other loot does not stop its press", loots = { 2, 3 }, corpse = true, path = "2 L 2" },
		{ "leaves the cursor on the portrait as the bags are put in order", loots = { 2, 3 }, sorted = true, path = "2 L 2 P" },
		-- Blizzard's cursor is put away only for the loot window, and only in the takeover.
		{ "leaves the cursor to another window", other = true, path = "2 L 2", hides = 0 },
		{ "leaves the cursor alone outside the takeover", normal = true, path = "2 L", hides = 0 },
	}) do
		it(case[1], function()
			local path, hides, reads = cursorPath(case)
			assert.equals(case.path, path)
			assert.equals(case.hides or 1, hides)
			-- The loot window's own cursor moves read every mark again, on a slow frame.
			if hides > 0 then assert.equals(0, reads) end
		end)
	end
	-- A press the game refused, then a Frostbolt with the bags still open, lit the item up.
	for _, case in ipairs({ { "lights the item for its own cast", casts = { 13262 }, lit = 1 },
		{ "lights nothing for another spell", casts = { 116 }, lit = 0 },
		{ "lights nothing once its cast has failed", fails = true, casts = { 13262 }, lit = 0 } }) do
		it(case[1], function()
			local ns, lit = load(), 0
			ns.ShowCast = function() lit = lit + 1 end
			ns.MarksOn = function() return true end
			ns.TargetSlot = function() return 0, 1, item(1) end
			ns.ActionFor = function() return ns.ACTIONS.disenchant end
			rawset(_G, "C_Container", { GetContainerItemID = function() return 1 end,
				GetContainerItemInfo = function() return { itemID = 1, quality = 2 } end })
			pressKey(ns)
			if case.fails then client.Fire("UNIT_SPELLCAST_FAILED", "player", "guid", 13262) end
			for _, spellID in ipairs(case.casts) do client.Fire("UNIT_SPELLCAST_START", "player", "guid", spellID) end
			assert.same({}, client.errors)
			assert.equals(case.lit, lit)
		end)
	end
	-- Deck, 2026-12-25: a loot window closed, the character had the controller, and B did nothing in the bags.
	-- before, during, after: who has the controller before the loot window opens, while it is open, and as it closes.
	for _, case in ipairs({ { "gives the bags the controller back after loot", focused = true },
		{ "leaves the controller with a character that had it before the loot", before = "character", focused = false },
		{ "leaves the controller with a player who let go", during = "character", focused = false },
		{ "leaves normal bags as the game has them", normal = true, focused = false },
		-- A bind question over the bags lost its own cursor.
		{ "leaves the controller with a question asked as the loot closes", late = "popup", focused = true, active = "popup" },
		{ "leaves the controller with a window opened over the loot", during = "map", after = "map", focused = true, active = "map" },
		-- The game gives it to the leftmost window, the character's beside the bags.
		{ "gives the bags the controller back from a window beside them, after loot out of an item", after = "character window",
			fromItem = true, focused = true, active = "bags" },
		{ "stops once the game leaves the bags the controller", after = "bags", focused = true, stopped = true },
		{ "goes on after a player who went back to the bags first", during = "bags", after = "bags", focused = true },
		{ "goes on after loot out of an item", after = "bags", fromItem = true, focused = true } }) do
		it(case[1], function()
			local callbacks, kept, lootShown = {}, {}, false
			local bags = { IsShown = function() return true end, EnumerateValidItems = function() return ipairs({}) end }
			-- Blizzard's manager as far as this needs it (FrameControlsManager.lua, FrameShown and FrameHidden).
			local manager = { tracked = true }
			function manager:GetActiveFrame() return self.active end
			local function Focus(who)
				manager.isUIFocused = who ~= "character"
				manager.active = who == "bags" and bags or who == "loot" and LootFrame or who
				callbacks["Gamepad.RefreshFrameFocus"]()
			end
			function manager:FrameHidden(frame) if frame == bags then self.tracked = false end end
			function manager:FrameShown(frame)
				if frame == bags and not self.tracked then self.tracked = true Focus("bags") end
			end
			local ns = load()
			ns.db, ns.options = {}, {}
			for name, value in pairs({
				GamepadMode = { FrameControlsManager = manager },
				LootFrame = { IsShown = function() return lootShown end, acquiredFromItem = case.fromItem or false },
				EventRegistry = { RegisterCallback = function(_, event, fn) callbacks[event] = fn end,
					UnregisterCallback = function(_, event) callbacks[event] = nil end },
				SmartNavigation = { SelectButton = function() end, RegisterCallback = function() end, GetCurrentButton = function() end,
					GetCurrentButtonContext = function() end },
				ContainerFrameCombinedBags = bags, ContainerFrameContainer = { ContainerFrames = {} },
				InCombatLockdown = function() return false end,
			}) do
				kept[name] = rawget(_G, name) or false
				rawset(_G, name, value)
			end
			client.Fire("PLAYER_LOGIN")
			assert.same({}, client.errors)
			ns.toolkit.IsGamepadUI = function() return true end
			if not case.normal then ns.MarkTakeover(true) end
			Focus(case.before or "bags")
			lootShown = true
			Focus("loot")
			if case.during then Focus(case.during) end
			lootShown = false
			Focus(case.after or "character")
			callbacks["LootFrame.Hide"]()
			-- Not inside the loot window's own closing: on the Deck the bags lost the controller again there.
			if not case.after then assert.is_false(manager.isUIFocused) end
			if case.late then Focus(case.late) end
			nextFrame()
			for name, value in pairs(kept) do rawset(_G, name, value or nil) end
			assert.same({}, client.errors)
			assert.equals(case.focused, manager.isUIFocused)
			local active = manager.active == bags and "bags" or manager.active
			assert.equals(case.active or active, active)
			assert.equals(case.stopped or false, callbacks["LootFrame.Hide"] == nil)
			assert.equals(case.stopped or false, callbacks["Gamepad.RefreshFrameFocus"] == nil)
		end)
	end
	-- The marks are read again first, or the cursor went to a slot just emptied.
	it("goes on once the item is gone", function()
		local hooks, gone, reread = {}, false, false
		local ns = load()
		ns.db, ns.options = {}, {}
		local kept = {}
		for name, value in pairs({
			hooksecurefunc = function(_, name, fn) hooks[name] = fn end,
			EventRegistry = { RegisterCallback = function() end },
			SmartNavigation = { SelectButton = function() end, RegisterCallback = function() end, GetCurrentButton = function() end,
				GetCurrentButtonContext = function() end },
			C_Container = { GetContainerItemID = function() return 1 end,
				GetContainerItemInfo = function() return not gone and { itemID = 1, quality = 2 } or nil end },
		}) do
			kept[name] = rawget(_G, name) or false
			rawset(_G, name, value)
		end
		client.Fire("PLAYER_LOGIN")
		ns.MarksOn = function() return true end
		ns.TargetSlot = function() return 0, 1 end
		ns.ActionFor = function() return ns.ACTIONS.disenchant end
		pressKey(ns)
		ns.RefreshItems = function() reread = true end
		hooks.SelectButton()
		assert.is_false(reread)
		gone = true
		hooks.SelectButton()
		for name, value in pairs(kept) do rawset(_G, name, value or nil) end
		assert.same({}, client.errors)
		assert.is_true(reread)
	end)
	-- With Cast on Key Down off, a press begun in a cast and let go after the jump cast on the next item.
	for _, case in ipairs({ { "acts on release on the item the press began on", from = 1, to = 1, acts = true },
		{ "does nothing on release on another item", from = 1, to = 2 },
		-- A green that came into the slot under a held key was disenchanted.
		{ "does nothing on release once another item is in the slot", from = 1, to = 1, swapped = true },
		{ "does nothing on release when the press began in a cast", from = 2, to = 2, casting = true },
		-- Nothing can be set in a fight. A press from before it, let go in it, was still remembered after.
		{ "does nothing on release when the press began in a fight", from = 1, to = 1, fight = true },
		-- Two keys can be bound to the use button. The second one's release forgot the first one's item, and a green was cast on.
		{ "does nothing on release after another key was pressed on no item", from = 1, to = 2, otherKey = true },
		-- The mark was grey at the press, and the item's data came before the release.
		{ "does nothing on release when the item was grey at the press", from = 1, to = 1, grey = true } }) do
		it(case[1], function()
			local ns, attributes, at = load(), {}, case.from
			ns.button.SetAttribute = function(_, key, value) attributes[key] = value end
			ns.MarksOn = function() return true end
			ns.TargetSlot = function() if at then return 0, at end end
			local grey = case.grey
			ns.ActionFor = function() return grey and ns.GREYED or ns.ACTIONS.disenchant end
			rawset(_G, "C_Container", { GetContainerItemID = function() return 1 end,
				GetContainerItemInfo = function() return { itemID = 1, quality = 2 } end })
			local held = "first"
			rawset(_G, "ItemLocation", { CreateFromBagAndSlot = function(_, _, slot) return slot end })
			rawset(_G, "C_Item", { GetItemGUID = function(slot) return held .. slot end })
			rawset(_G, "UnitCastingInfo", function() return case.casting and "Disenchant" or nil end)
			ns.button:GetScript("PreClick")(ns.button, "LeftButton", true)
			ns.button:GetScript("PostClick")(ns.button, "LeftButton", true)
			if case.fight then
				rawset(_G, "InCombatLockdown", function() return true end)
				for _, down in ipairs({ false, true }) do
					ns.button:GetScript("PreClick")(ns.button, "LeftButton", down)
					ns.button:GetScript("PostClick")(ns.button, "LeftButton", down)
				end
				rawset(_G, "InCombatLockdown", function() return false end)
			end
			rawset(_G, "UnitCastingInfo", function() end)
			if case.otherKey then
				at = nil
				pressKey(ns)
				ns.button:GetScript("PostClick")(ns.button, "LeftButton", false)
			end
			at, grey = case.to, false
			if case.swapped then held = "second" end
			ns.button:GetScript("PreClick")(ns.button, "LeftButton", false)
			assert.same({}, client.errors)
			assert.equals(case.acts and 13262 or nil, attributes.spell)
		end)
	end
	-- With a mouse the guard went at the first bag change, with the loot still on its way.
	it("takes no press on a clam's slot until its loot is over, with a mouse", function()
		local ns, bag = bagOfGreens({ loots = { 1 } }, { LootFrame = { IsShown = function() return true end } })
		local attributes = {}
		ns.toolkit.IsGamepadUI = function() return false end
		ns.button.SetAttribute = function(_, key, value) attributes[key] = value end
		ns.MarksOn = function() return true end
		ns.TargetSlot = function() return 0, 1 end
		local function Press()
			pressKey(ns)
			return attributes.type
		end
		assert.equals("item", Press())
		client.Fire("LOOT_READY", true)
		bag[1] = { itemID = 9, quality = 2 }
		ns.MoveOn()
		assert.is_nil(Press())
		client.Fire("LOOT_CLOSED")
		assert.equals("spell", Press())
		assert.same({}, client.errors)
	end)
	-- A second press in the cast of the first went to the same item again.
	it("casts nothing while a cast is running", function()
		rawset(_G, "UnitCastingInfo", function() return "Disenchant" end)
		local ns = load()
		local attributes = {}
		ns.button.SetAttribute = function(_, key, value) attributes[key] = value end
		ns.MarksOn = function() return true end
		ns.TargetSlot = function() return 0, 1 end
		ns.ActionFor = function() return ns.ACTIONS.disenchant end
		pressKey(ns)
		rawset(_G, "UnitCastingInfo", function() end)
		assert.same({}, attributes)
	end)
end)

-- The real marks on one valid and one invalid item. Only the invalid one is dimmed, and only during the takeover.
insulate("takeover look", function()
	local function looks(takeover, colorblind)
		local covers = {}
		local real = CreateFrame
		rawset(_G, "CreateFrame", function(...)
			local frame = real(...)
			local visible = false
			frame.SetAllPoints = function(_, target) frame.target = target end
			frame.SetPoint = function(_, point, target) if point == "TOPLEFT" then frame.target = target end end
			frame.Show = function() visible = true end
			frame.Hide = function() visible = false end
			frame.IsShown = function() return visible end
			frame.EnableMouse = function(_, on) frame.mouse = on end
			frame.CreateTexture = function()
				local texture = { SetPoint = function() end, SetSize = function() end, SetAllPoints = function() end,
					SetColorTexture = function() end,
					SetTexture = function(self, file) self.file = file end }
				texture.Show = function() texture.shown = true end
				texture.Hide = function() texture.shown = false end
				texture.SetShown = function(_, on) texture.shown = on end
				return texture
			end
			covers[#covers + 1] = frame
			return frame
		end)
		local ns = load()
		local valid, invalid = item(1), item(2)
		rawset(_G, "ContainerFrameCombinedBags", { IsShown = function() return true end,
			EnumerateValidItems = function() return ipairs({ valid, invalid }) end })
		rawset(_G, "ContainerFrameContainer", { ContainerFrames = {} })
		-- The gamepad bags' own button for the backpack, laid among the items.
		local bagButton = item(0)
		bagButton.buttonContext = "ButtonContext_OpenBagDropdownSettings"
		rawset(_G, "GamepadBagBar", { GetBagButton = function(_, bag) if bag == 0 then return bagButton end end })
		ns.TargetSlot = function() end
		rawset(_G, "C_CVar", { GetCVarBool = function(name) return name == "colorblindMode" and colorblind or false end })
		rawset(_G, "C_Spell", { GetSpellName = function() return "Disenchant" end,
			GetSpellTexture = function() return 136244 end })
		-- The stand-in color answers what the marks read from a real one.
		local action = { type = "spell", value = 1, color = { GetRGB = function() return 1, 1, 1 end } }
		ns.ActionFor = function(_, slot) return slot == 1 and action or nil end
		if takeover then ns.MarkTakeover(true) else ns.ToggleMarks() end
		-- The covers are made on first use, so the stand-in stays until the marks are drawn.
		rawset(_G, "CreateFrame", real)
		local dimmed = {}
		for _, frame in ipairs(covers) do
			-- rawget: a stand-in frame answers any unset name with a stub.
			if rawget(frame, "mouse") and frame:IsShown() then dimmed[frame.target] = true end
		end
		local function icons()
			local found = {}
			for _, frame in ipairs(covers) do
				local icon = rawget(frame, "Icon")
				-- The dark edge shows with the icon and never alone.
				if icon then assert.equals(icon.shown, frame.IconEdge.shown) end
				if icon and icon.shown then found[frame.target] = icon.file end
			end
			return found
		end
		local function glowing(button)
			for _, frame in ipairs(covers) do
				if rawget(frame, "Icon") and frame.target == button then return frame:IsShown() end
			end
			return false
		end
		local function overlayOf(button)
			for _, frame in ipairs(covers) do
				if rawget(frame, "Icon") and frame.target == button then return frame end
			end
		end
		return dimmed, valid, invalid, bagButton, ns, icons(), icons, glowing, overlayOf
	end
	-- Fails if the takeover leaves an invalid item clickable, or covers a valid one.
	it("dims and disables only the invalid item", function()
		local dimmed, valid, invalid = looks(true)
		assert.is_true(dimmed[invalid] == true)
		assert.is_nil(dimmed[valid])
	end)
	-- The bag buttons the gamepad bags lay among the items stayed bright in the takeover.
	it("dims the bags' own buttons", function()
		local dimmed, _, _, bagButton = looks(true)
		assert.is_true(dimmed[bagButton] == true)
	end)
	-- Blizzard's bag highlight showed through the dim on the bag's items while the cursor rested on the bag's button.
	it("hides Blizzard's bag highlight on every item in the takeover", function()
		local _, valid, invalid = looks(true)
		assert.equals(0, invalid.BagIndicator.alpha)
		assert.equals(0, valid.BagIndicator.alpha)
	end)
	-- The highlight stayed hidden after a takeover the marks key had not started, until a reload.
	it("shows Blizzard's bag highlight again as the takeover ends", function()
		local _, valid, invalid, _, ns = looks(true)
		ns.MarkTakeover(false)
		assert.equals(1, invalid.BagIndicator.alpha)
		assert.equals(1, valid.BagIndicator.alpha)
	end)
	-- The rings were gone from the second takeover on, once the bags had closed during the first.
	it("keeps the glow's size after the bags close in the takeover", function()
		local _, valid, _, _, ns, _, _, _, overlayOf = looks(true)
		local overlay = overlayOf(valid)
		local width
		overlay.Glow.SetSize = function(_, w) width = w end
		overlay:GetScript("OnSizeChanged")(overlay, 0, 0)
		ns.MarkTakeover(false)
		ns.MarkTakeover(true)
		assert.is_true(width > 37)
	end)
	-- Color alone told one action from another, with Blizzard's colorblind mode on.
	it("shows the action's icon on a mark in colorblind mode", function()
		local _, valid, _, _, _, icons = looks(false, true)
		assert.equals(136244, icons[valid])
	end)
	it("shows no icon outside colorblind mode", function()
		local _, valid, _, _, _, icons = looks(false, false)
		assert.is_nil(icons[valid])
	end)
	-- The setting's value was read as its name, so the icons waited for the next change to the bags.
	it("shows the icons as colorblind mode is turned on", function()
		local _, valid, _, _, ns, _, icons = looks(false, false)
		rawset(_G, "EventRegistry", { RegisterCallback = function() end })
		rawset(_G, "SmartNavigation", { RegisterCallback = function() end })
		rawset(_G, "InCombatLockdown", function() return false end)
		ns.InitMarks()
		rawset(_G, "C_CVar", { GetCVarBool = function() return true end })
		client.Fire("CVAR_UPDATE", "colorblindMode", "1")
		nextFrame()
		assert.equals(136244, icons()[valid])
	end)
	-- Every item the client loaded for anything, 500 at a login, read the whole bags again.
	it("reads the bags again only for an item the marks wait for", function()
		local _, valid, _, _, ns, _, _, glowing = looks(false)
		assert.is_true(glowing(valid))
		rawset(_G, "EventRegistry", { RegisterCallback = function() end })
		rawset(_G, "SmartNavigation", { RegisterCallback = function() end })
		rawset(_G, "InCombatLockdown", function() return false end)
		ns.InitMarks()
		local reads = 0
		-- The data takes the marked item's action away.
		ns.ActionFor = function() reads = reads + 1 end
		ns.awaited[25] = true
		client.Fire("GET_ITEM_INFO_RECEIVED", 26, true)
		client.Fire("GET_ITEM_INFO_RECEIVED", 25, false)
		nextFrame()
		assert.equals(0, reads)
		client.Fire("GET_ITEM_INFO_RECEIVED", 25, true)
		nextFrame()
		assert.is_false(glowing(valid))
		reads = 0
		client.Fire("GET_ITEM_INFO_RECEIVED", 25, true)
		nextFrame()
		assert.equals(0, reads)
	end)
	-- A clam stayed dimmed after the bank had closed, and lit once it had opened, though the press knew better.
	for _, event in ipairs({ "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE", "TRADE_SHOW", "TRADE_CLOSED",
		"PLAYER_EQUIPMENT_CHANGED" }) do
		it("reads the marks again at " .. event, function()
			local _, valid, _, _, ns, _, _, glowing = looks(false)
			assert.is_true(glowing(valid))
			rawset(_G, "EventRegistry", { RegisterCallback = function() end })
			rawset(_G, "SmartNavigation", { RegisterCallback = function() end })
			rawset(_G, "InCombatLockdown", function() return false end)
			ns.InitMarks()
			ns.ActionFor = function() end
			client.Fire(event)
			nextFrame()
			assert.is_false(glowing(valid))
		end)
	end
	-- Just after login a weapon had no quality yet, and stayed unmarked once it came.
	it("waits for an item whose quality has not loaded", function()
		local ns = load()
		local quality, asked
		rawset(_G, "C_Container", {
			GetContainerItemID = function() return 1 end,
			GetContainerItemInfo = function() return { itemID = 1, quality = quality } end,
			GetContainerItemEquipmentSetInfo = function() return false end,
			GetContainerItemQuestInfo = function() return { isQuestItem = false } end,
		})
		rawset(_G, "C_Item", {
			GetItemInfoInstant = function() return 1, nil, nil, nil, nil, 2 end,
			GetItemInfo = function(itemID) asked = itemID end,
		})
		rawset(_G, "C_SpellBook", { IsSpellKnown = function(spellID) return spellID == ns.ACTIONS.disenchant.value end })
		assert.is_nil((ns.ActionFor(0, 1)))
		assert.equals(1, asked)
		assert.is_true(ns.awaited[1])
		-- A loaded gray has no action, and nothing waits for it.
		ns.awaited[1], quality = nil, 0
		assert.is_nil((ns.ActionFor(0, 1)))
		assert.is_nil(ns.awaited[1])
	end)
	-- The marks glowed through a fight, where the use key does nothing.
	it("hides the marks for a fight and shows them after it", function()
		local _, valid, _, _, ns, _, _, glowing = looks(false)
		assert.is_true(glowing(valid))
		-- The bindings and the state driver are not this spec's.
		rawset(_G, "InCombatLockdown", function() return true end)
		client.Fire("PLAYER_REGEN_DISABLED")
		assert.is_false(glowing(valid))
		-- Fails if the marks key turns the marks off, or on, unseen in the fight.
		ns.ToggleMarks()
		client.Fire("PLAYER_REGEN_ENABLED")
		assert.is_true(glowing(valid))
		rawset(_G, "InCombatLockdown", function() return false end)
	end)
	-- A bag collapsed on a controller lays its items out again with the mouse, and they stayed unmarked.
	it("reads the bags again as the style switches", function()
		local _, _, _, _, ns = looks(false)
		local reads = 0
		ns.RefreshItems = function() reads = reads + 1 end
		client.Fire("INPUT_DEVICE_INTERFACE_TRANSITION")
		assert.equals(1, reads)
	end)
	-- The interface hidden and shown stops the glow's loop, and the cursor's own item stayed without it.
	it("starts a stopped glow again as the cursor reaches its item", function()
		local _, valid, _, _, ns = looks(false)
		local plays = 0
		for _, frame in ipairs(client.frames) do
			if rawget(frame, "Icon") and frame.target == valid then
				frame.Glow.ProcLoop = { IsPlaying = function() return false end, Play = function() plays = plays + 1 end }
			end
		end
		ns.TargetSlot = function() return 0, 1, valid end
		ns.SelectionChanged()
		assert.equals(1, plays)
	end)
	-- Fails if the marks key alone starts dimming items.
	it("the marks key alone dims nothing", function()
		local dimmed, valid = looks(false)
		assert.is_nil(next(dimmed))
		-- Fails if the marks key alone touches Blizzard's bag highlight.
		assert.is_nil(valid.BagIndicator.alpha)
	end)
end)

-- The trade window's buttons are forbidden to addons, a bag button has a bag but no slot, and a bank item is no bag item.
-- None is a target.
insulate("target slot", function()
	for _, case in ipairs({
		{ "is the gamepad cursor's bag item", {}, 3 },
		-- Client 1.60.2 marks a bag item by another name, and no key found an item there.
		{ "is the gamepad cursor's bag item by client 1.60.2's mark", { buttonContext = "ButtonContext_ItemButton" }, 3 },
		{ "is nothing on a bank item with the same mark", { buttonContext = "ButtonContext_ItemButton", bank = true }, nil },
		{ "is nothing on a forbidden button", { forbidden = true }, nil },
		{ "is nothing on a bag button", { buttonContext = "ButtonContext_OpenBagDropdownSettings" }, nil },
	}) do
		it(case[1], function()
			local ns = load()
			local button = item(3)
			for key, value in pairs(case[2]) do button[key] = value end
			if case[2].bank then button.IsExtended = nil end
			if case[2].forbidden then
				-- Any method but IsForbidden raises on a forbidden button.
				button.IsForbidden = function() return true end
				button.IsVisible = function() error("forbidden button read") end
				button.GetBagID = button.IsVisible
			end
			ns.toolkit.IsGamepadUI = function() return true end
			rawset(_G, "SmartNavigation", { GetCurrentButton = function() return button end })
			local _, slot = ns.TargetSlot()
			rawset(_G, "SmartNavigation", nil)
			assert.equals(case[3], slot)
		end)
	end
end)

-- A takeover started on a controller stayed on after a switch to keyboard and mouse, with Alt not held.
insulate("interface switch", function()
	it("ends the takeover", function()
		local real, named = CreateFrame, {}
		rawset(_G, "CreateFrame", function(kind, name, ...)
			local frame = real(kind, name, ...)
			if name then named[name] = frame end
			return frame
		end)
		local ns = load()
		rawset(_G, "CreateFrame", real)
		ns.db, ns.options = {}, {}
		rawset(_G, "InCombatLockdown", function() return false end)
		ns.BagsOpen = function() return true end
		ns.AnyAction = function() return true end
		ns.RefreshMarks = function() end
		local marks = named[ns.MARKS_BUTTON_NAME]
		marks:GetScript("OnClick")(marks, "Takeover", true)
		assert.is_true(ns.TakeoverOn())
		client.Fire("INPUT_DEVICE_INTERFACE_TRANSITION")
		assert.is_false(ns.TakeoverOn())
	end)
end)

-- Right after a login the items' data was still on its way, so no item had an action, and Alt or the right stick did nothing.
-- One green sword in the bag, or two, through the real rules. The last one's data comes after the case's own events.
insulate("asked for while the items load", function()
	local LATER, FAILED = 26, 27
	local function started(case)
		local named, callbacks, loaded, open, alt, ctrl = {}, {}, {}, true, false, false
		local real = CreateFrame
		rawset(_G, "CreateFrame", function(kind, name, ...)
			local frame = real(kind, name, ...)
			if name then named[name] = frame end
			return frame
		end)
		local ns = load()
		rawset(_G, "CreateFrame", real)
		local bag, fight = { SWORD, case.two and LATER or nil }, false
		for name, value in pairs({
			EventRegistry = { RegisterCallback = function(_, event, fn)
				local before = callbacks[event]
				callbacks[event] = function(...) if before then before(...) end fn(...) end
			end },
			SmartNavigation = { RegisterCallback = function() end, GetCurrentButton = function() end, GetCurrentButtonContext = function() end },
			hooksecurefunc = function() end,
			InCombatLockdown = function() return fight end,
			IsAltKeyDown = function() return alt end,
			IsControlKeyDown = function() return ctrl end,
			ContainerFrameCombinedBags = { IsShown = function() return open end, EnumerateValidItems = function() return ipairs({ item(1), item(2) }) end },
			ContainerFrameContainer = { ContainerFrames = {} },
			C_Container = { GetContainerItemID = function(_, slot) return bag[slot] end,
				GetContainerItemInfo = function(_, slot)
					local itemID = bag[slot]
					return itemID and { itemID = itemID, quality = case.gray and itemID == SWORD and loaded[SWORD] and 0 or 2 }
				end,
				GetContainerItemEquipmentSetInfo = function() return false end,
				GetContainerItemQuestInfo = function() return {} end },
			C_Item = { GetItemInfoInstant = function() return 1, nil, nil, "INVTYPE_WEAPON", nil, 2, 7 end,
				GetItemInfo = function(id)
					if loaded[id] then return "name", "link", 2, 20, 1, "", "", 1, "", 1, 1, 2, 7, 1, 0, nil, false, "" end
				end },
			C_SpellBook = { IsSpellKnown = function(id) return id == ns.ACTIONS.disenchant.value end },
		}) do rawset(_G, name, value) end
		ns.db, ns.options, ns.RefreshMarks = {}, { takeoverToggle = case.toggle or false }, function() end
		client.Fire("PLAYER_LOGIN")
		ns.toolkit.IsGamepadUI = function() return case.gamepad or false end
		local function Load(id)
			loaded[id] = true
			client.Fire("GET_ITEM_INFO_RECEIVED", id, true)
			nextFrame()
		end
		local steps = {
			bagsClose = function() open = false callbacks["ContainerFrame.CloseBag"]() nextFrame() end,
			bagsOpen = function() open = true callbacks["ContainerFrame.OpenBag"]() nextFrame() end,
			altUp = function() alt = false client.Fire("MODIFIER_STATE_CHANGED", "LALT", 0) end,
			-- Let go outside the game window, with no event for it.
			altLost = function() alt = false end,
			vendor = function() client.Fire("MERCHANT_SHOW") client.Fire("MERCHANT_CLOSED") end,
			fight = function()
				fight = true client.Fire("PLAYER_REGEN_DISABLED")
				fight = false client.Fire("PLAYER_REGEN_ENABLED")
			end,
			style = function() client.Fire("INPUT_DEVICE_INTERFACE_TRANSITION") nextFrame() end,
			-- The first item came and had no action, then another takes its slot and the marks key asks for its data.
			otherItem = function()
				Load(SWORD)
				bag[1] = LATER
				ns.ActionFor(0, 1)
			end,
			firstLoads = function() Load(SWORD) end,
			press = function() named[ns.MARKS_BUTTON_NAME]:GetScript("OnClick")(named[ns.MARKS_BUTTON_NAME], "Takeover", true) end,
		}
		-- An item the game failed to load, gone from the bag since.
		if case.failed then
			bag[1] = FAILED
			ns.ActionFor(0, 1)
			client.Fire("GET_ITEM_INFO_RECEIVED", FAILED, false)
			bag[1] = SWORD
		end
		if case.gamepad then
			steps.press()
		else
			alt = true
			client.Fire("MODIFIER_STATE_CHANGED", "LALT", 1)
			if case.toggle then
				ctrl = true
				client.Fire("MODIFIER_STATE_CHANGED", "LCTRL", 1)
				alt, ctrl = false, false
				client.Fire("MODIFIER_STATE_CHANGED", "LALT", 0)
				client.Fire("MODIFIER_STATE_CHANGED", "LCTRL", 0)
			end
		end
		assert.is_false(ns.TakeoverOn())
		for _, step in ipairs(case) do if steps[step] then steps[step]() end end
		assert.is_false(ns.TakeoverOn())
		Load(bag[#bag])
		assert.same({}, client.errors)
		return ns.TakeoverOn()
	end
	for _, case in ipairs({
		{ "starts as they come, with Alt still held", on = true },
		{ "starts as they come, after a right stick press", gamepad = true, on = true },
		{ "starts as they come, with Press to Toggle", toggle = true, on = true },
		{ "starts as they come, one after the other", "firstLoads", gamepad = true, gray = true, two = true, on = true },
		-- Nothing had happened yet, so a second press asks again.
		{ "starts as they come, after a second press", "press", gamepad = true, on = true },
		-- The bags would have gone dark long after the player had moved on.
		{ "stays off with Alt let go", "altUp" },
		{ "stays off with Alt let go unseen", "altLost" },
		{ "stays off with the bags closed", "bagsClose", gamepad = true },
		{ "stays off with the bags closed and opened again", "bagsClose", "bagsOpen", gamepad = true },
		{ "stays off after a vendor", "vendor", gamepad = true },
		{ "stays off after a fight", "fight", gamepad = true },
		{ "stays off after a switch of style", "style", gamepad = true },
		{ "stays off for an item that comes later, once the first had no action", "otherItem", gamepad = true, gray = true },
		{ "stays off for one that comes later, with a failed load before", "otherItem", gamepad = true, gray = true, failed = true },
	}) do
		it(case[1], function() assert.equals(case.on or false, started(case)) end)
	end
end)

-- A rebuilt bag hands its buttons to other slots. The action was kept per button, so a glow stayed on the slot the
-- button moved to.
insulate("marks after a bag rebuild", function()
	local function setup(collapsed, bag)
		local overlays = {}
		local real = CreateFrame
		rawset(_G, "CreateFrame", function(...)
			local frame = real(...)
			local visible = false
			frame.SetAllPoints = function(_, target) frame.target = target end
			frame.Show = function() visible = true end
			frame.Hide = function() visible = false end
			frame.IsShown = function() return visible end
			overlays[#overlays + 1] = frame
			return frame
		end)
		local ns = load()
		local button = item(1)
		button.GetBagID = function() return bag or 0 end
		rawset(_G, "ContainerFrameCombinedBags", { IsShown = function() return true end,
			EnumerateValidItems = function() return ipairs({ button }) end })
		rawset(_G, "ContainerFrameContainer", { ContainerFrames = {} })
		rawset(_G, "GamepadBagBar", { GetBagButton = function() return { isCollapsed = collapsed } end })
		ns.TargetSlot = function() end
		local action = { type = "spell", value = 1, color = { GetRGB = function() return 1, 1, 1 end } }
		ns.ActionFor = function(_, slot) return slot == 1 and action or nil end
		ns.ToggleMarks()
		rawset(_G, "CreateFrame", real)
		local function glowing()
			for _, frame in ipairs(overlays) do
				if frame.target == button and frame:IsShown() then return true end
			end
			return false
		end
		return ns, button, glowing
	end
	it("moves the glow with the slot", function()
		local ns, button, glowing = setup(false)
		assert.is_true(glowing())
		button.GetID = function() return 2 end
		ns.RefreshMarks()
		assert.is_false(glowing())
	end)
	-- A collapsed bag's buttons stay shown, out of the layout.
	it("marks nothing in a collapsed bag", function()
		for _, bag in ipairs({ 0, KEYRING_CONTAINER }) do
			local _, _, glowing = setup(true, bag)
			assert.is_false(glowing())
		end
	end)
end)

-- The gamepad cursor sends the bags' enter events, so the mouse's clicker lay over the controller's item and stayed there.
insulate("clicker", function()
	for _, case in ipairs({ { "lies over a valid item for the mouse", false, true },
		{ "stays hidden on a controller", true, false } }) do
		it(case[1], function()
			local ns = load()
			rawset(_G, "InCombatLockdown", function() return false end)
			local shown = false
			ns.clicker.Show = function() shown = true end
			ns.clicker.Hide = function() shown = false end
			ns.TakeoverOn = function() return true end
			ns.toolkit.IsGamepadUI = function() return case[2] end
			ns.ActionFor = function() return { type = "spell", value = 1 } end
			ns.PlaceClicker(item(1))
			assert.equals(case[3], shown)
		end)
	end
	-- The item a cast holds keeps its glow and has no cover, so a second click reached Blizzard's button and picked it up.
	it("stays over the item a cast holds", function()
		local ns = load()
		local held, shown = false, false
		rawset(_G, "InCombatLockdown", function() return false end)
		rawset(_G, "C_Container", { GetContainerItemID = function() return 1 end,
			GetContainerItemInfo = function() return { itemID = 1, quality = 2, isLocked = held } end })
		ns.MarksOn = function() return true end
		ns.ActionFor = function() return ns.ACTIONS.disenchant end
		local over = item(1)
		ns.hovered = over
		ns.toolkit.IsGamepadUI = function() return false end
		ns.TargetSlot = function() return over:GetBagID(), over:GetID(), over end
		pressKey(ns)
		held = true
		ns.clicker.Show = function() shown = true end
		ns.clicker.Hide = function() shown = false end
		ns.TakeoverOn = function() return true end
		ns.MarkedAction = function() end
		ns.PlaceClicker(over)
		assert.is_true(shown)
	end)
end)

-- Color was the only sign of what the use key would do on a glowing item.
insulate("takeover tooltip", function()
	local function lines(case)
		local addLine
		local processor = TooltipDataProcessor
		rawset(_G, "TooltipDataProcessor", { AddTooltipPostCall = function(_, fn) addLine = fn end })
		local ns = load()
		rawset(_G, "TooltipDataProcessor", processor)
		local added = {}
		rawset(_G, "GREEN_FONT_COLOR", "green")
		rawset(_G, "GameTooltip_AddInstructionLine", function(_, text) added[#added + 1] = { text } end)
		rawset(_G, "GameTooltip_AddLineWithInputIcon", function(_, text, color, key) added[#added + 1] = { text, color, key } end)
		rawset(_G, "C_Item", { GetItemNameByID = function() return "Silver Skeleton Key" end,
			GetItemIconByID = function() return 134237 end })
		ns.toolkit.IsGamepadUI = function() return case.gamepad or false end
		rawset(_G, "C_Spell", { GetSpellName = function() return "Disenchant" end,
			GetSpellTexture = function() return 136244 end })
		ns.TakeoverOn = function() return case.takeover end
		ns.ActionFor = function() return case.action end
		local owner = item(4)
		if case.mouse then
			ns.clicker.itemButton = owner
			owner = ns.clicker
		end
		local tooltip = { GetOwner = function() return owner end }
		rawset(_G, "GameTooltip", tooltip)
		addLine(tooltip)
		return added, ns
	end
	local KEY = { key = "key", itemID = 15869 }
	it("says what a click does in the takeover", function()
		local ns = load()
		assert.same({ { "<Click to Disenchant>" } }, lines({ takeover = true, action = ns.ACTIONS.disenchant }))
		assert.same({ { "<Click to Use Silver Skeleton Key>" } }, lines({ takeover = true, action = KEY }))
	end)
	-- With the mouse, our own button lies over the item and owns the tooltip.
	it("says it on our button over the item", function()
		local ns = load()
		assert.same({ { "<Click to Disenchant>" } },
			lines({ takeover = true, mouse = true, action = ns.ACTIONS.disenchant }))
	end)
	it("says Open by the game's own word", function()
		local ns = load()
		assert.same({ { "<Click to Open>" } }, lines({ takeover = true, action = ns.ACTIONS.open }))
	end)
	it("shows the use button's icon on a controller", function()
		local ns = load()
		assert.same({ { "Disenchant", "green", GAMEPAD_FACE_BOTTOM } },
			lines({ takeover = true, gamepad = true, action = ns.ACTIONS.disenchant }))
		assert.same({ { "Use Silver Skeleton Key", "green", GAMEPAD_FACE_BOTTOM } },
			lines({ takeover = true, gamepad = true, action = KEY }))
	end)
	it("adds nothing outside the takeover", function()
		local ns = load()
		assert.equals(0, #lines({ takeover = false, action = ns.ACTIONS.disenchant }))
	end)
	it("adds nothing for a grey mark", function()
		local ns = load()
		assert.equals(0, #lines({ takeover = true, action = ns.GREYED }))
	end)
end)

-- A vendor window closed on Buyback goes on redrawing, and each redraw took the cursor off the bag items.
insulate("a vendor window that has closed", function()
	-- Closed with a mouse, it took the cursor once the player went over to the controller.
	for _, case in ipairs({ { "hears no bag change on a controller", gamepad = true }, { "hears none when it closed with a mouse" } }) do
		it(case[1], function()
			local scripts, events = {}, { BAG_UPDATE = true, UNIT_INVENTORY_CHANGED = true }
			local window = { IsShown = function() return false end,
				HookScript = function(_, script, fn) scripts[script] = fn end,
				IsEventRegistered = function(_, event) return events[event] or false end,
				RegisterEvent = function(_, event) events[event] = true end,
				RegisterUnitEvent = function(_, event) events[event] = true end,
				UnregisterEvent = function(_, event) events[event] = nil end }
			local kept = rawget(_G, "MerchantFrame")
			rawset(_G, "MerchantFrame", window)
			rawset(_G, "InputUtil", { IsGamepadUIEnabled = function() return case.gamepad or false end })
			-- The toolkit's core is made once a session and hooks the window once, so each case gets its own.
			rawset(_G, "LibStub", nil)
			load()
			if scripts.OnHide then scripts.OnHide(window) end
			assert.same({}, events)
			if scripts.OnShow then scripts.OnShow(window) end
			rawset(_G, "MerchantFrame", kept)
			assert.same({ BAG_UPDATE = true, UNIT_INVENTORY_CHANGED = true }, events)
		end)
	end
end)

-- Alt held before the bags opened waited for a second press.
insulate("bags opened with Alt held", function()
	local function opened(case)
		local ns, callbacks, open = load(), {}, false
		ns.db, ns.options = {}, { takeoverToggle = case.toggle or false }
		ns.RefreshMarks = function() end
		ns.AnyAction = function() return true end
		for name, value in pairs({
			EventRegistry = { RegisterCallback = function(_, event, fn) callbacks[event] = fn end },
			RunNextFrame = function(fn) fn() end,
			SmartNavigation = { RegisterCallback = function() end },
			InCombatLockdown = function() return false end,
			IsAltKeyDown = function() return true end,
			ContainerFrameCombinedBags = { IsShown = function() return open end,
				EnumerateValidItems = function() return ipairs({}) end },
			ContainerFrameContainer = { ContainerFrames = {} },
		}) do
			rawset(_G, name, value)
		end
		ns.toolkit.IsGamepadUI = function() return case.gamepad or false end
		client.Fire("PLAYER_LOGIN")
		if case.vendor then client.Fire("MERCHANT_SHOW") end
		open = true
		callbacks["ContainerFrame.OpenBag"]()
		nextFrame()
		if case.vendorAfter then client.Fire("MERCHANT_SHOW") end
		return ns.TakeoverOn()
	end
	it("starts the takeover", function()
		assert.is_true(opened({}))
	end)
	it("waits for Ctrl and Alt with Press to Toggle", function()
		assert.is_false(opened({ toggle = true }))
	end)
	it("stays out while a vendor is open", function()
		assert.is_false(opened({ vendor = true }))
	end)
	it("ends as a vendor opens", function()
		assert.is_false(opened({ vendorAfter = true }))
	end)
end)
