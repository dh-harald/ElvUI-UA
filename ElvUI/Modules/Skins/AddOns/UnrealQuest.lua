local E, L, V, P, G = unpack(ElvUI)
local _G = _G or getfenv()
local S = E:GetModule("Skins")
local TT = E:GetModule("Tooltip")

local getn = ElvUI.Compat.getn
local find = string.find
local gsub = string.gsub

-- unrealQuest: its tooltips, its quest tracker, and ElvUI's Quest Log kept in
-- charge of its own window. The settings window keeps the addon's own look.
--
-- Without UnrealUI the addon draws tooltips in three ways:
--   * Over a creature, quest object or item it covers GameTooltip with a
--     window of its own, on which it reprints GameTooltip's lines above the
--     quest progress. The copy loses every colour written into the text (UA's
--     GetText returns the text without its escapes), draws its own health bar
--     and stays on screen after GameTooltip is gone. This is replaced: the
--     quest lines are added to GameTooltip itself and no window is shown.
--   * The map's "equipped item" tooltips next to a loot item: GameTooltip-type
--     frames, dressed by the tooltip skin.
--   * The map's pick list and loot list: plain frames painted by
--     `Client.ApplyFlatTooltipStyle`, recoloured to ElvUI's tooltip colours.
--
-- All of it goes through functions on the addon's public `UnrealQuest` table,
-- which it looks up on every call, so replacing a field is enough.

local FLAT_COLOR = { r = 0.06, g = 0.06, b = 0.06 }
local CHECK_INTERVAL = 0.1

local UQ, Client

-- ---------------------------------------------------------------------------
-- Quest lines in GameTooltip
-- ---------------------------------------------------------------------------

local entity

-- The lines last asked for: entity key, data stamp, list, and the time until
-- which they are handed out again without asking the addon.
local cache = {}

-- What GameTooltip carries now: the entity key, the stamp of its data, the
-- number of lines above ours, and how many are ours.
local added = { count = 0, base = 0 }

-- The entity key of the unit the tooltip was last seen naming.
local unitKey

local function StripColors(text)
	text = gsub(text, "|c%x%x%x%x%x%x%x%x", "")
	text = gsub(text, "|r", "")
	return text
end

local function LineText(index)
	local label = _G["GameTooltipTextLeft" .. index]
	local text = label and label:GetText()
	if type(text) ~= "string" or text == "" then return nil end
	return text
end

-- The addon's own conditions for leaving GameTooltip alone: its quest dialogue
-- is open, the tooltip is one it filled itself (a minimap pin, a tracker row),
-- or the cursor is over the open world map.
local function StandsDown()
	return entity.suppressed or Client.IsGameTooltipAddonOwned() or Client.IsCursorOverOpenWorldMap()
end

local function QuestLines(key)
	-- An object's or bag item's tooltip asks for them on every frame.
	local now = GetTime()
	if cache.key == key and now < cache.expires then return cache.lines, cache.stamp end
	cache.expires = now + CHECK_INTERVAL

	local matcher = UQ:GetModule("ObjectiveMatch")
	local config = UQ:GetModule("Config")
	local database = UQ:GetModule("Database")

	local minimum, maximum, ready, revision
	if database and (not config or config:Get("tooltipRespawnTimers") ~= false) then
		minimum, maximum, ready, revision = database:GetEntityRespawn(key)
	end

	local stamp = tostring(matcher and matcher.questStamp) .. ":" .. tostring(minimum) .. ":"
		.. tostring(maximum) .. ":" .. tostring(ready) .. ":" .. tostring(revision)
	if cache.key == key and cache.stamp == stamp then return cache.lines, stamp end

	local built = entity:BuildLines(key, minimum, maximum) or {}
	local lines = {}
	-- A quest object often shares its name with the quest; the title is not
	-- printed twice then.
	local first = built[1]
	local start = 1
	if first and (first.questTitleKey == key or UQ.NameKey(first.text) == key) then start = 2 end
	local i
	for i = start, getn(built) do
		table.insert(lines, built[i])
	end

	cache.key, cache.stamp, cache.lines = key, stamp, lines
	return lines, stamp
end

-- Whether the lines added last are still there. A refill of the tooltip wipes
-- them, and the count alone does not tell: another addon may add lines too.
local function StillThere(tt, key)
	if added.key ~= key then return false end
	if added.count == 0 then return true end
	if tt:NumLines() < added.base + added.count then return false end
	local text = LineText(added.base + 1)
	return text ~= nil and StripColors(text) == added.first
end

