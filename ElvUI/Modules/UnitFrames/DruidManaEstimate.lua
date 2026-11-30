-- Estimated mana of a druid in Bear or Cat Form, for a client without
-- UnitPower (1.12.1): there UnitMana reports only the form's rage or energy.
-- Method of the DruidBar addon (SkaDemon), re-implemented; read by
-- AdditionalPower.lua through UF:GetEstimatedDruidMana().
--
-- What the 1.12.1 client does (measured, level 12 druid):
--   * Entering a form, the shapeshift's mana cost is never shown in caster
--     form: a UNIT_MANA already carrying the new power type comes first, then
--     UNIT_DISPLAYPOWER at the same GetTime(). That UNIT_MANA is the cost, not
--     a regeneration tick.
--   * In form, UNIT_MANA keeps firing on every server regeneration tick (2s
--     apart) while the hidden mana changes, and stops once it is full.
--   * Leaving a form costs nothing; UNIT_DISPLAYPOWER brings the real value.
--
-- So in form:
--   * a power type change (caster -> form, or a powershift between forms)
--     subtracts the form spell's mana cost, read from its spellbook tooltip;
--   * every later UNIT_MANA adds one tick: 15 + Spirit/5 outside the five-
--     second rule, Reflection's 5% per rank of that inside it, five times
--     that under Innervate, plus 2/5 of the gear's mp5 (LibItemBonusLib-1.0)
--     either way;
--   * no tick for TICK_GRACE seconds after the five-second rule has run out
--     means the mana is full (regeneration outside the rule never stops
--     before that);
--   * Intellect changes move the maximum by 15 mana per point.
-- Logging in, or reloading, while in form leaves the value unknown until the
-- next caster form reading.

local E, L, V, P, G = unpack(ElvUI)
local UF = E.UnitFrames
local _G = _G or getfenv()

-- E.myclass is set only in OnInitialize, after this file has run.
local _, playerClass = UnitClass("player")
if playerClass ~= "DRUID" or UnitPower then return end

local FIVE_SECOND_RULE = 5
-- A regeneration tick follows the end of the five-second rule within 2s.
local TICK_GRACE = 3
-- The cost UNIT_MANA and UNIT_DISPLAYPOWER of one shapeshift arrive together;
-- regeneration ticks are 2s apart.
local SHIFT_WINDOW = 0.5
local MANA_PER_INTELLECT = 15
local INNERVATE_FACTOR = 5
local REFLECTION_PER_RANK = 0.05
-- Restoration tree, Reflection (tier 3).
local REFLECTION_TAB, REFLECTION_INDEX = 3, 6
local INNERVATE_ICON = "Spell_Nature_Lightning"
local FORM_ICONS = {
	[1] = "Ability_Racial_BearForm", -- rage: Bear / Dire Bear Form
	[3] = "Ability_Druid_CatForm", -- energy: Cat Form
}
local SCAN_TOOLTIP = "ElvUI_DruidManaScanTooltip"

local state = {
	known = false, -- a caster form value has been seen
	cur = 0, max = 0,
	intellect = 0,
	powerType = nil,
	lastSpend = 0, -- start of the current five-second rule
	lastTick = 0,
	shiftTime = 0,
}

local function EffectiveStat(index)
	local ok, _, effective = pcall(UnitStat, "player", index)
	return (ok and tonumber(effective)) or 0
end

local scanTooltip
local function GetScanTooltip()
	if not scanTooltip then
		local ok, tip = pcall(CreateFrame, "GameTooltip", SCAN_TOOLTIP, nil, "GameTooltipTemplate")
		if not ok or not tip then return nil end
		scanTooltip = tip
	end
	return scanTooltip
end

-- Mana cost of the form that shows `powerType`, from line 2 of its spellbook
-- tooltip ("100 Mana"). The last matching spellbook entry is the highest
-- rank (Dire Bear Form after Bear Form). The tooltip is hidden after every
-- scan; an unowned tooltip is not filled, hence SetOwner on each call.
local function ScanFormCost(powerType)
	local icon = FORM_ICONS[powerType]
	local tip = icon and GetScanTooltip()
	if not tip then return 0 end

	local numTabs = GetNumSpellTabs() or 0
	local _, _, offset, numSpells = GetSpellTabInfo(numTabs)
	local total = (offset or 0) + (numSpells or 0)
	local index, i
	for i = 1, total do
		local texture = GetSpellTexture(i, BOOKTYPE_SPELL or "spell")
		if texture and string.find(texture, icon) then index = i end
	end
	if not index then return 0 end

	tip:SetOwner(UIParent, "ANCHOR_NONE")
	tip:ClearLines()
	tip:SetSpell(index, BOOKTYPE_SPELL or "spell")
	local region = _G[SCAN_TOOLTIP .. "TextLeft2"]
	local text = region and region:GetText()
	tip:Hide()
	if not text then return 0 end
	local _, _, cost = string.find(text, "(%d+)")
	return tonumber(cost) or 0
