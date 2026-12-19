-- Private defaults -- `V` (Engine[3]), stored in `ElvPrivateDB` per
-- CHARACTER, independent of the selected profile. Reload-required by
-- nature: every consumer reads `E.private.*` once at initialize time, and
-- nothing here is re-applied live.
--
-- THE ONE AND ONLY place a `V.*` key may be declared -- see Profile.lua's
-- header for why defaults live centrally rather than next to their
-- consumers.

local E, L, V, P, G = unpack(ElvUI)

-- `normTex` / `glossTex` are real ElvUI's TWO shared statusbar textures,
-- resolved once at OnInitialize into `E.media.normTex` / `E.media.glossTex`
-- (Init.lua, matching real ElvUI's own Core/core.lua:220-221). Anything
-- without its OWN more specific override reads them directly:
-- `unitframe.statusbar` and `nameplates.statusbar` are the only two
-- PROFILE-level per-feature overrides real ElvUI has, everything else
-- funnels through these.
--
-- Both keep real ElvUI's own "ElvUI Norm" default. That entry points at a
-- custom addon-shipped file (Media/Textures/normTex2), and custom
-- addon-shipped textures DO render on UA as long as the path's character case
-- matches the file exactly -- a mis-cased path is the silent UA-only failure
-- that was once mistaken for "custom textures don't render there".
--
-- `glossTex` is additionally what `E:SetTemplate`'s third argument switches a
-- backdrop's `bgFile` over to, and where every action-button backdrop's subtle
-- top-to-bottom falloff comes from (Core/Util.lua's `CreateButtonBorder`).
--
-- `zoomLevel` is a project addition -- persisted minimap zoom.
V.general = {
	classCache = true,
	normTex = "ElvUI Norm",
	glossTex = "ElvUI Norm",

	-- Floating combat text font, name-above-head font, and the switch for the
	-- Font-object replacement pass. Real ElvUI's own keys and defaults; all
	-- three are consumed by `E:UpdateBlizzardFonts` (Core/Fonts.lua).
	dmgfont = "Homespun",
	namefont = "PT Sans Narrow",
	replaceBlizzFonts = true,
	loot = true,
	lootRoll = true,
	lootUnderMouse = false,
	-- Totem tracker switch (Modules/Misc/Totems.lua), real ElvUI's key.
	totemTracker = true,
	-- Chat bubble skin (Modules/Misc/ChatBubbles.lua), real ElvUI's keys.
	chatBubbles = "backdrop",
	chatBubbleFont = "PT Sans Narrow",
	chatBubbleFontSize = 14,
	chatBubbleFontOutline = "NONE",
	chatBubbleName = false,
	minimap = {
		enable = true,
		hideCalendar = true,
		zoomLevel = 0,
	},
}

-- `installComplete` and `theme` are DELIBERATELY NOT DECLARED, matching real
-- ElvUI, which writes `E.private.install_complete` and `E.private.theme` from
-- Core/install.lua and declares neither.
--
-- `installComplete` is set once the wizard's own "Finished" button is clicked
-- and read once at RegisterInitialModule time to decide whether to auto-open
-- the wizard on login; `nil` is falsy there, which is exactly the "not yet
-- installed" answer a fresh profile needs. ReloadUI() always follows that
-- write, so the next login's read is never stale. Waived in
-- scripts/config-exceptions.lua's `reads` table.
--
-- `theme` records which Theme button `E:SetupTheme` last applied. Nothing reads
-- it back out, so a default would be pure noise against the real schema.

V.actionbar = { enable = true }

-- Single enable flag, no separate `disableBlizzard` toggle. Real ElvUI has
-- both, but nothing else in this project splits them (ActionBars'
-- `V.actionbar.enable` alone gates BOTH building the replacement and
-- hiding the native chrome), and two flags only invites "enabled but
-- Blizzard's still showing too".
V.auras = { enable = true }

V.bags = {
	enable = true,
	bagBar = false,
}

V.chat = { enable = true }

V.cooldown = { enable = true }

-- The Mirror Timers MODULE switch. Real ElvUI has no top-level
-- `mirrortimers` -- there the feature is only the skin flag
-- `V.skins.blizzard.mirrorTimers` (declared below as well). The module adds
-- size settings and takes precedence over the skin (Core/MirrorTimers.lua).
-- Project extension, whitelisted in scripts/config-exceptions.lua.
V.mirrortimers = { enable = true }

V.nameplates = { enable = true }

V.tooltip = { enable = true }

-- A master enable plus one flag per skinned window, matching real ElvUI's
-- own `E.private.skins.blizzard.*` layout and config grouping.
--
-- `bags`, `mail` and `mirrorTimers` only decide while their module is off:
-- an enabled Bags module replaces the native windows, and an enabled Mail or
-- Mirror Timers module styles its window itself.
--
-- `ace3` is real ElvUI's switch for the skin of its configuration dialog;
-- here it gates the LibConfig-1.0 skin, the library that replaces
-- AceConfigDialog. `addons` holds one flag per skinned addon, keyed by the
-- addon's folder name in lower case.
V.skins = {
	ace3 = {
		enable = true,
	},
	addons = {
		bagzen = true,
		openmapvanilla = true,
		punyauras = true,
		undercut = true,
		unrealquest = true,
	},
	blizzard = {
		enable = true,
		bags = true,
		mirrorTimers = true,
		character = true,
		friends = true,
		spellbook = true,
		macro = true,
		mainmenu = true,
		sound = true,
		uioptions = true,
		video = true,
		binding = true,
		quest = true,
		gossip = true,
		guildregistrar = true,
		petition = true,
		tabard = true,
		help = true,
		tutorial = true,
		battlefield = true,
		greeting = true,
		mail = true,
		merchant = true,
		trade = true,
		taxi = true,
		worldmap = true,
		inspect = true,
		stable = true,
		dressingroom = true,
		misc = true,
		questtimer = true,
		talent = true,
		tradeskill = true,
		auctionhouse = true,
		trainer = true,
		tooltip = true,
		debug = true,
		nameplates = true,
	},
}