local function Append(tt, key, lines, stamp)
	added.key, added.stamp = key, stamp
	added.base, added.count = tt:NumLines(), getn(lines)
	added.first = lines[1] and StripColors(lines[1].text)
	local i
	for i = 1, added.count do
		local line = lines[i]
		tt:AddLine(line.text, line.r or 1, line.g or 1, line.b or 1)
	end
end

-- GameTooltipTemplate's layout: 10 units around the text, 2 between lines, and
-- a line as tall as its font size.
local TEXT_INSET, LINE_GAP, FONT_SIZE = 10, 2, 12

-- The fixed size the tooltip skin's body has now, nil while it follows
-- GameTooltip. See S:SetTooltipBodySize.
local body

local function ReleaseBody()
	if not body then return end
	body = nil
	S:SetTooltipBodySize(GameTooltip)
end

-- The corner GameTooltip keeps in place when it grows.
local function FixedCorner(tt)
	if E.private.tooltip.enable and E.db.tooltip.cursorAnchor then return "TOPLEFT" end
	local ok, point = pcall(tt.GetPoint, tt, 1)
	return ok and type(point) == "string" and point or "BOTTOMRIGHT"
end

-- Measured from the lines: the frame's own size counts only if it is larger,
-- as it may still be the one from before the lines were added.
local function FitBody(tt, key, stamp)
	local now = GetTime()
	if body and body.key == key and body.stamp == stamp and now < body.expires then return end

	local width, height = 0, TEXT_INSET * 2 - LINE_GAP
	local i
	for i = 1, tt:NumLines() do
		local label = _G["GameTooltipTextLeft" .. i]
		local drawn = label:GetStringWidth() or 0
		if drawn > width then width = drawn end
		local _, size = label:GetFont()
		height = height + (tonumber(size) or FONT_SIZE) + LINE_GAP
	end
	width = math.max(width + TEXT_INSET * 2, tt:GetWidth() or 0)
	height = math.max(height, tt:GetHeight() or 0)

	local point = FixedCorner(tt)
	local same = body and body.point == point and body.width == width and body.height == height
	body = body or {}
	body.key, body.stamp, body.expires = key, stamp, now + CHECK_INTERVAL
	body.point, body.width, body.height = point, width, height
	if not same then S:SetTooltipBodySize(tt, point, width, height) end
end

-- Our relayout keeps a world object's tooltip on screen after the cursor has
-- left it, and no unit or event tells that it has. The client's refill does: it
-- comes on every frame of the hover and then stops. `fills` counts the
-- consecutive frames whose refill wiped our lines, `quiet` the frames since the
-- last one.
local LEFT_FRAMES = 3
local refill = { fills = 0, quiet = 0 }

-- Whether the tooltip is an object's and went without a refill this frame. It
-- is hidden on the LEFT_FRAMESth such frame in a row.
local function HasLeftObject(tt, text, lastText)
	if refill.fills < 2 or text ~= lastText or not added.key or added.count == 0
			or not StillThere(tt, added.key) then
		refill.quiet = 0
		return false
	end
	refill.quiet = refill.quiet + 1
	if refill.quiet >= LEFT_FRAMES then
		refill.fills, refill.quiet = 0, 0
		tt:Hide()
	end
	return true
end

-- The Tooltip module asks for our lines from inside its own pass over a unit
-- or item tooltip.
local function AddLines(tt)
	if tt ~= GameTooltip then return end
	ReleaseBody()
	refill.fills = 0
	local text = LineText(1)
	local key = text and UQ.NameKey(StripColors(text))
	if not key or StandsDown() then
		added.key = nil
		return
	end
	if StillThere(tt, key) then return end
	local lines, stamp = QuestLines(key)
	Append(tt, key, lines, stamp)
end

-- An empty name would be found in every text.
local function NamesUnit(text, unit)
	if not unit or not UnitExists(unit) then return false end
	local name = UnitName(unit)
	return name ~= nil and name ~= "" and find(text, name, 1, true) ~= nil
end

-- New quest progress or respawn data while the tooltip stays open. Fewer lines
-- than before are left to the next fill.
local function UpdateShown(tt, key, isUnit)
	local lines, stamp = QuestLines(key)
	if added.stamp == stamp then return end
	local count = getn(lines)
	if added.count == 0 then
		Append(tt, key, lines, stamp)
		if count == 0 then return end
	else
		added.stamp = stamp
		if count ~= added.count then return end
		local i
		for i = 1, count do
			local label, line = _G["GameTooltipTextLeft" .. (added.base + i)], lines[i]
			label:SetText(line.text)
			label:SetTextColor(line.r or 1, line.g or 1, line.b or 1)
		end
		added.first = StripColors(lines[1].text)
	end
	TT:Relayout(tt)
	-- Otherwise the changed count reads as a new fill of this unit.
	if isUnit then TT.lastNumLines = tt:NumLines() end
