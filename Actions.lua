-- What the use key does to one bag item, decided from IDs: the item's class and quality, the seed tables
-- and the player's known spells and skill ranks. No item is told by its name or tooltip text. One state is read from a
-- tooltip, whether a box is still locked (StillLocked).
local _, ns = ...

local DISENCHANT = 13262
local PICK_LOCK = 1804
local COMPREHEND_SCROLL = 1296017
local LOCKPICKING_SKILL = 633
local COMPREHENSION_SKILL = 3012

-- Each action's mark color: the game's epic purple for Disenchant, the class colors for class spells. Open has no spell or
-- class. The warrior's tan is the one class color far from every quality border and every other mark, for color blind
-- players too (docs/design.md, "Marks").
ns.ACTIONS = {
	disenchant = { type = "spell", value = DISENCHANT, color = ITEM_QUALITY_COLORS[Enum.ItemQuality.Epic].color },
	pickLock = { type = "spell", value = PICK_LOCK, color = RAID_CLASS_COLORS.ROGUE },
	comprehend = { type = "spell", value = COMPREHEND_SCROLL, color = RAID_CLASS_COLORS.MAGE },
	-- Uses the item in its slot, so it has no value of its own. The icon is the game's cursor over loot.
	open = { type = "item", color = RAID_CLASS_COLORS.WARRIOR, icon = "Interface\\Cursor\\LootAll" },
}
for key, action in pairs(ns.ACTIONS) do
	action.key = key
end

-- The spells' actions in a fixed order, for lines a person reads.
ns.ACTION_KEYS = { "disenchant", "pickLock", "comprehend" }
-- An item one of the player's spells is for, but the game, the player's skill or their options refuse. Its mark is
-- the game's disabled grey, and nothing is cast on it.
ns.GREYED = { key = "greyed", greyed = true, color = DISABLED_FONT_COLOR }

-- The player's own spells. IsPlayerSpell is a deprecated shim, nil unless the client loads its fallbacks
-- (SpellBookDocumentation.lua, IsSpellKnown).
local function Known(spellID)
	return C_SpellBook.IsSpellKnown(spellID, Enum.SpellBookSpellBank.Player)
end
ns.KnownSpell = Known

local function Rank(skillLine)
	local info = C_SkillInfo.GetSkillLineInfoByID(skillLine)
	return info and (info.rank or 0) + (info.modifier or 0) or 0
end

local function CanUseKey(key)
	if key.skill and Rank(key.skill) < key.rank or key.level and UnitLevel("player") < key.level then
		return false
	end
	return not key.classes or bit.band(key.classes, bit.lshift(1, select(2, UnitClassBase("player")) - 1)) ~= 0
end

-- Whether the game marks the item as not disenchantable. The seed lists runs of IDs, rising: first, last, first, last.
function ns.NeverDisenchant(itemID)
	local runs = ns.NO_DISENCHANT
	for i = 1, #runs, 2 do
		if itemID < runs[i] then
			return false
		elseif itemID <= runs[i + 1] then
			return true
		end
	end
	return false
end

-- What a Disenchant press taught. The seed misses items (docs/design.md, "Seed tables"), so one the game refused is kept
-- with the client build that refused it. A new build can change which items disenchant, so there it is tried again.
-- The answer to a press comes at once, in seconds. Later, it may be to a Disenchant the player cast.
local ANSWER_WAIT = 2
local tried, triedAt
function ns.TriedDisenchant(itemID)
	tried, triedAt = itemID, GetTime()
end

local function Refused(itemID)
	local refused = ns.db and ns.db.refused
	return refused ~= nil and refused[itemID] ~= nil and refused[itemID] == select(2, GetBuildInfo())
end
ns.Refused = Refused

-- The game sends its own text with no item, so the item is the last one pressed.
function ns.GameError(_, message)
	local itemID = tried
	if not itemID or message ~= SPELL_FAILED_CANT_BE_DISENCHANTED then
		return
	end
	tried = nil
	if GetTime() - triedAt > ANSWER_WAIT then
		return
	end
	ns.db.refused = ns.db.refused or {}
	ns.db.refused[itemID] = select(2, GetBuildInfo())
	ns.module.log.beta("disenchant refused", "item", itemID)
	ns.RefreshItems()
end

-- A fishing pole is a tool, so it is never destroyed, on or put away. While one is on, the weapons, shield or held item it
-- took the place of wait in the bags, and the game says of none that it was in use. All of them are left alone then.
local HELD = { INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true }
local function IsPole(class, subclass)
	return class == Enum.ItemClass.Weapon and subclass == Enum.ItemWeaponSubclass.Fishingpole
