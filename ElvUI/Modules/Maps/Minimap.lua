-- Minimap module.
--
-- Repositions/resizes the Blizzard Minimap into a plain square ElvUI-style
-- holder with a border, hides the default chrome (border textures, zoom
-- buttons, toggle button), draws the PvP-colored zone name on the map, repositions the calendar/mail/battlefield-queue icons, persists/
-- restores zoom level, and switches to mouse-wheel zoom. Ported from real
-- ElvUI's Modules/Maps/Minimap.lua (ElvUI-vanilla), scoped down --
-- deliberately NOT included: the right-click menu, Farm Mode.
--
-- Settings coverage, against real ElvUI's actual config table
-- (ElvUI-vanilla/ElvUI_Config/Maps.lua's `minimap` group):
--   - size, locationText (SHOW/HIDE/MOUSEOVER), locationFont/locationFontSize/
--     locationFontOutline, resetZoom (enable+time), icons (calendar/mail/
--     battlefield position/scale/offset + calendar's private hideCalendar
--     toggle) -> IMPLEMENTED below, all live (no /reload needed) via
--     M:UpdateSettings(), matching real ElvUI's own MM:UpdateSettings().
--   - `enable` itself stays reload-required (private, one-shot Initialize
--     check) -- matches real ElvUI's own design (the PRIVATE_RL/
--     StaticPopup call in its `set`), not a limitation introduced here.
--
-- The zone name is drawn by a child frame at the minimap buttons' frame
-- level, in the minimap's own strata: that is what keeps it above the map
-- surface on UA, the same as the calendar/mail icons.
--
-- Never call MinimapZoomIn:Click()/MinimapZoomOut:Click() -- Button:Click()
-- is confirmed broken on UA. Minimap:SetZoom/:GetZoom are used directly
-- instead.
--
-- Note: SetSize() doesn't exist on the 1.12.1 API -- SetWidth/SetHeight
-- only (see Core/GameMenu.lua, which already avoids it).
--
-- SetMaskTexture leaving the map circular on UA is a no-op, not a bug --
-- left as-is intentionally, don't try to fix. The wheel catcher below is a
-- `CreateFrame("ScrollFrame", ...)`, not a plain Frame: OnMouseWheel only
-- fires on a ScrollFrame on this client, matching LibConfig-1.0's own
-- dropdown-menu workaround for the same limitation.

local E, L, V, P, G = unpack(ElvUI)
local _G = _G or getfenv()
local M = E:NewModule("Minimap", "AceEvent-3.0")
E.Minimap = M
local LSM = LibStub("LibSharedMedia-3.0", true)

-- Settings: `V.general.minimap` / `P.general.minimap`
-- (Settings/Private.lua, Settings/Profile.lua).

-- LibDBIcon-1.0 (and everything else that places things around the
-- minimap) asks this global for the minimap's shape on EVERY reposition;
-- it defaults to "ROUND" when nobody defines it, which is why third-party
-- minimap buttons ride an invisible circle around our square map. The
-- library already handles "SQUARE" fully -- see its own `minimapShapes`
-- table -- so nothing needs patching in it, this declaration IS the fix.
-- Real ElvUI does exactly the same thing (ElvUI-vanilla/ElvUI/
-- Modules/Maps/Minimap.lua:42), also at file scope: LibDBIcon defers its
-- initial pass to PLAYER_LOGIN specifically to "let any GetMinimapShape
-- addons load up", and file scope runs long before that, so icons come up
-- square on the very first frame rather than snapping over later.
--
-- Deliberately NOT unconditional, unlike real ElvUI's: if this module is
-- switched off the Minimap stays round, and claiming otherwise would push
-- everyone's buttons onto a square that isn't there. E.private is empty at
-- file-load time but populated long before anything calls this.
function GetMinimapShape()
	if E.private and E.private.general and E.private.general.minimap
		and E.private.general.minimap.enable then
		return "SQUARE"
	end
	return "ROUND"
end