end

-- Everything the Tooltip module makes no pass over (objects, and units and
-- items while that module is off) gets its lines here. The client refills such
-- a tooltip without an event, so a changed name or line count is checked at
-- once, the rest every CHECK_INTERVAL.
local lastText, lastCount
local nextCheck = 0

local function CheckTooltip()
	local tt = GameTooltip
	local text = LineText(1)
	if not text then
		ReleaseBody()
		return
	end
	local now = GetTime()
	if HasLeftObject(tt, text, lastText) then return end
	if text == lastText and tt:NumLines() == lastCount and now < nextCheck then
		refill.fills = 0
		return
	end
	nextCheck = now + CHECK_INTERVAL

	local key = UQ.NameKey(StripColors(text))
	local standsDown = StandsDown()
	if body and (body.key ~= key or standsDown) then ReleaseBody() end
	if key and not standsDown then
		local named = NamesUnit(text, TT.currentUnit) or NamesUnit(text, "mouseover")
		local isUnit = named and E.private.tooltip.enable
		if named then
			unitKey = key
		elseif unitKey == key then
			-- The tooltip of a unit the cursor has left, on its way out. Show()
			-- from here would keep it on screen.
			return
		end
		if StillThere(tt, key) then
			-- A unit fill the module has not rewritten yet is left to it.
			if not isUnit or tt:NumLines() == TT.lastNumLines then UpdateShown(tt, key, isUnit) end
		elseif not isUnit then
			local lines, stamp = QuestLines(key)
			Append(tt, key, lines, stamp)
			refill.fills = not named and refill.key == key and refill.fills + 1 or 1
			refill.key = key
			if added.count > 0 then
				TT:Relayout(tt)
				FitBody(tt, key, stamp)
			else
				ReleaseBody()
			end
		end
	end

	lastText, lastCount = text, tt:NumLines()
end

local function InstallQuestLines()
	entity = UQ:GetModule("EntityTooltip")
	if not entity or type(entity.BuildLines) ~= "function" or type(entity.Refresh) ~= "function" then return end

	-- Refresh builds and shows the covering window. Over the open world map it
	-- does something else, which stays: it closes the tooltip of a creature
	-- behind the map.
	local refresh = entity.Refresh
	entity.Refresh = function(self, fromShow)
		if Client.IsCursorOverOpenWorldMap() then refresh(self, fromShow) end
	end

	TT:AddUnitLineProvider(AddLines)
	TT:AddItemLineProvider(AddLines)

	-- The client refills the tooltip of a hovered world object on every frame,
	-- wiping added lines. GameTooltip's own OnUpdate runs after that refill
	-- (measured on UA), so lines added there are the ones drawn; a child
	-- frame's OnUpdate runs before it and its lines never reach the screen.
	local original = GameTooltip:GetScript("OnUpdate")
	GameTooltip:SetScript("OnUpdate", function(a1, a2)
		local caller = this
		if original then original(a1, a2) end
		this = caller
		pcall(CheckTooltip)
		this = caller
	end)

	-- The body is released on the next frame, and only if GameTooltip is still
	-- hidden: a refill that hides and shows it again must leave the size alone.
	local releaser = CreateFrame("Frame")
	releaser:Hide()
	releaser:SetScript("OnUpdate", function()
		releaser:Hide()
		if not GameTooltip:IsShown() then ReleaseBody() end
	end)

	local watcher = CreateFrame("Frame", nil, GameTooltip)
	watcher:SetScript("OnHide", function()
		if body then releaser:Show() end
		added.key = nil
		unitKey = nil
		lastText = nil
	end)
end

-- ---------------------------------------------------------------------------
-- The map's own tooltips and lists
-- ---------------------------------------------------------------------------

-- A tooltip created in Lua does not take a child frame with it when it hides
-- on UA, so the body is a sibling, shown and hidden along with the tooltip.
local compareBodies = {}

local function DressCompareTooltip(tooltip, name)
	local body = compareBodies[name]
	if body == nil then
		body = CreateFrame("Frame", nil, tooltip:GetParent())
		body:SetFrameStrata(tooltip:GetFrameStrata())
		body:Hide()
		if not S:AddSkinnedTooltip(name, body) then body = false end
		compareBodies[name] = body
	end
	if body then body:Show() end
