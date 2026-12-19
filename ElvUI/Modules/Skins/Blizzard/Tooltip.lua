-- Tooltip skin -- real ElvUI's Modules/Skins/Blizzard/Tooltip.lua
-- (ElvUI-vanilla/): a flat "Transparent" body with a 1px border on every
-- GameTooltip-type frame, and an ElvUI status bar texture with its own
-- backdrop on GameTooltipStatusBar.
--
-- Deliberate exception to this project's "never colour a native backdrop"
-- rule, limited to this frame family and to colour calls only (no backdrop
-- table swap):
--   * DisableDrawLayer("BACKGROUND")/("BORDER") has no visible effect on
--     GameTooltip on UA, so the native backdrop cannot be switched off;
--   * on UA a backdrop colour set on GameTooltip also lands on ItemRefTooltip
--     (the <Backdrop> is shared per template) but was measured not to reach
--     DropDownList, so the spill stays inside the tooltip family, which is
--     skinned the same way anyway. The legacy client applies it per frame.
--     Side effect on UA: a GameTooltipTemplate tooltip of another addon, not
--     in TOOLTIPS, loses its fill as well. An addon skin puts its tooltip on
--     the list with `S:AddSkinnedTooltip`.
--
-- Both native backdrop colours get alpha 0. The visible body is a child frame
-- placed one frame level BELOW the tooltip: the lines are the tooltip's own
-- regions, and a child at a lower level draws under them (measured on UA),
-- whereas one at the default child level would cover the text. It carries
-- backdropfadecolor at tooltip.colorAlpha plus the 1px border, 4 units inside
-- the frame edge (the native fill starts 5 in, GameTooltipTemplate
-- BackgroundInsets; the lines start 10 in). The native fill texture cannot
-- serve as the body: it has an alpha of its own, so even colorAlpha 1 leaves
-- it see-through. A tooltip at level 0 is raised to 1 so there is room below.
--
-- Colours and the level are re-applied on OnShow, and on the frame AFTER any
-- of these tooltips hides. The native GameTooltip_OnHide resets both backdrop
-- colours, and on UA that reset reaches every tooltip of the template: hiding
-- GameTooltip brings the native look back on an open ItemRefTooltip. A colour
-- set from an OnHide hook of the same frame does not hold against that reset
-- on UA (measured), one set on the next frame does, with no visible flicker.
-- On the legacy client the reset stays on the hiding tooltip, which OnShow
-- covers anyway.
--
-- Height, anchoring and text of the status bar belong to the Tooltip module
-- (TT:SetupHealthBar), as in real ElvUI.

local E, L, V, P, G = unpack(ElvUI)
local _G = _G or getfenv()
local S = E:GetModule("Skins")

local TOOLTIPS = { "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2", "WorldMapTooltip" }

local BACKDROP_INSET = 4

-- The insets and tile size are spelled out because on UA SetBackdrop leaves a
-- number the table omits at its previous value. A frame that already had the
-- native tooltip backdrop keeps insets of 5, a gap between border and fill, and
-- a tile size of 16, which draws the same fill colour visibly lighter.
local FLAT_BACKDROP = {
	bgFile = "Interface\\Buttons\\WHITE8x8",
	edgeFile = "Interface\\Buttons\\WHITE8x8",
	edgeSize = 1,
	tileSize = 0,
	insets = { left = 0, right = 0, top = 0, bottom = 0 },
}

local function BorderColor()
	local c = E.db.general and E.db.general.bordercolor
	if c then return c.r, c.g, c.b end
	return 0, 0, 0
end

local function PlaceBackdrop(tt)
	local backdrop = tt.elvTooltipBackdrop
	if not backdrop then return end

	local okLevel, level = pcall(tt.GetFrameLevel, tt)
	level = (okLevel and tonumber(level)) or 1
	if level < 1 then
		pcall(tt.SetFrameLevel, tt, 1)
		level = 1
	end
	pcall(backdrop.SetFrameLevel, backdrop, level - 1)
end

local function ApplyColors(tt)
	local fill = E.db.general and E.db.general.backdropfadecolor
	local r, g, b = 0.06, 0.06, 0.06
	if fill then r, g, b = fill.r, fill.g, fill.b end
	local alpha = (E.db.tooltip and E.db.tooltip.colorAlpha) or 0.8

	pcall(tt.SetBackdropColor, tt, r, g, b, 0)
	pcall(tt.SetBackdropBorderColor, tt, 0, 0, 0, 0)

	local backdrop = tt.elvTooltipBackdrop
	if backdrop then
		pcall(backdrop.SetBackdropColor, backdrop, r, g, b, alpha)
		local br, bg, bb = BorderColor()
		pcall(backdrop.SetBackdropBorderColor, backdrop, br, bg, bb, 1)
	end

	PlaceBackdrop(tt)
end

local function AnchorBackdrop(tt, backdrop)
	pcall(backdrop.ClearAllPoints, backdrop)
	pcall(backdrop.SetPoint, backdrop, "TOPLEFT", tt, "TOPLEFT", BACKDROP_INSET, -BACKDROP_INSET)
	pcall(backdrop.SetPoint, backdrop, "BOTTOMRIGHT", tt, "BOTTOMRIGHT", -BACKDROP_INSET, BACKDROP_INSET)
end

-- `backdrop` is an optional frame of the tooltip's owner to draw the body on,
-- instead of a new one.
local function CreateBackdrop(tt, backdrop)
	if tt.elvTooltipBackdrop then return end

	if not backdrop then
		local ok, frame = pcall(CreateFrame, "Frame", nil, tt)
		if not ok or not frame then return end
		backdrop = frame
	end

	AnchorBackdrop(tt, backdrop)
	pcall(backdrop.SetBackdrop, backdrop, FLAT_BACKDROP)
	pcall(backdrop.EnableMouse, backdrop, false)
	backdrop.elvSurface = true

	tt.elvTooltipBackdrop = backdrop