-- Width of the holder's visible edge around the map.
local BORDER = 1

-- Zone-PvP-status colors, real ElvUI's values. `default` is for no
-- status at all (dungeons): the contested yellow, as in retail ElvUI.
local ZONE_COLORS = {
	friendly = { 0.05, 0.85, 0.03 },
	hostile = { 0.84, 0.03, 0.03 },
	contested = { 0.9, 0.85, 0.05 },
	default = { 0.9, 0.85, 0.05 },
}

-- Faction-controlled zones, from the 1.12.1 client's AreaTable.dbc (faction
-- mask); every other outdoor zone there is contested. Keyed by GetRealZoneText
-- names: enUS, deDE, frFR, esES, ruRU, zhCN, with both the 1.12 and the later
-- spelling where they differ (names from pfQuest).
local ZONE_OWNERS = {}
do
	local function Own(faction, names)
		for _, name in ipairs(names) do
			ZONE_OWNERS[name] = faction
		end
	end

	Own("Alliance", {
		"Dun Morogh", "Дун Морог", "丹莫罗",
		"Elwynn Forest", "Wald von Elwynn", "Forêt d'Elwynn", "Bosque de Elwynn", "Элвиннский лес", "艾尔文森林",
		"Loch Modan", "Лок Модан", "洛克莫丹",
		"Westfall", "Marche de l'Ouest (Westfall)", "Marche de l'Ouest", "Páramos de Poniente", "Западный Край", "西部荒野",
		"Teldrassil", "Тельдрассил", "泰达希尔",
		"Darkshore", "Dunkelküste", "Sombrivage (Darkshore)", "Sombrivage", "Costa Oscura", "Темные берега", "黑海岸",
		"Stormwind City", "Stormwind", "Sturmwind", "Cité de Stormwind", "Hurlevent", "Ciudad de Ventormenta", "Штормград", "暴风城",
		"Ironforge", "Eisenschmiede", "Forgefer", "Forjaz", "Стальгорн", "铁炉堡",
		"Darnassus", "Дарнас", "Дарнасс", "达纳苏斯",
		"Deeprun Tram", "Die Tiefenbahn", "Tram des profondeurs", "Tren subterráneo", "Tranvía Subterráneo", "Подземный поезд", "矿道地铁",
	})
	Own("Horde", {
		"Durotar", "Дуротар", "杜隆塔尔",
		"The Barrens", "Brachland", "Les Tarides (the Barrens)", "Les Tarides", "Los Baldíos", "Степи", "贫瘠之地",
		"Tirisfal Glades", "Tirisfal", "Clairières de Tirisfal", "Claros de Tirisfal", "Тирисфальские леса", "提瑞斯法林地",
		"Silverpine Forest", "Silberwald", "Forêt des Pins argentés (Silverpine Forest)", "Forêt des Pins argentés", "Bosque de Argénteos", "Серебряный бор", "银松森林",
		"Mulgore", "Мулгор", "莫高雷",
		"Undercity", "Unterstadt", "Fossoyeuse", "Entrañas", "Подгород", "幽暗城",
		"Orgrimmar", "Оргриммар", "奥格瑞玛",
		"Thunder Bluff", "Donnerfels", "Les Pitons du Tonnerre", "Cima del Trueno", "Громовой Утес", "雷霆崖",
	})
end

-- "friendly", "hostile", "contested" or nil. UA's GetZonePVPInfo always returns
-- nil, so the zone table answers there; a real native value always wins.
local function GetZonePvPType()
	local ok, pvpType = pcall(GetZonePVPInfo)
	if ok and pvpType then return pvpType end
	if not ElvUI.Compat.isUA then return nil end

	local okZone, zone = pcall(GetRealZoneText)
	local okFaction, faction = pcall(UnitFactionGroup, "player")
	if not okZone or not zone or zone == "" or not okFaction or not faction then return nil end

	local owner = ZONE_OWNERS[zone]
	if not owner then return "contested" end
	return owner == faction and "friendly" or "hostile"