end

local function HideCompareBodies()
	local name, body
	for name, body in pairs(compareBodies) do
		if body then body:Hide() end
	end
end

local function InstallTooltipLook()
	local styleShared, hideCompare = Client.StyleSharedTooltip, Client.HideItemCompare
	if type(styleShared) == "function" and type(hideCompare) == "function" then
		Client.StyleSharedTooltip = function(tooltip, name)
			if type(name) == "string" and find(name, "^UnrealQuestLootCompare") then
				pcall(DressCompareTooltip, tooltip, name)
				return true
			end
			return styleShared(tooltip, name)
		end
		Client.HideItemCompare = function()
			HideCompareBodies()
			return hideCompare()
		end
	end

	local applyFlat = Client.ApplyFlatTooltipStyle
	if type(applyFlat) == "function" then
		Client.ApplyFlatTooltipStyle = function(frame, name, inset)
			local done = applyFlat(frame, name, inset)
			if not done then return done end
			local fill = E.db.general.backdropfadecolor or FLAT_COLOR
			local border = E.db.general.bordercolor or FLAT_COLOR
			pcall(frame.SetBackdropColor, frame, fill.r, fill.g, fill.b, E.db.tooltip.colorAlpha or 0.8)
			local edges = frame.unrealQuestEdges or {}
			local i
			for i = 1, getn(edges) do
				pcall(edges[i].SetVertexColor, edges[i], border.r, border.g, border.b, 1)
			end
			return done
		end
	end
end

-- ---------------------------------------------------------------------------
-- Quest Log
-- ---------------------------------------------------------------------------

-- The addon redraws the native Quest Log as a two-page parchment window unless
-- UnrealUI is there. It moves the same widgets ElvUI's Quest Log skin lays
-- out, so while that skin is on, the addon is told that a host owns the
-- window. Its additions (levels, buttons, flags, rewards) stay, in the flat
-- look and the light text colours it has for a dark window.
local function KeepQuestLog()
	local log = UQ:GetModule("StandaloneQuestLog")
	if not log or log.mode then return end
	log.mode = "host"
	Client.UsesQuestLogTexturedButtons = function() return false end
	Client.IsUnrealUIFlatModernTheme = function() return true end
end

-- ---------------------------------------------------------------------------
-- Quest tracker
-- ---------------------------------------------------------------------------

-- The tracker on the screen and its copy on the world map: one widget set,
-- drawn from the retail tracker's sheet, repainted flat. Only the look is
-- touched, never what is shown or hidden: OpenMapVanilla takes the map copy
-- over in full screen and leaves it out of its window. Everything is painted
-- on textures, with no frame added: OpenMapVanilla moves the copy between
-- parents and sets every frame level in it anew.
--
-- Kept, because they carry information: the quest title colours and the
-- objective marks.
--
-- The addon paints again on every redraw, so what it changes there (opacity,
-- fold marks, progress, pager, item buttons) is repainted from wrapped Client
-- functions; the rest is done once per widget.

local WHITE = "Interface\\Buttons\\WHITE8x8"
local PLUS = { 0.045, 0.475, 0.085, 0.925 }
local MINUS = { 0.545, 0.975, 0.085, 0.925 }
local RULE_ALPHA = 0.15
local FOLLOWING_ALPHA = 0.2
local HOVER_ALPHA = 0.16
local HEADER_BUTTON_GLYPH = 12
local ZONE_GLYPH = 10
local SEARCH_TEXTURE = "Interface\\AddOns\\ElvUI\\Media\\Textures\\UI-Searchbox-Icon"
-- The magnifier fills only the top left 13 of the file's 16 pixels.
local SEARCH_EXTENT = 13 / 16
local SEARCH_GLYPH = 12
-- The colour of the plus/minus glyph next to it.
local GLYPH_COLOR = { 1, 0.66, 0 }
local PAGER_BUTTON = 16
local CHECK_INSET = 4

-- The hover textures of the quest rows, recoloured with the value colour.
local rowHovers = {}

local function PaintRowHover(texture)
	local c = (E.media and E.media.rgbvaluecolor) or S.ACCENT_COLOR
	pcall(texture.SetVertexColor, texture, c[1], c[2], c[3], HOVER_ALPHA)
end

local function RecolorRowHovers()
	local i
	for i = 1, getn(rowHovers) do
		PaintRowHover(rowHovers[i])
	end
end