end

local function HasInnervate()
	local i = 1
	while true do
		local ok, texture = pcall(UnitBuff, "player", i)
		if not ok or not texture then return false end
		if string.find(texture, INNERVATE_ICON) then return true end
		i = i + 1
	end
end

local function GearPerTick()
	local lib = LibStub and LibStub("LibItemBonusLib-1.0", true)
	if not lib then return 0 end
	local ok, mp5 = pcall(lib.GetBonus, lib, "MANAREG")
	return ((ok and tonumber(mp5)) or 0) * 2 / 5
end

local function TickAmount(now)
	local spirit = 15 + EffectiveStat(5) / 5
	local fromSpirit
	if HasInnervate() then
		fromSpirit = spirit * INNERVATE_FACTOR
	elseif now - state.lastSpend < FIVE_SECOND_RULE then
		local _, _, _, _, rank = GetTalentInfo(REFLECTION_TAB, REFLECTION_INDEX)
		fromSpirit = spirit * REFLECTION_PER_RANK * (tonumber(rank) or 0)
	else
		fromSpirit = spirit
	end
	return fromSpirit + GearPerTick()
end

-- A drop while already in caster form is mana spent: the five-second rule
-- starts. Leaving a form only replaces the estimate with the real value.
local function ReadCaster()
	local cur, max = UnitMana("player"), UnitManaMax("player")
	if state.known and state.powerType == 0 and cur < state.cur then
		state.lastSpend = GetTime()
	end
	state.cur, state.max = cur, max
	state.intellect = EffectiveStat(4)
	state.known = max > 0
end

local function UpdateIntellect()
	local intellect = EffectiveStat(4)
	if intellect ~= state.intellect then
		state.max = state.max + (intellect - state.intellect) * MANA_PER_INTELLECT
		state.intellect = intellect
		if state.cur > state.max then state.cur = state.max end
	end
end

local function OnEvent()
	-- The two events without a unit argument always concern the player.
	if event ~= "PLAYER_ENTERING_WORLD" and event ~= "PLAYER_AURAS_CHANGED"
		and arg1 ~= "player" then return end

	local powerType = UnitPowerType("player")
	local now = GetTime()
	if powerType == 0 then
		ReadCaster()
		state.powerType = 0
		return
	end

	if event == "UNIT_MAXMANA" or event == "UNIT_INVENTORY_CHANGED"
		or event == "PLAYER_AURAS_CHANGED" then
		if state.known then UpdateIntellect() end
		return
	end

	if powerType ~= state.powerType then
		-- A shapeshift into this form. Unknown after a login in form.
		if state.known and state.powerType ~= nil then
			state.cur = state.cur - ScanFormCost(powerType)
			if state.cur < 0 then state.cur = 0 end
		end
		state.powerType = powerType
		state.shiftTime, state.lastSpend, state.lastTick = now, now, now
		return
	end

	if event == "UNIT_MANA" and state.known and now - state.shiftTime > SHIFT_WINDOW then
		state.cur = state.cur + TickAmount(now)
		if state.cur > state.max then state.cur = state.max end
		state.lastTick = now
	end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("UNIT_MANA")
frame:RegisterEvent("UNIT_MAXMANA")
frame:RegisterEvent("UNIT_DISPLAYPOWER")
frame:RegisterEvent("UNIT_INVENTORY_CHANGED")
frame:RegisterEvent("PLAYER_AURAS_CHANGED")
frame:SetScript("OnEvent", OnEvent)

-- Returns the estimated current and maximum mana, or nil while unknown.
-- Called from the unit frame update, so the "no tick means full" rule is
-- applied here rather than on a timer of its own.
function UF:GetEstimatedDruidMana()
	if not state.known or not state.powerType or state.powerType == 0 then return nil end
	local now = GetTime()
	if state.cur < state.max
		and now - state.lastSpend > FIVE_SECOND_RULE + TICK_GRACE
		and now - state.lastTick > TICK_GRACE then
		state.cur = state.max
	end
	return math.floor(state.cur), state.max
end
