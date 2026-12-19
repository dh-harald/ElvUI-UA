local E, L, V, P, G = unpack(ElvUI)
local _G = _G or getfenv()
local NP = E:GetModule("NamePlates")

-- unrealQuest as a quest source for the nameplate quest icons
-- (QuestIcons.lua). Its `UnrealQuestData` global holds pfQuest's records in
-- flat tables, so the pfQuest source reads them.
--
-- The name tables are one per language ("items_enUS"), packed into strings
-- until the add-on's Database module starts and unpacks the client's
-- language, or enUS when the data has none; `available` is set by then.
-- The add-on has no minimum drop chance setting; pfQuest's default applies.

local function NameTable(kind)
	local names = UnrealQuestData[kind .. "_" .. (GetLocale() or "enUS")]
	if type(names) ~= "table" then names = UnrealQuestData[kind .. "_enUS"] end
	if type(names) ~= "table" then return nil end
	return names
end

local function GetTables()
	local addon, data = _G.UnrealQuest, _G.UnrealQuestData
	if type(addon) ~= "table" or type(addon.GetModule) ~= "function" or type(data) ~= "table" then return nil end
	local database = addon:GetModule("Database")
	if type(database) ~= "table" or not database.available or type(data.items) ~= "table" then return nil end
	local itemNames, unitNames = NameTable("items"), NameTable("units")
	if not itemNames or not unitNames then return nil end
	return { items = data.items, itemNames = itemNames, unitNames = unitNames, refloot = data.refloot }
end

local function ForEachQuest(title, callback)
	local texts, quests = NameTable("quests"), UnrealQuestData.quests
	if not texts or type(quests) ~= "table" then return end
	local questID, text
	for questID, text in pairs(texts) do
		if type(text) == "table" and text.T == title then callback(quests[questID]) end
	end
end

NP:NewPfQuestSource("unrealQuest", GetTables, ForEachQuest)