-- Turns one of the addon's textures into a plain colour. Its texture
-- coordinates still point at a piece of the sheet.
local function Flatten(texture)
	pcall(texture.SetTexture, texture, WHITE)
	pcall(texture.SetTexCoord, texture, 0, 1, 0, 1)
end

local function NewTexture(frame, layer, file)
	local ok, texture = pcall(frame.CreateTexture, frame, nil, layer)
	if not ok or not texture then return nil end
	pcall(texture.SetTexture, texture, file)
	return texture
end

local function PaintGlyph(texture, folded, size)
	if not texture then return end
	local c = folded and PLUS or MINUS
	pcall(texture.SetTexture, texture, S.PLUS_MINUS_TEXTURE)
	pcall(texture.SetTexCoord, texture, c[1], c[2], c[3], c[4])
	pcall(texture.SetWidth, texture, size)
	pcall(texture.SetHeight, texture, size)
end

-- Fill, border and hover border of a small button.
local function DressButton(button)
	if not button or button.elvStyled then return end
	button.elvStyled = true
	local fill = NewTexture(button, "BACKGROUND", WHITE)
	if fill then
		local c = S.WIDGET_COLOR
		pcall(fill.SetAllPoints, fill, button)
		pcall(fill.SetVertexColor, fill, c[1], c[2], c[3], 1)
	end
	S:CreateIconEdges(button)
	S:CreateHoverBorder(button)
end

-- The addon's own bed and icon are recoloured from three places it keeps
-- private; with the fields empty it leaves the arrow alone.
local function StylePagerArrow(arrow, iconName)
	if not arrow or arrow.elvStyled then return end
	if arrow.unrealQuestBed then pcall(arrow.unrealQuestBed.Hide, arrow.unrealQuestBed) end
	if arrow.unrealQuestIcon then pcall(arrow.unrealQuestIcon.Hide, arrow.unrealQuestIcon) end
	arrow.unrealQuestBed, arrow.unrealQuestIcon = nil, nil
	pcall(arrow.SetWidth, arrow, PAGER_BUTTON)
	pcall(arrow.SetHeight, arrow, PAGER_BUTTON)
	DressButton(arrow)

	local icon = NewTexture(arrow, "ARTWORK", S.SQUARE_BUTTON_TEXTURE)
	if not icon then return end
	local c = S.SQUARE_BUTTON_TEXCOORDS[iconName]
	pcall(icon.SetTexCoord, icon, c[1], c[2], c[3], c[4])
	pcall(icon.SetWidth, icon, S.SQUARE_ICON_SIZE)
	pcall(icon.SetHeight, icon, S.SQUARE_ICON_SIZE)
	pcall(icon.SetPoint, icon, "CENTER", arrow, "CENTER", 0, 0)
	arrow.elvArrow = icon
end

local function PaintPagerArrow(arrow)
	local icon = arrow and arrow.elvArrow
	if not icon then return end
	local enabled = arrow.unrealQuestEnabled and true or false
	pcall(icon.SetDesaturated, icon, not enabled)
	pcall(icon.SetAlpha, icon, enabled and 1 or 0.5)
end

-- The "All areas" checkbox. The box's texture is not kept in a field, but it
-- is alone on its layer; the tick is.
local function StyleAreaToggle(box)
	if not box or box.elvStyled then return end
	pcall(box.DisableDrawLayer, box, "ARTWORK")
	DressButton(box)
	local tick = box.unrealQuestMark
	if not tick then return end
	Flatten(tick)
	pcall(tick.ClearAllPoints, tick)
	pcall(tick.SetPoint, tick, "TOPLEFT", box, "TOPLEFT", CHECK_INSET, -CHECK_INSET)
	pcall(tick.SetPoint, tick, "BOTTOMRIGHT", box, "BOTTOMRIGHT", -CHECK_INSET, CHECK_INSET)
	pcall(tick.SetVertexColor, tick, S.ACCENT_COLOR[1], S.ACCENT_COLOR[2], S.ACCENT_COLOR[3], 1)
end

-- Everything that fades with the addon's background opacity setting.
local function PaintTrackerWindow(window, percent)
	if not window or not window.elvStyled then return end
	local scale = math.max(0, math.min(100, tonumber(percent) or 100)) / 100
	local general = E.db.general
	local fill = general.backdropfadecolor or FLAT_COLOR
	local header = general.backdropcolor or FLAT_COLOR
	local border = general.bordercolor or FLAT_COLOR

	local texture = window.unrealQuestBackground
	if texture then pcall(texture.SetVertexColor, texture, fill.r, fill.g, fill.b, scale) end
	texture = window.unrealQuestHeaderArt
	if texture then pcall(texture.SetVertexColor, texture, header.r, header.g, header.b, scale) end
	texture = window.elvHeaderLine
	if texture then pcall(texture.SetVertexColor, texture, border.r, border.g, border.b, scale) end
	local edges = window.unrealQuestEdges or {}
	local i
	for i = 1, getn(edges) do
		pcall(edges[i].SetVertexColor, edges[i], border.r, border.g, border.b, scale)
	end
