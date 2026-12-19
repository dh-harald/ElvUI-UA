local E, L, V, P, G = unpack(ElvUI)
local _G = _G or getfenv()
local S = E:GetModule("Skins")

-- OpenMapVanilla (stitched world map): ElvUI's window around its map. The
-- addon draws the game's own border by itself; `OpenMapVanilla.SetBorder`
-- takes a replacement: how thick it is on each side, plus an `OnSize(full,
-- width, height)` that runs at once and after every switch between window and
-- full screen. With a replacement set, its border art and black background
-- are hidden and the skin places the title, the hint line and the buttons.
--
-- Frame levels: the panel is at the window's own level, the well behind the
-- map one above it, the map's content above both.

local BORDER = { left = 6, top = 26, right = 6, bottom = 20 }
local BUTTON_WIDTH, BUTTON_HEIGHT = 17, 16      -- S:StyleCloseButton's size
local BUTTON_INSET, BUTTON_GAP = 5, 3
-- Kept free on both sides of the centred title, for the two buttons.
local TITLE_MARGIN = 55

-- Opaque: the map does not fill its whole view at every zoom.
local WELL_COLOR = { 0, 0, 0, 1 }

local function CreateWell(window, view)
	local ok, well = pcall(CreateFrame, "Frame", nil, window)
	if not ok or not well then return end
	pcall(well.SetPoint, well, "TOPLEFT", view, "TOPLEFT", -1, 1)
	pcall(well.SetPoint, well, "BOTTOMRIGHT", view, "BOTTOMRIGHT", 1, -1)
	pcall(well.EnableMouse, well, false)
	local okLevel, level = pcall(window.GetFrameLevel, window)
	pcall(well.SetFrameLevel, well, ((okLevel and tonumber(level)) or 0) + 1)
	S:CreateSurface(well, WELL_COLOR)
end

local function PlaceButton(button, offset)
	pcall(button.SetWidth, button, BUTTON_WIDTH)
	pcall(button.SetHeight, button, BUTTON_HEIGHT)
	pcall(button.ClearAllPoints, button)
	pcall(button.SetPoint, button, "TOPRIGHT", _G.OpenMapVanillaFrame, "TOPRIGHT", -offset, -BUTTON_INSET)
end

local function PlaceLine(line, point, y)
	if not line then return end
	E:FontTemplate(line)
	pcall(line.ClearAllPoints, line)
	pcall(line.SetPoint, line, "CENTER", _G.OpenMapVanillaFrame, point, 0, y)
end

local function LoadSkin()
	local map, window = _G.OpenMapVanilla, _G.OpenMapVanillaFrame
	if type(map) ~= "table" or type(map.SetBorder) ~= "function" or not window or not map.view then return end
	local close, size = map.closeButton, map.sizeButton

	local panel = S:CreatePanel(window)
	CreateWell(window, map.view)
	if close then
		S:StyleCloseButton(close)
		PlaceButton(close, BUTTON_INSET)
	end
	if size then
		PlaceButton(size, BUTTON_INSET + BUTTON_WIDTH + BUTTON_GAP)
	end
	PlaceLine(map.title, "TOP", -BORDER.top / 2)
	PlaceLine(map.hint, "BOTTOM", BORDER.bottom / 2)

	-- Retail ElvUI's `S:HandleMaxMinFrame`: an up arrow enlarges, a down
	-- arrow shrinks.
	-- The panel is opaque in full screen: the action bars and data texts lie
	-- right under its edges there.
	BORDER.OnSize = function(full, width)
		if panel then
			local c = S.PANEL_COLOR
			pcall(panel.SetBackdropColor, panel, c[1], c[2], c[3], full and 1 or c[4])
		end
		if size then S:StyleSquareIconButton(size, full and "DOWN" or "UP") end
		if map.title then pcall(map.title.SetWidth, map.title, width - 2 * TITLE_MARGIN) end
		if map.hint then pcall(map.hint.SetWidth, map.hint, width - 2 * BORDER.left) end
	end
	map.SetBorder(BORDER)
end

S:AddAddOnSkin("OpenMapVanilla", LoadSkin)
