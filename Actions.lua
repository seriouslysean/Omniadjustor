-- What the use key does to one bag item, decided from IDs: the item's class and quality, the seed tables
-- and the player's known spells and skill ranks. Nothing reads item names or tooltip text.
local _, ns = ...

local DISENCHANT = 13262
local PICK_LOCK = 1804
local COMPREHEND_SCROLL = 1296017
local LOCKPICKING_SKILL = 633
local COMPREHENSION_SKILL = 3012

-- Each action's mark color: the game's epic purple for Disenchant, the class colors for class spells.
ns.ACTIONS = {
	disenchant = { type = "spell", value = DISENCHANT, color = ITEM_QUALITY_COLORS[Enum.ItemQuality.Epic].color },
	pickLock = { type = "spell", value = PICK_LOCK, color = RAID_CLASS_COLORS.ROGUE },
	comprehend = { type = "spell", value = COMPREHEND_SCROLL, color = RAID_CLASS_COLORS.MAGE },
}
for key, action in pairs(ns.ACTIONS) do
	action.key = key
end

-- The actions in a fixed order, for lines a person reads.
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

-- The best key in the bags for a lock: the one that opens the lowest level it still beats, so a better
-- key is kept for harder locks. The game refuses a key whose requirements the player does not meet.
local function KeyFor(need)
	local best, bestLevel
	for itemID, key in pairs(ns.KEYS) do
		if key.lock >= need and (not bestLevel or key.lock < bestLevel) and C_Item.GetItemCount(itemID) > 0
			and CanUseKey(key) then
			best, bestLevel = itemID, key.lock
		end
	end
	return best
end

local keyActions = {}
local function KeyAction(itemID)
	keyActions[itemID] = keyActions[itemID] or { key = "key", type = "item", value = "item:" .. itemID, itemID = itemID,
		color = RAID_CLASS_COLORS.ROGUE }
	return keyActions[itemID]
end

-- The action for the item in this slot, or nil and the reason. ns.GREYED and the reason for an item shown but
-- refused. Equipment set items and items being moved are left alone.
local function ActionFor(bag, slot)
	local info = C_Container.GetContainerItemInfo(bag, slot)
	if not info or info.isLocked then
		return nil, info and "item busy" or "empty slot"
	end
	if C_Container.GetContainerItemEquipmentSetInfo(bag, slot) then
		return nil, "in an equipment set"
	end
	local itemID = info.itemID
	local lockNeed = ns.LOCKBOXES[itemID]
	if lockNeed then
		-- An opened box can be looted, not picked again.
		if info.hasLoot then
			return nil, "box already open"
		end
		if Known(PICK_LOCK) and Rank(LOCKPICKING_SKILL) >= lockNeed then
			return ns.ACTIONS.pickLock
		end
		local key = KeyFor(lockNeed)
		if key then
			return KeyAction(key)
		end
		return Known(PICK_LOCK) and ns.GREYED or nil, ("lock needs %d, no Pick Lock or usable key for it"):format(lockNeed)
	end
	local scrollNeed = ns.SCROLLS[itemID]
	if scrollNeed then
		if Known(COMPREHEND_SCROLL) and Rank(COMPREHENSION_SKILL) >= scrollNeed then
			return ns.ACTIONS.comprehend
		end
		return Known(COMPREHEND_SCROLL) and ns.GREYED or nil, ("scroll needs Comprehension %d"):format(scrollNeed)
	end
	if Known(DISENCHANT) and not ns.NeverDisenchant(itemID) then
		local levels = ns.DISENCHANT_LEVELS[select(6, C_Item.GetItemInfoInstant(itemID))]
		local range = levels and levels[info.quality]
		if range then
			-- An item that starts a quest has the quest's ID and may not be flagged (ContainerFrame.lua, UpdateQuestItem).
			local quest = C_Container.GetContainerItemQuestInfo(bag, slot)
			if quest.isQuestItem or quest.questID then
				return ns.GREYED, "quest item"
			end
			-- Disenchanting can't be undone, so an item whose level and item set have not loaded is refused.
			-- Asking loads it, and GET_ITEM_INFO_RECEIVED reads the marks again.
			local level, _, _, _, _, _, _, _, _, _, _, _, setID = select(4, C_Item.GetItemInfo(itemID))
			if not level then
				return ns.GREYED, "item data not loaded"
			end
			-- The game's own table holds no skill rank for Disenchant on this client, only item levels
			-- (docs/design.md, "Seed tables").
			if level < range[1] or level > range[2] then
				return ns.GREYED, ("item level %d, Disenchant takes %d to %d"):format(level, range[1], range[2])
			end
			if info.quality == Enum.ItemQuality.Epic and not ns.charDB.allowEpics then
				return ns.GREYED, "epic, Disenchant Epics is off"
			end
			if setID and not ns.charDB.allowItemSets then
				return ns.GREYED, ("in item set %d, Disenchant Item Sets is off"):format(setID)
			end
			return ns.ACTIONS.disenchant
		end
	end
	return nil, "no action for this item"
end

-- A working build's Test Marks gives an item with no action a stand-in (Troubleshooting.lua).
function ns.ActionFor(bag, slot)
	local action, reason = ActionFor(bag, slot)
	if action or not ns.TestAction then
		return action, reason
	end
	return ns.TestAction(bag, slot, reason)
end

-- What the use key does on an item, by the game's own name and icon: the spell, or the key used on the box. Nothing for
-- a grey mark, which names no action, or a Test Marks stand-in, which has no spell.
function ns.ActionLabel(action)
	if not action or action.greyed or action.test then
		return
	end
	if action.itemID then
		return C_Item.GetItemNameByID(action.itemID), C_Item.GetItemIconByID(action.itemID)
	end
	return C_Spell.GetSpellName(action.value), C_Spell.GetSpellTexture(action.value)
end