end

local function StyleTrackerWindow(window)
	if not window or window.elvStyled then return end
	window.elvStyled = true
	local headerHeight = tonumber(Client.TRACKER_HEADER_HEIGHT) or 24

	local header = window.unrealQuestHeaderArt
	if header then
		Flatten(header)
		pcall(header.ClearAllPoints, header)
		pcall(header.SetPoint, header, "TOPLEFT", window, "TOPLEFT", 1, -1)
		pcall(header.SetPoint, header, "BOTTOMRIGHT", window, "TOPRIGHT", -1, -headerHeight + 1)
	end
	local line = NewTexture(window, "OVERLAY", WHITE)
	if line then
		pcall(line.SetPoint, line, "TOPLEFT", window, "TOPLEFT", 0, -headerHeight + 1)
		pcall(line.SetPoint, line, "TOPRIGHT", window, "TOPRIGHT", 0, -headerHeight + 1)
		pcall(line.SetHeight, line, 1)
		window.elvHeaderLine = line
	end
	local title = window.unrealQuestTitle
	if title then
		pcall(title.SetTextColor, title, S.ACCENT_COLOR[1], S.ACCENT_COLOR[2], S.ACCENT_COLOR[3])
	end
	if window.unrealQuestFollowingBackground then Flatten(window.unrealQuestFollowingBackground) end

	local collapse = window.unrealQuestCollapse
	if collapse then
		if collapse.unrealQuestGlow then pcall(collapse.unrealQuestGlow.Hide, collapse.unrealQuestGlow) end
		collapse.unrealQuestGlow = nil
		DressButton(collapse)
		PaintGlyph(collapse.unrealQuestArt, collapse.unrealQuestFolded, HEADER_BUTTON_GLYPH)
	end
	local finder = window.unrealQuestNpcFinder
	if finder then
		DressButton(finder)
		local icon = finder.unrealQuestIcon
		if icon then
			pcall(icon.SetTexture, icon, SEARCH_TEXTURE)
			pcall(icon.SetTexCoord, icon, 0, SEARCH_EXTENT, 0, SEARCH_EXTENT)
			pcall(icon.SetVertexColor, icon, GLYPH_COLOR[1], GLYPH_COLOR[2], GLYPH_COLOR[3], 1)
			pcall(icon.SetWidth, icon, SEARCH_GLYPH)
			pcall(icon.SetHeight, icon, SEARCH_GLYPH)
		end
	end
end