end

local function PoleOn()
	local itemID = GetInventoryItemID("player", INVSLOT_MAINHAND)
	return itemID ~= nil and IsPole(select(6, C_Item.GetItemInfoInstant(itemID)))
end

-- What every item's answer shares: the player's spells and ranks, and the lockbox keys they hold and may use, lowest lock
-- first. Read when an item first asks, and kept until ns.ForgetPlayer, so a pass over the bags reads it once.
local player
function ns.ForgetPlayer()
	player = nil
end

local function ReadPlayer()
	player = { disenchant = Known(DISENCHANT), pickLock = Known(PICK_LOCK), comprehend = Known(COMPREHEND_SCROLL) }
	player.poleOn = player.disenchant and PoleOn()
	player.lockRank = player.pickLock and Rank(LOCKPICKING_SKILL) or 0
	player.scrollRank = player.comprehend and Rank(COMPREHENSION_SKILL) or 0
	return player
end

local function UsableKeys()
	local keys = {}
	for itemID, key in pairs(ns.KEYS) do
		if C_Item.GetItemCount(itemID) > 0 and CanUseKey(key) then
			keys[#keys + 1] = { itemID = itemID, lock = key.lock }
		end
	end
	table.sort(keys, function(a, b)
		if a.lock ~= b.lock then
			return a.lock < b.lock
		end
		return a.itemID < b.itemID
	end)
	return keys
end

-- The best key in the bags for a lock: the one that opens the lowest level it still beats, so a better
-- key is kept for harder locks. The game refuses a key whose requirements the player does not meet.
local function KeyFor(need)
	player.keys = player.keys or UsableKeys()
	for _, key in ipairs(player.keys) do
		if key.lock >= need then
			return key.itemID
		end
	end
end

local keyActions = {}
local function KeyAction(itemID)
	keyActions[itemID] = keyActions[itemID] or { key = "key", type = "item", value = "item:" .. itemID, itemID = itemID,
		color = RAID_CLASS_COLORS.ROGUE }
	return keyActions[itemID]
end

-- Items refused only because their data had not loaded. Asking loads it, and Marks.lua reads the marks again as it comes.
ns.awaited = {}

-- Items read once with no lock on them, by the item itself. An open item never locks again, and each read builds its tooltip,
-- 0.8 ms on the Deck (docs/design.md, "Marks"). A lockbox is read each time, so a read that came before its lock had loaded
-- hides nothing for good.
local unlocked = {}

-- Whether a box is still locked, or nil while the game has not loaded it. The game marks a locked box as one with loot, as it
-- does an open one (docs/design.md, "Items"). Only the tooltip's line tells them apart, the game's own word in the player's
-- language (LOCKED).
function ns.StillLocked(bag, slot)
	local itemID, item = C_Container.GetContainerItemID(bag, slot), ns.ItemAt(bag, slot)
	if unlocked[item] then
		return false
	end
	local tooltip = C_Item.IsItemDataCachedByID(itemID) and C_TooltipInfo.GetBagItem(bag, slot)
	if not tooltip then
		return nil
	end
	for _, line in ipairs(tooltip.lines) do
		if line.leftText == LOCKED then
			return true
		end
	end
	unlocked[item] = not ns.LOCKBOXES[itemID] or nil
	return false
end

-- With one of these windows open the game sells, banks, mails or trades a used item (ContainerFrame.lua,
-- ContainerFrameItemButton_OnClick). The guild bank's loads on first use.
local TAKES_ITEMS = { "MerchantFrame", "BankFrame", "GuildBankFrame", "MailFrame", "TradeFrame" }
local function WindowTakesItems()
	for _, name in ipairs(TAKES_ITEMS) do
		local frame = _G[name]
		if frame and frame:IsShown() then
			return true
		end
	end
	return false
end

-- The action for the item in this slot, or nil and the reason. ns.GREYED and the reason for an item shown but
-- refused. Equipment set items and items being moved are left alone.
local function ActionFor(bag, slot)
	local itemID = C_Container.GetContainerItemID(bag, slot)
	local info = itemID and C_Container.GetContainerItemInfo(bag, slot)
	if not info then
		return nil, "empty slot"
	end
	local known = player or ReadPlayer()
	local lockNeed, scrollNeed = ns.LOCKBOXES[itemID], ns.SCROLLS[itemID]
	local equips, _, class, subclass
	if not lockNeed and not scrollNeed and known.disenchant then
		equips, _, class, subclass = select(4, C_Item.GetItemInfoInstant(itemID))
	end
	local levels = class and ns.DISENCHANT_LEVELS[class]
	if not (info.hasLoot or lockNeed or scrollNeed or levels and not ns.NeverDisenchant(itemID) and not Refused(itemID)) then
		return nil, "no action for this item"
	end
	if info.isLocked then
		return nil, "item busy"
	end
	if C_Container.GetContainerItemEquipmentSetInfo(bag, slot) then
		return nil, "in an equipment set"
	end
	if levels and IsPole(class, subclass) then
		return nil, "a fishing pole"
	end
	if levels and known.poleOn and (class == Enum.ItemClass.Weapon or HELD[equips]) then
		return nil, "may be put away for fishing"
	end
	-- The game's own bags offer Open for anything with loot in it (ContainerFrame.lua,
	-- Gamepad_IsOpenItemButtonContextActionValid): a clam, a crate, a lockbox. A locked one has to be picked first.
	if info.hasLoot or lockNeed then
		local locked = ns.StillLocked(bag, slot)
		if locked == nil then
			C_Item.GetItemInfo(itemID)
			ns.awaited[itemID] = true
			return nil, "item data not loaded"
		end
		if not locked then
			if not info.hasLoot then
				return nil, "no action for this item"
			end
			if WindowTakesItems() then
				return nil, "a window would take the item"
			end
			return ns.ACTIONS.open
		end
		if not lockNeed then
			return nil, "locked, and not by a lock Pick Lock or a key opens"
		end
	end
	local range = levels and levels[info.quality]
	if levels and not range then
		if info.quality then
			return nil, "no action for this item"
		end
		-- The quality comes with the item's data, which GetItemInfo asks the game for.
		C_Item.GetItemInfo(itemID)
		ns.awaited[itemID] = true
		return nil, "item data not loaded"
	end
	if lockNeed then
		if known.pickLock and known.lockRank >= lockNeed then
			return ns.ACTIONS.pickLock
		end
		local key = KeyFor(lockNeed)
		if key then
			return KeyAction(key)
		end
		return known.pickLock and ns.GREYED or nil, ("lock needs %d, no Pick Lock or usable key for it"):format(lockNeed)
	end
	if scrollNeed then
		if known.comprehend and known.scrollRank >= scrollNeed then
			return ns.ACTIONS.comprehend
		end
		return known.comprehend and ns.GREYED or nil, ("scroll needs Comprehension %d"):format(scrollNeed)
	end
	-- An item that starts a quest has the quest's ID and may not be flagged (ContainerFrame.lua, UpdateQuestItem).
	local quest = C_Container.GetContainerItemQuestInfo(bag, slot)
	if quest.isQuestItem or quest.questID then
		return ns.GREYED, "quest item"
	end
	-- Disenchanting can't be undone, so an item whose level and item set have not loaded is refused.
	local level, _, _, _, _, _, _, _, _, _, _, _, setID = select(4, C_Item.GetItemInfo(itemID))
	if not level then
		ns.awaited[itemID] = true
		return ns.GREYED, "item data not loaded"
	end
	-- The game's own table holds no skill rank for Disenchant on this client, only item levels
	-- (docs/design.md, "Seed tables").
	if level < range[1] or level > range[2] then
		return ns.GREYED, ("item level %d, Disenchant takes %d to %d"):format(level, range[1], range[2])
	end
	if info.quality == Enum.ItemQuality.Epic and not ns.options.allowEpics then
		return ns.GREYED, "epic, Disenchant Epics is off"
	end
	if setID and not ns.options.allowItemSets then
		return ns.GREYED, ("in item set %d, Disenchant Item Sets is off"):format(setID)
	end
	return ns.ACTIONS.disenchant
end

-- A working build's Test Marks gives an item with no action a stand-in (Troubleshooting.lua).
function ns.ActionFor(bag, slot)
	local action, reason = ActionFor(bag, slot)
	if action or not ns.TestAction then
		return action, reason
	end
	return ns.TestAction(bag, slot, reason)
end

-- What the use key does on an item, by the game's own name and icon: the spell, the key used on the box, or Open. Nothing for
-- a grey mark, which names no action. A Test Marks stand-in shows the action it stands in for.
function ns.ActionLabel(action)
	if not action or action.greyed then
		return
	end
	if action.itemID then
		return C_Item.GetItemNameByID(action.itemID), C_Item.GetItemIconByID(action.itemID)
	end
	if action.key == "open" then
		return CONTEXT_ACTION_LABEL_OPEN, action.icon
	end
	return C_Spell.GetSpellName(action.value), C_Spell.GetSpellTexture(action.value)
end
