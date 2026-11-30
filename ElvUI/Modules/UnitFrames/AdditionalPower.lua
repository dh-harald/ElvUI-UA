-- Druid mana while a form shows rage or energy: retail ElvUI's separate
-- Additional Power bar (Elements/ClassBars.lua, Construct_AdditionalPowerBar
-- and the AdditionalHolder layout) with its own mover, "Additional Class
-- Power".
--
-- Data: UnitPower("player", 0) and UnitPowerMax("player", 0). On Unreal
-- Azeroth these return the real mana in Bear and Cat Form, where UnitMana and
-- UnitManaMax return the form's power even with a power type argument, and
-- UNIT_MANA keeps firing on the regeneration ticks, so the unit frame's own
-- UNIT_MANA update and poll keep the bar current. The 1.12.1 client has no
-- UnitPower; there the value is estimated (DruidManaEstimate.lua), and the
-- bar stays hidden while the estimate is unknown.
--
-- Settings (Settings/Profile.lua):
--   `units.player.classAdditional`  width, height, autoHide (hidden at full
--                                   mana), orientation, frameStrata,
--                                   frameLevel
--   `unitframe.altManaPowers.DRUID` Rage / Energy: show the bar while the
--                                   main power is that one
--
-- Layout as retail: the holder has the configured size and draws the 1px
-- black border; the bar sits inside it. The fill is the mana colour, the
-- empty part the same colour at the unit frames' 0.35 backdrop alpha.

local E, L, V, P, G = unpack(ElvUI)
local UF = E.UnitFrames

local MANA_POWER_TYPE = 0
local BORDER = 1
local BACKDROP_ALPHA = 0.35
local MOVER_NAME = "AdditionalPowerMover"
local WHITE = "Interface\\Buttons\\WHITE8x8"

-- Returns current and maximum mana, or nil when the client cannot tell them
-- apart from the form's power. A client whose UnitPower ignores the power
-- type argument returns rage or energy here; its maximum then equals the
-- form's own maximum. Without UnitPower the value is DruidManaEstimate.lua's.
local function ReadDruidMana()
	if not UnitPower then
		if UF.GetEstimatedDruidMana then return UF:GetEstimatedDruidMana() end
		return nil
	end

	local ok, cur = pcall(UnitPower, "player", MANA_POWER_TYPE)
	local okMax, max = pcall(UnitPowerMax, "player", MANA_POWER_TYPE)
	cur, max = ok and tonumber(cur), okMax and tonumber(max)
	if not cur or not max or max <= 0 then return nil end

	local okForm, formMax = pcall(UnitManaMax, "player")
	if okForm and tonumber(formMax) == max then return nil end
	return cur, max
end

-- The druid's mana while a form hides it, for the `mana:*` tags (Tags.lua):
-- the value this bar shows, nil in caster form or while unknown.
function UF:GetDruidMana()
	return ReadDruidMana()
end

local function MainPowerAllowed(token)
	local powers = E.db.unitframe.altManaPowers
	local druid = powers and powers.DRUID
	if not druid then return false end
	return (token == "RAGE" and druid.Rage) or (token == "ENERGY" and druid.Energy) or false
end

-- The holder starts at retail's default mover position; E:CreateMover
-- captures it as the reset point and then applies a saved one.
function UF:Construct_AdditionalPowerBar(frame)
	local holder = CreateFrame("Frame", "ElvUF_Player_AdditionalPowerBar", UIParent)
	holder:SetPoint("BOTTOM", UIParent, "BOTTOM", -136, 229)
	holder:SetWidth(260)
	holder:SetHeight(12)

	local border = holder:CreateTexture(nil, "BACKGROUND")
	border:SetTexture(WHITE)
	border:SetVertexColor(0, 0, 0, 1)
	border:SetAllPoints(holder)

	local bar = ElvUI.Util.CreateStatusBar(holder, { texture = self.GetBarTexture() })
	bar:SetPoint("TOPLEFT", holder, "TOPLEFT", BORDER, -BORDER)
	holder.bar = bar

	-- Custom Texts attached to "AdditionalPower" live here (UnitFrames.lua's
	-- UF:UpdateCustomTexts): above the bar, and hidden together with it.
	local textLayer = CreateFrame("Frame", nil, holder)
	textLayer:SetAllPoints(holder)
	holder.textLayer = textLayer

	holder:Hide()
	frame.AdditionalPower = holder

	E:CreateMover(holder, MOVER_NAME, L["Additional Class Power"])
	-- The mover handle is a child of the holder: keep it shown while the
	-- movers are unlocked.
	if E.RegisterMoverStateCallback then
		E:RegisterMoverStateCallback(function() UF:UpdateFrame(frame) end)
	end
	return holder
end

-- Size, strata and orientation are re-applied on every pass, so every
-- setting is live.
local function ApplyLayout(holder, db)
	local width, height = db.width or 260, db.height or 12
	holder:SetWidth(width)
	holder:SetHeight(height)
	pcall(holder.SetFrameStrata, holder, db.frameStrata or "LOW")
	pcall(holder.SetFrameLevel, holder, db.frameLevel or 1)

	-- Util.CreateStatusBar sizes its fill from the bar's own width, and only
	-- when the value or range changes: a new size forces a refill.
	local bar = holder.bar
	local barWidth, barHeight = width - 2 * BORDER, height - 2 * BORDER
	if bar.layoutWidth ~= barWidth or bar.layoutHeight ~= barHeight then
		bar:SetWidth(barWidth)
		bar:SetHeight(barHeight)
		bar.layoutWidth, bar.layoutHeight = barWidth, barHeight
		bar.barValue = nil
	end
	pcall(bar.SetFrameLevel, bar, (db.frameLevel or 1) + 1)
	pcall(holder.textLayer.SetFrameLevel, holder.textLayer, (db.frameLevel or 1) + 5)
	bar:SetOrientation(db.orientation or "HORIZONTAL")
end

function UF:UpdateAdditionalPower(frame)
	local holder = frame.AdditionalPower
	if not holder then return end

	local db = E.db.unitframe.units.player.classAdditional
	if not db then
		holder:Hide()
		return
	end

	local cur, max
	if MainPowerAllowed(self.PowerToken("player")) then
		cur, max = ReadDruidMana()
	end
	local shown = cur and not (db.autoHide and cur >= max)

	-- Unlocked movers show the bar wherever it is, full when there is no
	-- value to show.
	if E.moversUnlocked then
		shown = true
		if not cur then cur, max = 1, 1 end
	end
	if not shown then
		holder:Hide()
		return
	end

	ApplyLayout(holder, db)

	local bar = holder.bar
	local c = E.db.unitframe.colors.power.MANA
	bar:SetMinMaxValues(0, max)
	bar:SetValue(cur)
	ElvUI.Util.SetStatusBarTexture(bar, self.GetBarTexture())
	ElvUI.Util.SetStatusBarColor(bar, c.r, c.g, c.b, 1)
	ElvUI.Util.SetStatusBarBackgroundColor(bar, c.r, c.g, c.b, BACKDROP_ALPHA)
	holder:Show()
end
