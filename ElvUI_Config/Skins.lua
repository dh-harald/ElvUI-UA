local E, L, V, P, G = unpack(ElvUI)
local getn = ElvUI.Compat.getn

-- Shared `desc` for every per-window skin toggle -- real ElvUI uses one
-- localised string (L["TOGGLESKIN_DESC"]) for all of them rather than repeating
-- a per-window sentence.
local SKIN_DESC = L["Requires /reload to take effect."]

-- Addon folder of each `skins.addons` toggle.
local ADDON_FOLDERS = {
	bagzen = "Bagzen",
	openmapvanilla = "OpenMapVanilla",
	punyauras = "PunyAuras",
	undercut = "UnderCut",
	unrealquest = "unrealQuest",
}

E.Options.args.skins = {
	type = "group",
	name = L["Skins"],
	order = 2,
	childGroups = "tree",
	args = {
		intro = {
			order = 1,
			type = "description",
			name = L["Reskins native Blizzard windows in place -- same frame, same functionality, just restyled to match this UI. Individually toggleable per window."],
		},
		-- `blizzardEnable`, not `enable`: real ElvUI's own key for this master
		-- toggle, so the entry sits at the same place in the tree. It still
		-- writes `E.private.skins.blizzard.enable`, the DB field on both sides.
		blizzardEnable = {
			order = 2,
			type = "toggle",
			name = L["Blizzard"],
			desc = L["Master switch for every Blizzard window skin below. Requires /reload to take effect."],
			get = function() return E.private.skins.blizzard.enable end,
			set = function(_, value)
				E.private.skins.blizzard.enable = value
				E:RequestReload("private")
			end,
		},
		-- Real ElvUI's switch for the skin of its Ace3 configuration dialog, at
		-- its own key, order and literal name. LibConfig-1.0 stands in for
		-- AceConfigDialog here, so the switch gates the LibConfig skin
		-- (Modules/Skins/AddOns/LibConfig.lua).
		ace3 = {
			order = 3,
			type = "toggle",
			name = "Ace3",
			desc = L["Skins every LibConfig-1.0 options window, this one included (LibConfig-1.0 replaces the Ace3 configuration dialog here). Requires /reload to take effect."],
			get = function() return E.private.skins.ace3.enable end,
			set = function(_, value)
				E.private.skins.ace3.enable = value
				E:RequestReload("private")
			end,
		},
		-- Per-window toggles live under their own `blizzard` group, matching
		-- real ElvUI exactly -- ours used to sit one level shallower, directly
		-- under `skins`.
		--
		-- GROUP-LEVEL get/set/disabled, and the children carry none of the
		-- three: each entry's own KEY names the DB field, resolved through
		-- `info[getn(info)]`. That coupling is the point -- a mistyped entry
		-- name becomes a visibly broken control instead of a silently dead
		-- closure. Requires LibConfig-1.0 >= 15 (member inheritance).
		--
		-- The children also carry no `order`, because real ElvUI leaves them
		-- unordered so they sort alphabetically by display name. Requires
		-- LibConfig-1.0 >= 16 (order tie-break on name).
		blizzard = {
			order = 100,
			type = "group",
			name = L["Blizzard"],
			guiInline = true,
			get = function(info) return E.private.skins.blizzard[ info[getn(info)] ] end,
			-- One group-level setter covers every per-window toggle, popup
			-- included. A skin is applied once at S:Initialize and has no
			-- teardown path, so every one of these is genuinely reload-bound.
			set = function(info, value)
				E.private.skins.blizzard[ info[getn(info)] ] = value
				E:RequestReload("private")
			end,
			disabled = function() return not E.private.skins.blizzard.enable end,
			args = {
				-- Display names copied from real ElvUI's own Skins.lua, so the
				-- alphabetical ordering lands identically.
				auctionhouse = { type = "toggle", name = L["Auctions"], desc = SKIN_DESC },
				-- `bags`, `mail` and `mirrorTimers` carry their own `disabled`:
				-- while the matching module runs, the module decides the
				-- window's look whatever the toggle says, so the control
				-- would be a lie. An entry-level member wins over the
				-- group's, so each also keeps the master switch's own
				-- disabling. Real ElvUI greys `bags` out the same way.
				bags = {
					type = "toggle",
					name = L["Bags"],
					desc = L["The Bags module replaces these windows while it is enabled. Requires /reload to take effect."],
					disabled = function()
						return not E.private.skins.blizzard.enable
							or (E.private.bags and E.private.bags.enable)
					end,
				},
				character = { type = "toggle", name = L["Character Frame"], desc = SKIN_DESC },
				friends = { type = "toggle", name = L["Friends"], desc = SKIN_DESC },
				spellbook = { type = "toggle", name = L["Spellbook"], desc = SKIN_DESC },
				macro = { type = "toggle", name = L["Macros"], desc = SKIN_DESC },
				binding = { type = "toggle", name = L["Key Binding"], desc = SKIN_DESC },
				-- Windows real ElvUI-vanilla does not skin at all, so there is no
				-- upstream key to inherit. Its own `BlizzardOptions` looks like a
				-- candidate for the options windows, but is a DEAD flag upstream:
				-- declared and shown in its config, read by nothing.
				mainmenu = { type = "toggle", name = L["Main Menu"], desc = SKIN_DESC },
				sound = { type = "toggle", name = L["Sound Options"], desc = SKIN_DESC },
				uioptions = { type = "toggle", name = L["Interface Options"], desc = SKIN_DESC },
				video = { type = "toggle", name = L["Video Options"], desc = SKIN_DESC },
				quest = { type = "toggle", name = L["Quest Frames"], desc = SKIN_DESC },
				gossip = { type = "toggle", name = L["Gossip Frame"], desc = SKIN_DESC },
				greeting = { type = "toggle", name = L["Greeting Frame"], desc = SKIN_DESC },
				guildregistrar = { type = "toggle", name = L["Guild Registrar"], desc = SKIN_DESC },
				petition = { type = "toggle", name = L["Petition Frame"], desc = SKIN_DESC },
				tabard = { type = "toggle", name = L["Tabard Frame"], desc = SKIN_DESC },
				help = { type = "toggle", name = L["Help Frame"], desc = SKIN_DESC },
				tutorial = { type = "toggle", name = L["Tutorial Frame"], desc = SKIN_DESC },
				battlefield = { type = "toggle", name = L["Battlefield Frame"], desc = SKIN_DESC },
				mail = {
					type = "toggle",
					name = L["Mail"],
					desc = L["The Mail module already skins this window while it is enabled. Requires /reload to take effect."],
					disabled = function()
						return not E.private.skins.blizzard.enable
							or (E.global.mail and E.global.mail.enable)
					end,
				},
				merchant = { type = "toggle", name = L["Merchant"], desc = SKIN_DESC },
				-- No upstream key: real ElvUI replaces the nameplates with its
				-- module instead of skinning them. Greyed out while that module
				-- runs, like `bags`.
				nameplates = {
					type = "toggle",
					name = L["NamePlates"],
					desc = L["The NamePlates module replaces the nameplates while it is enabled. Requires /reload to take effect."],
					disabled = function()
						return not E.private.skins.blizzard.enable
							or (E.private.nameplates and E.private.nameplates.enable)
					end,
				},
				mirrorTimers = {
					type = "toggle",
					name = L["Mirror Timers"],
					desc = L["The Mirror Timers module already styles these bars while it is enabled. Requires /reload to take effect."],
					disabled = function()
						return not E.private.skins.blizzard.enable
							or (E.private.mirrortimers and E.private.mirrortimers.enable)
					end,
				},
				trade = { type = "toggle", name = L["Trade"], desc = SKIN_DESC },
				taxi = { type = "toggle", name = L["Taxi Frame"], desc = SKIN_DESC },
				worldmap = { type = "toggle", name = L["World Map"], desc = SKIN_DESC },
				inspect = { type = "toggle", name = L["Inspect"], desc = SKIN_DESC },
				stable = { type = "toggle", name = L["Stable"], desc = SKIN_DESC },
				dressingroom = { type = "toggle", name = L["Dressing Room"], desc = SKIN_DESC },
				-- Real ElvUI's key for its small stand-alone frames; the Game Menu
				-- and options windows it also covers have their own toggles above.
				misc = { type = "toggle", name = L["Misc Frames"], desc = SKIN_DESC },
				questtimer = { type = "toggle", name = L["Quest Timers"], desc = SKIN_DESC },
				talent = { type = "toggle", name = L["Talents"], desc = SKIN_DESC },
				tradeskill = { type = "toggle", name = L["Tradeskills"], desc = SKIN_DESC },
				trainer = { type = "toggle", name = L["Trainer Frame"], desc = SKIN_DESC },
				tooltip = { type = "toggle", name = L["Tooltip"], desc = SKIN_DESC },
				-- Gates the ElvUI Lua error window (Core/DebugTools.lua); off
				-- leaves the client's own error display in place.
				debug = { type = "toggle", name = L["Debug Tools"], desc = SKIN_DESC },
			},
		},
		-- One toggle per addon skin (Modules/Skins/AddOns/), keyed like
		-- `E.private.skins.addons`: the addon's folder name in lower case,
		-- which ADDON_FOLDERS maps back for the loaded check. Names are the
		-- addons' own titles, not translated. A toggle is greyed out while
		-- its addon is not loaded.
		addons = {
			order = 101,
			type = "group",
			name = L["AddOns"],
			guiInline = true,
			get = function(info) return E.private.skins.addons[ info[getn(info)] ] end,
			set = function(info, value)
				E.private.skins.addons[ info[getn(info)] ] = value
				E:RequestReload("private")
			end,
			disabled = function(info)
				local folder = ADDON_FOLDERS[ info[getn(info)] ]
				return folder ~= nil and not ElvUI.Compat.bool(IsAddOnLoaded(folder))
			end,
			args = {
				bagzen = { type = "toggle", name = "Bagzen", desc = SKIN_DESC },
				openmapvanilla = { type = "toggle", name = "OpenMap Vanilla", desc = SKIN_DESC },
				punyauras = { type = "toggle", name = "PunyAuras", desc = SKIN_DESC },
				undercut = { type = "toggle", name = "UnderCut", desc = SKIN_DESC },
				unrealquest = { type = "toggle", name = "Unreal Quest", desc = SKIN_DESC },
			},
		},
	},
}
