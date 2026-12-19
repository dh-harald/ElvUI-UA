local E, L, V, P, G = unpack(ElvUI)
local _G = _G or getfenv()
local NP = E:GetModule("NamePlates")

-- pfQuest and its forks as quest sources for the nameplate quest icons
-- (QuestIcons.lua): which units drop a quest item, from the add-on's own
-- database. Each is used only when its add-on is loaded.
-- - pfQuest (shagu/pfQuest): the globals `pfDB`, `pfQuest`, `pfQuest_config`.
-- - EH_Quest: a fork under pfQuest's own globals, so the pfQuest source
--   serves it too. It ships Chinese names only.
-- - KoQuest: a fork with the "pf" of every global renamed to "Ko".
--
-- The item is looked up among the quest's own item objectives (the quest
-- record's `obj.I`), else by name over the whole item database. Its droppers
-- are the units of its loot (`U`) and of its reference loot tables (`R`) at
-- or above the minimum drop chance, percent. Answers are kept for the
-- session: the database does not change.

-- A quest source over a database in pfQuest's format. `GetTables` returns
-- nil while the add-on's data is not usable, else a table of:
--   items      [item id] = { U = { [unit id] = chance }, R = { [ref id] = chance } }
--   itemNames  [item id] = name
--   unitNames  [unit id] = name
--   refloot    [ref id] = { U = { [unit id] = ... } }, optional
--   minChance  the lowest drop chance that counts, percent, optional (1)
-- `ForEachQuest(title, callback)` calls back with the record of every quest
-- of that title.
function NP:NewPfQuestSource(name, GetTables, ForEachQuest)
	local source = { name = name }
	local cache = {}
	local idsByName = {}

	function source:IsAvailable()
		return GetTables() ~= nil
	end

	-- The ids of the items the quests titled `title` ask for under `itemName`.
	local function QuestItemIDs(db, title, itemName)
		local ids = {}
		ForEachQuest(title, function(quest)
			local items = type(quest) == "table" and type(quest.obj) == "table" and quest.obj.I
			if type(items) ~= "table" then return end
			local _, itemID
			for _, itemID in pairs(items) do
				if db.itemNames[itemID] == itemName then table.insert(ids, itemID) end
			end
		end)
		return ids
	end

	-- The ids of every item named `itemName`.
	local function ItemIDsByName(db, itemName)
		local ids = idsByName[itemName]
		if ids then return ids end
		ids = {}
		local itemID, itemLabel
		for itemID, itemLabel in pairs(db.itemNames) do
			if itemLabel == itemName then table.insert(ids, itemID) end
		end
		idsByName[itemName] = ids
		return ids
	end

	local function AddDroppers(db, names, itemID, minChance)
		local item = db.items[itemID]
		if type(item) ~= "table" then return end
		local units = db.unitNames
		local unit, chance
		if type(item.U) == "table" then
			for unit, chance in pairs(item.U) do
				if chance >= minChance and units[unit] then names[units[unit]] = true end
			end
		end
		if type(item.R) == "table" and type(db.refloot) == "table" then
			local ref
			for ref, chance in pairs(item.R) do
				local loot = db.refloot[ref]
				if chance >= minChance and type(loot) == "table" and type(loot.U) == "table" then
					for unit in pairs(loot.U) do
						if units[unit] then names[units[unit]] = true end
					end
				end
			end
		end
	end

	function source:GetItemDroppers(title, itemName)
		local db = GetTables()
		if not db then return nil end
		local minChance = tonumber(db.minChance) or 1
		local key = title .. "\001" .. itemName .. "\001" .. minChance
		if cache[key] then return cache[key] end
		local ids = QuestItemIDs(db, title, itemName)
		if ids[1] == nil then ids = ItemIDsByName(db, itemName) end
		local names = {}
		local i
		for i = 1, ElvUI.Compat.getn(ids) do
			AddDroppers(db, names, ids[i], minChance)
		end
		cache[key] = names
		return names
	end

	self:RegisterQuestSource(source)
	return source
end

-- pfQuest or a fork of it whose globals start with `prefix`. The quest is
-- found by title in the add-on's own quest log table (`questlog`, keyed by
-- quest id); the minimum drop chance is its own setting (`mindropchance`),
-- so these are the units it marks on its map.
local function RegisterFork(name, prefix)
	local function GetTables()
		local db = _G[prefix .. "DB"]
		if type(db) ~= "table" or type(db.items) ~= "table" or type(db.units) ~= "table" then return nil end
		if type(db.items.data) ~= "table" or type(db.items.loc) ~= "table" or type(db.units.loc) ~= "table" then
			return nil
		end
		local config = _G[prefix .. "Quest_config"]
		return {
			items = db.items.data,
			itemNames = db.items.loc,
			unitNames = db.units.loc,
			refloot = type(db.refloot) == "table" and db.refloot.data or nil,
			minChance = type(config) == "table" and config.mindropchance or nil,
		}
	end

	local function ForEachQuest(title, callback)
		local db, addon = _G[prefix .. "DB"], _G[prefix .. "Quest"]
		local log = type(addon) == "table" and addon.questlog
		local quests = type(db.quests) == "table" and db.quests.data
		if type(log) ~= "table" or type(quests) ~= "table" then return end
		local questID, data
		for questID, data in pairs(log) do
			local id = tonumber(questID)
			if id and type(data) == "table" and data.title == title then callback(quests[id]) end
		end
	end

	NP:NewPfQuestSource(name, GetTables, ForEachQuest)
end

RegisterFork("pfQuest", "pf")
RegisterFork("KoQuest", "Ko")