end

local function ReapplyAll()
	local i
	for i = 1, table.getn(TOOLTIPS) do
		local tt = _G[TOOLTIPS[i]]
		if tt and tt.elvTooltipBackdrop then
			ApplyColors(tt)
		end
	end
end

-- A hidden frame whose OnUpdate hides it again and re-applies every skinned
-- tooltip's colours, so each Show() yields exactly one pass on the next frame.
local reapplyFrame

local function ScheduleReapply()
	if not reapplyFrame then
		local ok, frame = pcall(CreateFrame, "Frame")
		if not ok or not frame then return end
		frame:Hide()
		frame:SetScript("OnUpdate", function()
			frame:Hide()
			ReapplyAll()
		end)
		reapplyFrame = frame
	end
	reapplyFrame:Show()
end

local function SkinTooltip(tt, backdrop)
	CreateBackdrop(tt, backdrop)
	ApplyColors(tt)

	local okShow = S:TryHookScript(tt, "OnShow", function() ApplyColors(tt) end)
	local okHide = S:TryHookScript(tt, "OnHide", ScheduleReapply)
	if not okShow or not okHide then
		S:ReportSkinProblem()
	end
end

-- The bar's own backdrop sits one unit outside the bar, one frame level
-- below it, so the fill texture draws on top of it.
local function SkinStatusBar()
	local bar = _G.GameTooltipStatusBar
	if not bar then return end

	pcall(bar.SetStatusBarTexture, bar, (E.media and E.media.normTex) or "Interface\\Buttons\\WHITE8x8")

	if bar.elvBackdrop then return end
	local ok, backdrop = pcall(CreateFrame, "Frame", nil, bar)
	if not ok or not backdrop then return end

	pcall(backdrop.SetPoint, backdrop, "TOPLEFT", bar, "TOPLEFT", -1, 1)
	pcall(backdrop.SetPoint, backdrop, "BOTTOMRIGHT", bar, "BOTTOMRIGHT", 1, -1)
	local okLevel, level = pcall(bar.GetFrameLevel, bar)
	level = (okLevel and tonumber(level)) or 1
	if level > 0 then
		pcall(backdrop.SetFrameLevel, backdrop, level - 1)
	end
	pcall(backdrop.EnableMouse, backdrop, false)
	E:SetTemplate(backdrop, "Transparent")
	backdrop.elvSurface = true

	bar.elvBackdrop = backdrop
end

-- ItemRefTooltip's close button, as real ElvUI's S:HandleCloseButton does:
-- the shared ElvUI close button (17x16, bordered "x"). The native anchor is
-- TOPRIGHT (+1, 0), which would put the smaller button on the frame edge,
-- outside the flat body that starts BACKDROP_INSET units in, so it is moved
-- inside it (pfUI uses the same -6, -6).
local function SkinItemRefCloseButton()
	local button = _G.ItemRefCloseButton
	local tooltip = _G.ItemRefTooltip
	if not button or not tooltip then return end

	S:StyleCloseButton(button)
	pcall(button.ClearAllPoints, button)
	pcall(button.SetPoint, button, "TOPRIGHT", tooltip, "TOPRIGHT", -6, -6)
end

local skinLoaded = false

local function LoadSkin()
	skinLoaded = true
	local i
	for i = 1, table.getn(TOOLTIPS) do
		local tt = _G[TOOLTIPS[i]]
		if tt then
			SkinTooltip(tt)
		end
	end

	SkinStatusBar()
	SkinItemRefCloseButton()
end

-- Gives another addon's GameTooltip-type frame the look of the native ones and
-- keeps it in the colour passes above. `backdrop` is optional, see
-- `CreateBackdrop`: a Lua-created tooltip on UA does not take a child with it
-- when it hides, so an owner that already shows and hides a child in step with
-- the tooltip hands that frame over. Returns false, changing nothing, while
-- the tooltip skin is off.
function S:AddSkinnedTooltip(name, backdrop)
	local tt = _G[name]
	if not skinLoaded or not tt then return false end
	table.insert(TOOLTIPS, name)
	SkinTooltip(tt, backdrop)
	return true
end

-- Gives a tooltip's body the size of a `width` x `height` tooltip, held at
-- `point`, the corner the tooltip grows from. Without `point` the body follows
-- the tooltip again.
--
-- For a tooltip that gets lines added after the client refilled it, on every
-- frame: on UA a body anchored to both corners is drawn at the size the refill
-- gave the tooltip, and re-anchoring or resizing it after the lines were added
-- comes too late for that frame. A size that stays the same between frames
-- holds (all measured).
function S:SetTooltipBodySize(tt, point, width, height)
	local backdrop = tt.elvTooltipBackdrop
	if not backdrop then return end
	if not point then
		AnchorBackdrop(tt, backdrop)
		return
	end

	local x, y = 0, 0
	if string.find(point, "LEFT") then x = BACKDROP_INSET elseif string.find(point, "RIGHT") then x = -BACKDROP_INSET end
	if string.find(point, "TOP") then y = -BACKDROP_INSET elseif string.find(point, "BOTTOM") then y = BACKDROP_INSET end
	pcall(backdrop.ClearAllPoints, backdrop)
	pcall(backdrop.SetPoint, backdrop, point, tt, point, x, y)
	pcall(backdrop.SetWidth, backdrop, width - BACKDROP_INSET * 2)
	pcall(backdrop.SetHeight, backdrop, height - BACKDROP_INSET * 2)
end

S:AddBlizzardSkin("tooltip", LoadSkin)