end

-- Real ElvUI's list (Maps/Minimap.lua). `MinimapZoneTextButton` carries the
-- native gold zone name; this module draws its own (`ElvUIMinimapZoneText`)
-- on the map. The two `*Border`
-- entries are the round gold rings around the mail and battleground icons;
-- only the ring goes, the icons themselves stay.
local CHROME_TO_HIDE = {
	"MinimapBorder",
	"MinimapBorderTop",
	"MinimapToggleButton",
	"MinimapZoomIn",
	"MinimapZoomOut",
	"MinimapZoneTextButton",
	"MiniMapMailBorder",
	"MiniMapBattlefieldBorder",
}

-- Real ElvUI's own envelope for the new-mail icon, in place of the native
-- `INV_Letter_15` (the path's case matches the file on disk, which Unreal
-- Azeroth requires).
local MAIL_ICON_TEXTURE = "Interface\\AddOns\\ElvUI\\Media\\Textures\\mail"

local function HideChrome()
	for _, name in ipairs(CHROME_TO_HIDE) do
		local frame = _G[name]
		if frame then
			pcall(frame.Hide, frame)
		end
	end

	local mailIcon = _G.MiniMapMailIcon
	if mailIcon then
		pcall(mailIcon.SetTexture, mailIcon, MAIL_ICON_TEXTURE)
	end
end

-- Debounced: a single physical wheel notch appears to fire OnMouseWheel
-- more than once on UA (matches other "input event spam" quirks already
-- seen on this engine elsewhere in the project), which turned one notch
-- into several zoom-level jumps -- collapse anything within DEBOUNCE
-- seconds of the last accepted step into a no-op. Best-effort theory,
-- unconfirmed -- needs an in-game retest to know if this actually fixes
-- it or if the jump is really just "1 zoom level is a big visual change
-- at this minimap size."
local ZOOM_DEBOUNCE = 0.15
local lastZoomTime = 0

