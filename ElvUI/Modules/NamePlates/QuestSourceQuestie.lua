local E, L, V, P, G = unpack(ElvUI)
local _G = _G or getfenv()
local NP = E:GetModule("NamePlates")

-- Questie (the vanilla add-on, folder "!Questie") as a quest source for the
-- nameplate quest icons (QuestIcons.lua). Its `QuestieItems` global is keyed
-- by item name, every language in one table, and an item's `drop` is keyed by
-- the names of the units that drop it:
--   ["Gray Bear Tongue"] = { drop = { ["Gray Bear"] = 2298, ... } }
--
-- The numbers are how many drops were recorded, not a chance: a rarely
-- killed unit has a low one however often it drops the item. So every unit
-- counts, as on Questie's own map.

local source = { name = "Questie" }

function source:IsAvailable()
	return type(_G.QuestieItems) == "table"
end

function source:GetItemDroppers(title, itemName)
	local item = QuestieItems[itemName]
	return type(item) == "table" and item.drop or nil
end

NP:RegisterQuestSource(source)