local function StyleTrackerRow(row, kind)
	row.elvStyled = true
	if kind == "zone" then
		local bar = row.unrealQuestZoneBar
		if bar then
			Flatten(bar)
			pcall(bar.ClearAllPoints, bar)
			pcall(bar.SetPoint, bar, "BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
			pcall(bar.SetPoint, bar, "BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
			pcall(bar.SetHeight, bar, 1)
			pcall(bar.SetVertexColor, bar, 1, 1, 1, RULE_ALPHA)
		end
	elseif kind == "quest" and row.unrealQuestHover then
		table.insert(rowHovers, row.unrealQuestHover)
		PaintRowHover(row.unrealQuestHover)
	end
end

local function StyleTracker(tracker)
	StyleTrackerWindow(tracker.window)
	StyleTrackerWindow(tracker.mapWindow)
	StyleAreaToggle(tracker.areaToggle)
	local pagers = { tracker.hudPager or false, tracker.mapPager or false }
	local i
	for i = 1, 2 do
		local pager = pagers[i]
		if pager then
			StylePagerArrow(pager.previous, "LEFT")
			StylePagerArrow(pager.next, "RIGHT")
		end
	end
	tracker:ApplyBackgroundOpacity()
	-- The next refresh redraws both, which is what styles the rows.
	tracker.dirty = true
	tracker.mapDirty = true
end

-- Runs `after(result, ...)` behind a Client function and returns its result.
-- None of these takes more than five arguments or returns more than one value.
local function After(name, after)
	local original = Client[name]
	if type(original) ~= "function" then return end
	Client[name] = function(a, b, c, d, e)
		local result = original(a, b, c, d, e)
		pcall(after, result, a, b, c, d, e)
		return result
	end
end

local function InstallTrackerLook()
	local tracker = UQ:GetModule("TrackerFrame")
	if not tracker or type(Client.GetTrackerRow) ~= "function" then return end

	After("SetTrackerBackgroundOpacity", function(_, window, percent)
		PaintTrackerWindow(window, percent)
	end)
	After("SetTrackerFollowingOpacity", function(_, window)
		local glow = window and window.elvStyled and window.unrealQuestFollowingBackground
		if glow then
			glow:SetVertexColor(S.ACCENT_COLOR[1], S.ACCENT_COLOR[2], S.ACCENT_COLOR[3], FOLLOWING_ALPHA)
		end
	end)
	After("SetTrackerCollapsed", function(_, window, collapsed)
		local button = window and window.elvStyled and window.unrealQuestCollapse
		if button then PaintGlyph(button.unrealQuestArt, collapsed, HEADER_BUTTON_GLYPH) end
	end)
	After("GetTrackerRow", function(row, _, kind)
		if row and not row.elvStyled then StyleTrackerRow(row, kind) end
	end)
	After("SetTrackerZoneFolded", function(_, row, folded)
		if row then PaintGlyph(row.unrealQuestZoneFold, folded, ZONE_GLYPH) end
	end)
	-- Retail ElvUI's progress colours, red over yellow to green. Not from
	-- E:ColorGradient, which stays between the first two colours below 100%. A
	-- finished objective keeps the addon's green, which is its text colour too.
	After("SetTrackerRowProgress", function(_, row, fraction)
		local fill = row and row.unrealQuestBarFill
		if not fill or type(fraction) ~= "number" or fraction >= 1 then return end
		fill:SetVertexColor(math.min(0.8, 1.6 * (1 - fraction)), math.min(0.8, 1.6 * fraction), 0, 1)
	end)
	After("SetTrackerRowItem", function(button)
		if button then S:CreateIconEdges(button) end
	end)
	After("SetTrackerPager", function(_, pager)
		if not pager then return end
		PaintPagerArrow(pager.previous)
		PaintPagerArrow(pager.next)
	end)
	E.valueColorUpdateFuncs[RecolorRowHovers] = true

	if tracker.window then
		StyleTracker(tracker)
	elseif type(tracker.OnInit) == "function" then
		local init = tracker.OnInit
		tracker.OnInit = function(self)
			init(self)
			if self.window then pcall(StyleTracker, self) end
		end
	end
end

-- ---------------------------------------------------------------------------
-- Quest number badges
-- ---------------------------------------------------------------------------

-- The numbered badges of the tracker, the game's world map and OpenMapVanilla's
-- map: a ring and a number in the quest's own colour, the one its objective
-- dots have, with nothing behind them. The followed quest's yellow disc would
-- fill the ring, so the addon's gold circle, which runs around it, stands in.

-- White between two dark rims: tinted, the rims stay dark.
local RING_TEXTURE = "Interface\\AddOns\\ElvUI\\Media\\Textures\\questRing"
-- A bold face whatever the UI font is: the client has no bold flag.
local NUMBER_FONT = "Interface\\AddOns\\ElvUI\\Media\\Fonts\\Expressway.ttf"
-- `x`, `y`: a centred outlined text is drawn about two pixels right of and
-- below its anchor on UA, measured at both sizes; this moves it back.
local TRACKER_NUMBER = { size = 9, x = -1.2, y = 1 }
local MAP_NUMBER = { size = 13, x = -0.8, y = 0.8 }
-- The tracker's badge is 16 wide by itself, too tight for two digits. The
-- larger one keeps its centre and reaches 1 over the row on each side.
local TRACKER_BADGE = 18
local TRACKER_BADGE_CENTER = 8

local function PaintRing(texture, r, g, b)
	if not texture then return end
	pcall(texture.SetTexture, texture, RING_TEXTURE)
	pcall(texture.SetTexCoord, texture, 0, 1, 0, 1)
	pcall(texture.SetVertexColor, texture, r, g, b, 1)
end

local function PaintHalo(texture)
	if not texture or texture.elvStyled then return end
	texture.elvStyled = true
	pcall(texture.SetTexture, texture, Client.FOLLOWED_QUEST_CIRCLE_TEXTURE)
	pcall(texture.SetTexCoord, texture, 0, 1, 0, 1)
	pcall(texture.SetVertexColor, texture, 1, 1, 1, 1)
end

-- `point`, `x`: where on `frame` the middle of the badge is.
local function PaintNumber(label, number, look, frame, point, x, r, g, b)
	if not label then return end
	if not label.elvFontSize then
		E:FontTemplate(label, NUMBER_FONT, look.size, "OUTLINE")
		pcall(label.ClearAllPoints, label)
		pcall(label.SetPoint, label, "CENTER", frame, point, x + look.x, look.y)
	end
	pcall(label.SetText, label, tostring(number))
	pcall(label.SetTextColor, label, r, g, b)
	pcall(label.Show, label)
end

local function InstallQuestBadges()
	if type(UQ.GetQuestColor) ~= "function" or type(Client.FOLLOWED_QUEST_CIRCLE_TEXTURE) ~= "string" then return end

	-- A quest's number is its place in this list.
	After("SetTrackerRowQuestNumber", function(drawn, row, number)
		local state = UQ:GetModule("QuestState")
		local quest = drawn and state and state:GetOrderedQuests()[number]
		if not quest or not row.unrealQuestQuestNumberText then return end
		local r, g, b = UQ.GetQuestColor(quest)
		pcall(row.unrealQuestQuestNumber.Hide, row.unrealQuestQuestNumber)
		local ring = row.unrealQuestQuestNumberBackground
		PaintRing(ring, r, g, b)
		pcall(ring.SetWidth, ring, TRACKER_BADGE)
		pcall(ring.SetHeight, ring, TRACKER_BADGE)
		pcall(ring.ClearAllPoints, ring)
		pcall(ring.SetPoint, ring, "CENTER", row, "LEFT", TRACKER_BADGE_CENTER, 0)
		PaintNumber(row.unrealQuestQuestNumberText, number, TRACKER_NUMBER, row, "LEFT", TRACKER_BADGE_CENTER, r, g, b)
	end)

	-- The pin's own texture is the glyph. It is the frame that takes the mouse,
	-- so the glyph is made transparent, as the addon does past number 25.
	After("SetWorldMapQuestNumber", function(drawn, pin, number)
		local quest = drawn and pin.unrealQuestQuest
		if not quest or not Client.SetWorldMapPinLabel(pin, "") then return end
		local r, g, b = UQ.GetQuestColor(quest)
		pcall(pin.unrealQuestTexture.SetVertexColor, pin.unrealQuestTexture, 1, 1, 1, 0)
		PaintRing(pin.unrealQuestCircleLayer.unrealQuestTexture, r, g, b)
		PaintRing(pin.unrealQuestHoverLayer.unrealQuestTexture, r, g, b)
		PaintHalo(pin.unrealQuestGlowLayer.unrealQuestTexture)
		PaintNumber(pin.unrealQuestLabel, number, MAP_NUMBER, pin, "CENTER", 0, r, g, b)
	end)

	-- OpenMapVanilla draws its own buttons and puts each on its map with this
	-- call, right after drawing the number.
	local map = _G.OpenMapVanilla
	local api = type(map) == "table" and map.API
	if type(api) ~= "table" or type(api.AddPinWorld) ~= "function" then return end
	local add = api.AddPinWorld
	api.AddPinWorld = function(self, owner, button, x, y, options)
		local added = add(self, owner, button, x, y, options)
		local pin = owner == "unrealQuest" and button.what == "number" and button.pin
		if pin and pin.quests and button.circle and button.text then
			local r, g, b = UQ.GetQuestColor(pin.quests[1])
			pcall(button.tex.Hide, button.tex)
			PaintRing(button.circle, r, g, b)
			PaintRing(button.hover, r, g, b)
			PaintHalo(button.glow)
			PaintNumber(button.text, pin.n, MAP_NUMBER, button, "CENTER", 0, r, g, b)
		end
		return added
	end
end

local function LoadSkin()
	UQ = _G.UnrealQuest
	Client = type(UQ) == "table" and UQ.Client
	if type(Client) ~= "table" or type(UQ.GetModule) ~= "function" then return end
	-- With UnrealUI loaded the addon already follows that interface.
	if _G.UnrealUI then return end

	local skins = E.private.skins.blizzard
	local tooltipSkin = skins.enable and skins.tooltip
	if tooltipSkin or E.private.tooltip.enable then InstallQuestLines() end
	if tooltipSkin then InstallTooltipLook() end
	if skins.enable and skins.quest then KeepQuestLog() end
	InstallQuestBadges()
	InstallTrackerLook()
end

S:AddAddOnSkin("unrealQuest", LoadSkin)