-- Reset Zoom + zoom persistence: ported from real ElvUI's actual logic
-- (ElvUI-vanilla/ElvUI/Modules/Maps/Minimap.lua:93-114), not just
-- the config option -- a `hooksecurefunc` on Minimap:SetZoom catches
-- EVERY zoom change, not only ours (the wheel below), but also
-- Blizzard's own native auto-zoom (e.g. entering an instance auto-zooms
-- the minimap in). Exact real-ElvUI semantics, not a debounce: the FIRST
-- zoom change while idle starts a single `time`-second countdown back to
-- zoomed-out (level 0); further zoom changes during that window neither
-- restart nor cancel it (matches the reference's `not isResetting` guard
-- -- deliberately not "rolling" like the wheel-notch debounce above,
-- which is a different, UA-specific problem). When Reset Zoom is OFF,
-- every zoom change is instead persisted into the private DB
-- (`zoomLevel`), and MINIMAP_UPDATE_ZOOM re-applies it whenever something
-- else (Blizzard) changes the zoom out from under us -- this is what
-- makes the minimap "remember" its zoom level across zone transitions
-- and relogs. E (not M) is used for ScheduleTimer/CancelTimer since only
-- E has AceTimer-3.0 mixed in (from Init.lua's NewAddon call).
local isResetting = false
local resetZoomTimerHandle

local function CancelZoomResetTimer()
	if resetZoomTimerHandle then
		E:CancelTimer(resetZoomTimerHandle)
		resetZoomTimerHandle = nil
	end
	isResetting = false
end

local function OnMinimapSetZoom(_, zoomLevel)
	local resetZoom = E.db.general.minimap.resetZoom
	if resetZoom and resetZoom.enable then
		if not isResetting then
			isResetting = true
			resetZoomTimerHandle = E:ScheduleTimer(function()
				resetZoomTimerHandle = nil
				-- Order matters: SetZoom(0) FIRST, isResetting=false AFTER --
				-- matches real ElvUI's exact ResetZoom() ordering.
				-- PollMinimapZoom (below) also calls OnMinimapSetZoom
				-- directly whenever it observes a zoom change; keeping
				-- isResetting true across this SetZoom(0) call means a poll
				-- tick landing on the new zoom==0 value falls through as a
				-- no-op instead of `not isResetting` being true and
				-- immediately scheduling ANOTHER reset countdown forever.
				pcall(Minimap.SetZoom, Minimap, 0)
				isResetting = false
			end, resetZoom.time or 3)
		end
	else
		E.private.general.minimap.zoomLevel = zoomLevel
	end
end

local function OnMinimapUpdateZoom()
	local saved = E.private.general.minimap.zoomLevel
	if saved and Minimap:GetZoom() ~= saved then
		pcall(Minimap.SetZoom, Minimap, saved)
	end
end

-- `hooksecurefunc(Minimap, "SetZoom", ...)` -- the OBJECT+METHOD 3-arg
-- form -- never fires on this client: bare `hooksecurefunc` isn't a
-- global function here at all, and AceHook-3.0's `:SecureHook(obj,
-- method, handler)` object+method overload is independently confirmed
-- broken elsewhere in this project too, so neither variant works for this
-- call shape. Actual zooming isn't affected either way -- `StepZoom`
-- below calls `Minimap:SetZoom()` directly, a real native API call that
-- works regardless of any hook -- only the SIDE EFFECTS that would run
-- via a hook (persisting the zoom level, the auto-reset timer) would be
-- silently inert.
--
-- Polling (this project's own established fallback for exactly this
-- class of problem) is used instead of any hook variant -- deliberately
-- NOT scoped to only our own StepZoom-triggered changes, since the whole
-- point is to also catch Blizzard's own native auto-zoom (e.g. entering
-- an instance), something a direct call from StepZoom alone could never
-- observe.
local lastKnownZoom

local function PollMinimapZoom()
	local ok, zoom = pcall(Minimap.GetZoom, Minimap)
	if ok and zoom and zoom ~= lastKnownZoom then
		lastKnownZoom = zoom
		OnMinimapSetZoom(nil, zoom)
	end
end

local function StepZoom(step)
	local now = GetTime()
	if now - lastZoomTime < ZOOM_DEBOUNCE then
		return
	end

	local ok, zoom = pcall(Minimap.GetZoom, Minimap)
	if not ok then
		return
	end

	lastZoomTime = now
	local newZoom = zoom + step
	-- Zoom runs 0 .. GetZoomLevels() - 1 (6 levels, max 5, on both clients).
	-- The client clamps an out-of-range SetZoom itself, but the value passed
	-- here would still be saved as the zoom level, so a step past either end
	-- is dropped.
	local okLevels, levels = pcall(Minimap.GetZoomLevels, Minimap)
	if not okLevels or type(levels) ~= "number" or levels < 1 then levels = 6 end
	if newZoom < 0 or newZoom > levels - 1 then
		return
	end
	pcall(Minimap.SetZoom, Minimap, newZoom)
	-- Instant response for our OWN zoom changes, not waiting on the next
	-- poll tick -- the poll (above) still exists as the catch-all for
	-- any OTHER source of a zoom change.
	lastKnownZoom = newZoom
	OnMinimapSetZoom(nil, newZoom)
end

-- Defensive arg reading, matching LibConfig-1.0's own OnMouseWheel handler
-- (LibConfig-1.0.lua:531-536) -- delta can arrive as the global `arg1`
-- instead of a normal function argument depending on client/invocation
-- path, so check both rather than trusting one.
local function OnMouseWheel(a1, a2)
	local delta = arg1
	if type(a1) == "number" then delta = a1 end
	if type(a2) == "number" then delta = a2 end
	if type(delta) ~= "number" then delta = 0 end

	if delta ~= 0 then
		StepZoom(delta > 0 and 1 or -1)
	end
end

-- "Minimap Buttons": calendar/mail/battlefield are pre-existing native
-- Blizzard frames already parented to Minimap -- we just reposition/
-- rescale them, matching real ElvUI's Minimap.lua (ElvUI-vanilla/
-- ElvUI/Modules/Maps/Minimap.lua:209-235), minus its `E:Point` wrapper
-- (no such core helper exists in this project yet -- plain SetPoint is
-- equivalent for our purposes, just without whatever pixel-perfect
-- scaling adjustment E:Point additionally does).
local ICON_FRAMES = {
	calendar = "GameTimeFrame",
	mail = "MiniMapMailFrame",
	battlefield = "MiniMapBattlefieldFrame",
}

-- Frame level of the native minimap icons below; matches LibDBIcon-1.0's
-- button level (Ace3v), so both kinds of minimap button share one level in
-- the minimap's own strata.
local ICON_LEVEL = 20

-- Icon frames (GameTimeFrame/MiniMapMailFrame/MiniMapBattlefieldFrame)
-- are pre-existing native Blizzard children of Minimap; repositioning
-- them here needs both a frame-strata and frame-level fix below to avoid
-- being visually occluded by the reparented Minimap frame (see
-- UpdateIcons' own comment on that).

function M:UpdateIcons()
	local icons = E.db.general.minimap.icons
	if not icons then return end

	for key, frameName in pairs(ICON_FRAMES) do
		local frame = _G[frameName]
		if frame then
			if key == "calendar" and E.private.general.minimap.hideCalendar then
				pcall(frame.Hide, frame)
			else
				local cfg = icons[key] or {}
				local pos = cfg.position or "TOPRIGHT"
				pcall(frame.ClearAllPoints, frame)
				pcall(frame.SetPoint, frame, pos, Minimap, pos, cfg.xOffset or 0, cfg.yOffset or 0)
				pcall(frame.SetScale, frame, cfg.scale or 1)

				-- `Minimap` is REPARENTED onto `holder` in M:Initialize, while
				-- these icon frames stay children of MinimapCluster, so the
				-- two can end up in different stratas. STRATA takes priority
				-- over LEVEL in WoW's compositing order -- a frame in a lower
				-- strata never renders above one in a higher strata, at any
				-- frame level -- so an icon left below Minimap's strata is
				-- occluded by the square Minimap frame. Copying `Minimap`'s
				-- current strata onto each icon puts them in one strata, and
				-- the level below then decides.
				local okStrata, minimapStrata = pcall(Minimap.GetFrameStrata, Minimap)
				if okStrata and minimapStrata then
					pcall(frame.SetFrameStrata, frame, minimapStrata)
				end

				-- The same high level LibDBIcon-1.0 gives its minimap
				-- buttons, so every button on the minimap sits on one level,
				-- clear of the minimap and of the wheel catcher (minimap
				-- level + 5).
				pcall(frame.SetFrameLevel, frame, ICON_LEVEL)

				-- Real ElvUI only force-Shows the calendar icon (tied to
				-- hideCalendar above) -- mail/battlefield are deliberately
				-- left alone here, still governed by Blizzard's own native
				-- visibility logic (new-mail flag / BG-queue-pop): a
				-- blanket Show() on all three would make the mail icon
				-- appear with no unread mail, and a PvP-queue icon appear
				-- unqueued. Repositioning/rescaling a currently-hidden icon
				-- here is harmless -- SetPoint/SetScale don't affect
				-- Show/Hide state, so it's already correctly positioned for
				-- whenever Blizzard's own code does decide to show it.
				if key == "calendar" then
					pcall(frame.Show, frame)
				end
			end
		end
	end
end

-- Location Text visibility (SHOW/HIDE/MOUSEOVER) and font; the font part is
-- real ElvUI's MM:Update_ZoneText.
function M:ApplyLocationText()
	if not self.zoneText then return end

	local db = E.db.general.minimap
	E:FontTemplate(self.zoneText, LSM and LSM:Fetch("font", db.locationFont), db.locationFontSize, db.locationFontOutline)

	local mode = E.db.general.minimap.locationText or "MOUSEOVER"
	if mode == "HIDE" then
		self.zoneText:Hide()
	elseif mode == "SHOW" then
		self.zoneText:Show()
	else -- MOUSEOVER: hidden by default, shown by the OnEnter/OnLeave hook
		-- set up once in Initialize below.
		if not self.mouseOver then
			self.zoneText:Hide()
		end
	end
end

-- Live-appliable settings (size, locationText, resetZoom) -- called once
-- at the end of Initialize and again from ElvUI_Config whenever one of
-- these changes, so none of them need a /reload (matches real ElvUI's own
-- MM:UpdateSettings, called directly from its config `set` functions).
-- `enable` is NOT here -- see the file-header note on why that one stays
-- reload-required.
-- Nudge LibDBIcon-1.0 into re-placing every minimap button it owns.
--
-- Needed twice: once at Initialize (in case an icon was positioned before
-- GetMinimapShape above could be consulted -- e.g. a library copy that had
-- already passed its PLAYER_LOGIN pass), and again whenever the minimap is
-- RESIZED, since the buttons are anchored by a computed CENTER offset and
-- do not follow the map's new edge on their own.
--
-- SetButtonRadius(lib.radius) is a no-op re-set of the current radius whose
-- side effect is exactly the loop we want -- updatePosition for every
-- button -- without reaching into the library's internals. ElvUI does not
-- vendor LibDBIcon; this is a purely optional lookup, so everything here is
-- guarded and silently does nothing when no such library is loaded.
function M:UpdateMinimapButtons()
	if type(LibStub) ~= "function" and type(LibStub) ~= "table" then return end
	local ok, lib = pcall(LibStub, "LibDBIcon-1.0", true)
	if not ok or not lib or not lib.SetButtonRadius then return end
	pcall(lib.SetButtonRadius, lib, lib.radius or 5)
end

function M:UpdateSettings()
	if not self.holder then return end -- module disabled, nothing built

	local size = E.db.general.minimap.size or 176
	self.holder:SetWidth(size + BORDER * 2)
	self.holder:SetHeight(size + BORDER * 2)
	pcall(Minimap.SetWidth, Minimap, size)
	pcall(Minimap.SetHeight, Minimap, size)
	if self.zoneText then
		self.zoneText:SetWidth(size)
	end

	self:ApplyLocationText()
	self:UpdateIcons()
	self:UpdateMinimapButtons()

	-- E.db.datatexts.minimapPanels -- matches real ElvUI's own
	-- ElvUI_Config/DataTexts.lua "Minimap Panels" toggle
	-- (`E:GetModule("Minimap"):UpdateSettings()` is literally its own
	-- set-function target, same call site convention followed here).
	-- Resolved by global name, as real ElvUI does: the frames are built by the
	-- Layout module, which initializes AFTER this one, so the first call from
	-- Initialize() legitimately finds nothing -- Layout applies the same
	-- setting itself once the panels exist.
	local lminipanel, rminipanel = _G.LeftMiniPanel, _G.RightMiniPanel
	if E.db.datatexts and not E.db.datatexts.minimapPanels then
		if lminipanel then lminipanel:Hide() end
		if rminipanel then rminipanel:Hide() end
	else
		if lminipanel then lminipanel:Show() end
		if rminipanel then rminipanel:Show() end
	end

	if not (E.db.general.minimap.resetZoom and E.db.general.minimap.resetZoom.enable) then
		CancelZoomResetTimer()
	end
end

function M:Initialize()
	if not E.private.general.minimap.enable then
		return
	end

	local size = E.db.general.minimap.size or 176

	local holder = CreateFrame("Frame", "ElvUIMinimapHolder", UIParent)
	-- The native Minimap lives in MinimapCluster, which is BACKGROUND strata
	-- (FrameXML Minimap.xml), and real ElvUI leaves it there. A plain child of
	-- UIParent would be MEDIUM, and the reparented Minimap, the data panels
	-- under it (Layout.lua) and every other child of this holder take the
	-- holder's strata -- which put the whole corner level with the native
	-- MEDIUM windows, so a bag column climbing into it opened underneath.
	-- Set before any child is created and before the reparent below.
	holder:SetFrameStrata("BACKGROUND")
	holder:SetWidth(size + BORDER * 2)
	holder:SetHeight(size + BORDER * 2)
	holder:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -4, -4)

	-- Movable via /moveui (Core/Movers.lua) -- real ElvUI registers its own
	-- Minimap holder as a mover too (ElvUI-vanilla/ElvUI/Modules/
	-- Maps/Minimap.lua:317: `E:CreateMover(MMHolder, "MinimapMover",
	-- MINIMAP_LABEL, ...)`). Same mover name ("MinimapMover") as real
	-- ElvUI for profile-format compatibility.
	E:CreateMover(holder, "MinimapMover", L["Minimap"])

	pcall(holder.SetBackdrop, holder, {
		bgFile = "Interface\\Buttons\\WHITE8x8",
		edgeFile = "Interface\\Buttons\\WHITE8x8",
		edgeSize = 1,
	})
	pcall(holder.SetBackdropColor, holder, 0.1, 0.1, 0.1, 1)
	pcall(holder.SetBackdropBorderColor, holder, 0, 0, 0, 1)

	pcall(Minimap.SetParent, Minimap, holder)
	Minimap:ClearAllPoints()
	Minimap:SetPoint("BOTTOM", holder, "BOTTOM", 0, BORDER)
	pcall(Minimap.SetWidth, Minimap, size)
	pcall(Minimap.SetHeight, Minimap, size)
	pcall(Minimap.SetMaskTexture, Minimap, "Interface\\ChatFrame\\ChatFrameBackground")

	HideChrome()

	-- Zone name on the map's top edge. Its own mouse-less frame, at the minimap
	-- buttons' level, so the map surface does not cover it.
	local zoneFrame = CreateFrame("Frame", nil, holder)
	zoneFrame:SetAllPoints(Minimap)
	zoneFrame:SetFrameLevel(ICON_LEVEL)
	local zoneText = zoneFrame:CreateFontString("ElvUIMinimapZoneText", "OVERLAY", "GameFontNormal")
	zoneText:SetPoint("TOP", zoneFrame, "TOP", 0, -2)
	zoneText:SetWidth(size)
	zoneText:SetJustifyH("CENTER")
	self.zoneText = zoneText

	-- MOUSEOVER visibility: hooked (not SetScript) so we don't clobber
	-- whatever native OnEnter/OnLeave the Minimap widget already has (e.g.
	-- its own tooltip). AceHook-3.0's own :HookScript refuses Minimap here
	-- (its :HasScript("OnEnter"/"OnLeave") wrongly returns false on this
	-- client even though :GetScript/:SetScript both work fine on the same
	-- frame+script) -- same binding-level bug already seen on HonorFrame.
	-- Use Skins' fallback-aware S:TryHookScript instead of a bare
	-- E:HookScript: it tries AceHook first, then falls back to a manual
	-- native :SetScript chain that preserves any existing handler.
	local S = E:GetModule("Skins")
	S:TryHookScript(Minimap, "OnEnter", function()
		self.mouseOver = true
		if E.db.general.minimap.locationText == "MOUSEOVER" and self.zoneText then
			self.zoneText:Show()
		end
	end)
	S:TryHookScript(Minimap, "OnLeave", function()
		self.mouseOver = false
		if E.db.general.minimap.locationText == "MOUSEOVER" and self.zoneText then
			self.zoneText:Hide()
		end
	end)

	local function UpdateZoneText()
		local ok, zoneName = pcall(GetMinimapZoneText)
		if not ok or not zoneName or zoneName == "" then
			ok, zoneName = pcall(GetZoneText)
		end
		zoneText:SetText((ok and zoneName) or "")

		local color = ZONE_COLORS[GetZonePvPType() or "default"] or ZONE_COLORS.default
		zoneText:SetTextColor(color[1], color[2], color[3])
	end

	UpdateZoneText()
	M:RegisterEvent("ZONE_CHANGED", UpdateZoneText)
	M:RegisterEvent("ZONE_CHANGED_INDOORS", UpdateZoneText)
	M:RegisterEvent("ZONE_CHANGED_NEW_AREA", UpdateZoneText)
	M:RegisterEvent("PLAYER_ENTERING_WORLD", UpdateZoneText)

	-- Zoom: wheel via a ScrollFrame-type catcher (see the UA test results
	-- note at the top of this file for why ScrollFrame specifically).
	local wheelCatcher = CreateFrame("ScrollFrame", "ElvUIMinimapWheelCatcher", holder)
	wheelCatcher:SetAllPoints(Minimap)
	pcall(wheelCatcher.SetFrameLevel, wheelCatcher, (Minimap:GetFrameLevel() or 0) + 5)
	pcall(wheelCatcher.EnableMouseWheel, wheelCatcher, true)
	wheelCatcher:SetScript("OnMouseWheel", OnMouseWheel)

	-- Polling replaces the confirmed-broken hooksecurefunc(Minimap,
	-- "SetZoom", ...) -- see PollMinimapZoom's own header comment for the
	-- full reasoning. Initialize lastKnownZoom to the CURRENT zoom first,
	-- so the very first poll tick doesn't misfire OnMinimapSetZoom for a
	-- "change" that never actually happened.
	local okInitZoom, initZoom = pcall(Minimap.GetZoom, Minimap)
	lastKnownZoom = okInitZoom and initZoom or nil
	E:ScheduleRepeatingTimer(PollMinimapZoom, 0.3)
	M:RegisterEvent("MINIMAP_UPDATE_ZOOM", OnMinimapUpdateZoom)

	self.holder = holder
	self.wheelCatcher = wheelCatcher

	-- LeftMiniPanel/RightMiniPanel are NOT created here: real ElvUI builds
	-- them in its Layout module, and so do we (ElvUI/Layout/Layout.lua's
	-- LO:CreateMinimapPanels), which runs in the second init tier, i.e. after
	-- this function has published `self.holder`. This module keeps what real
	-- ElvUI's Minimap module also keeps: their show/hide (UpdateSettings) and
	-- the size they are derived from (E.db.general.minimap.size).

	-- Applies locationText's initial visibility (zoneText was created
	-- already-shown above; MOUSEOVER mode hides it here until hovered).
	self:UpdateSettings()

	-- PERIODIC RESWEEP: the GameTimeFrame strata/level fix (see
	-- UpdateIcons above) only runs once here, at the end of Initialize(),
	-- early in the login sequence. If Blizzard's own GameTimeFrame_Update
	-- (or equivalent, likely tied to calendar data becoming available,
	-- which may not be ready yet at that point) resets its strata/level
	-- sometime AFTER that single call, the fix is silently undone with
	-- nothing to reapply it -- same class of bug as ActionBars/PetBar
	-- buttons (Blizzard's own code re-asserting some native default AFTER
	-- a one-time fix at login, undone again by the NEXT native update --
	-- ExhaustionTick, ActionButton NormalTexture). Re-running the
	-- (idempotent, cheap) icon sweep periodically catches whatever native
	-- reset happens after the one-shot pass, same reasoning/pattern as
	-- ActionBars.lua's own HideChrome/StyleButton resweep.
	-- Capped at 10 runs (30s total at this 3s interval) -- see
	-- ElvUI.Util.ScheduleLimitedSweep (Core/Util.lua): whatever native
	-- reset this is catching happens once, in a short window after login,
	-- not indefinitely.
	ElvUI.Util.ScheduleLimitedSweep(function() M:UpdateIcons() end, 3, 10)
end

E:RegisterInitialModule(M:GetName(), function() M:Initialize() end)
