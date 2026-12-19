local E, L, V, P, G = unpack(ElvUI)
local _G = _G or getfenv()
local NP = E:GetModule("NamePlates")

-- IDouQuest as a quest source for the nameplate quest icons
-- (QuestIcons.lua). Its `IDouQ_DB` global holds positional records, the name
-- first in each:
--   Q[quest id]  [10] = { item id, ... }, the items the quest asks for
--   I[item id]   [4] = { { unit id, chance }, ... }, the units dropping it
--   C[unit id]   [6] = { { item id, chance }, ... }, what the unit drops
-- The data is written in Chinese; at PLAYER_LOGIN the add-on replaces the
-- names with the client language's.
--
-- An item lists 25 units at most. For one with a full list the units' own
-- loot is searched instead.

local MIN_CHANCE = 1 -- percent, pfQuest's default
local MAX_LISTED = 25

local getn = ElvUI.Compat.getn
local cache = {}

local source = { name = "IDouQuest" }

function source:IsAvailable()
	local db = _G.IDouQ_DB
	return type(db) == "table" and type(db.I) == "table" and type(db.C) == "table" and type(db.Q) == "table"
end

-- The set of ids of the items named `itemName`: the ones the quests titled
-- `title` ask for, else all.
local function ItemIDs(db, title, itemName)
	local ids = {}
	local _, quest, itemID, item
	for _, quest in pairs(db.Q) do
		if quest[1] == title and type(quest[10]) == "table" then
			for _, itemID in pairs(quest[10]) do
				if db.I[itemID] and db.I[itemID][1] == itemName then ids[itemID] = true end
			end
		end
	end
	if next(ids) then return ids end
	for itemID, item in pairs(db.I) do
		if item[1] == itemName then ids[itemID] = true end
	end
	return ids
end

local function Counts(drop)
	return type(drop[2]) ~= "number" or drop[2] >= MIN_CHANCE
end

function source:GetItemDroppers(title, itemName)
	local key = title .. "\001" .. itemName
	if cache[key] then return cache[key] end
	local db = _G.IDouQ_DB
	local ids = ItemIDs(db, title, itemName)
	local names = {}
	local full = false
	local _, itemID, drop, unit
	for itemID in pairs(ids) do
		local drops = db.I[itemID][4]
		if type(drops) == "table" then
			if getn(drops) >= MAX_LISTED then full = true end
			for _, drop in pairs(drops) do
				unit = db.C[drop[1]]
				if unit and unit[1] and Counts(drop) then names[unit[1]] = true end
			end
		end
	end
	if full then
		for _, unit in pairs(db.C) do
			if unit[1] and type(unit[6]) == "table" then
				for _, drop in pairs(unit[6]) do
					if ids[drop[1]] and Counts(drop) then names[unit[1]] = true end
				end
			end
		end
	end
	cache[key] = names
	return names
end

NP:RegisterQuestSource(source)
