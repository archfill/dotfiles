-- Hammerspoon Configuration Values
-- All settings are defined here for easy modification

local config = {}

--------------------------------------------------------------------------------
-- Key Modifiers
--------------------------------------------------------------------------------

-- Hyper key: sent directly by the ZMK keymap (MONA2); no Caps Lock remapping
config.hyper = { "ctrl", "cmd", "alt", "shift" }

--------------------------------------------------------------------------------
-- Application Launchers
--------------------------------------------------------------------------------

-- Add new apps here: { key = "x", app = "AppName" }
-- Optional: position = "right" | "left" | "maximize" (applied on first launch only)
config.appLaunchers = {
	{ key = "e", app = "Rovehelm", position = "left" },
	-- Examples:
	-- { key = "b", app = "Arc" },
	-- { key = "t", app = "WezTerm", position = "left" },
	-- { key = "s", app = "Slack" },
}

-- Cycle through running apps (Hyper + key)
config.appCycleKey = "c"

--------------------------------------------------------------------------------
-- Window Management
--------------------------------------------------------------------------------

config.windows = {
	-- Enable temporary maximize toggle (Hyper + F)
	enableMaximizeToggle = true,
	maximizeToggleKey = "f",

	-- Enable window positioning (Hyper + Arrow keys)
	-- Set to true to use Hammerspoon instead of Rectangle
	enablePositioning = false,

	-- Enable directional focus (Hyper + H/J/K/L)
	-- Like yabai/hyprland/i3 mod+hjkl
	enableDirectionalFocus = true,
	-- Customize keys: { key = "direction" }
	-- directionalFocusKeys = { h = "west", j = "south", k = "north", l = "east" },

	-- Move the cursor into the window focused by keyboard (Hyper + H/J/K/L,
	-- N/P, W, C), like Hyprland. The cursor stays if it is already inside.
	-- Scrolling then goes to the focused window (macOS scrolls the window
	-- under the cursor).
	mouseFollowsFocus = true,

	-- Go back to the previously focused window (Hyper + key), like Hyprland's
	-- focuscurrentorlast. Works between windows of the same app, unlike ⌘Tab.
	-- Set to false to disable.
	-- "-" is right of L on the MONA2 home row (Tab is only on the number layer).
	lastWindowKey = "-",

	-- Swap the focused window (or its group) with the window in a direction
	-- (Hyper + key, then H/J/K/L), like Hyprland's swapwindow.
	-- Set to false to disable.
	swapKey = "m",

	-- Ultrawide 70/30 layouts (Hyper + key, unit rect of the screen).
	-- Top row = main window on the left, bottom row = main window on the right.
	-- Halves / thirds are handled by Rectangle.
	layouts = {
		a = { x = 0, y = 0, w = 0.7, h = 1 }, -- left 70%
		s = { x = 0.7, y = 0, w = 0.3, h = 1 }, -- right 30%
		z = { x = 0, y = 0, w = 0.3, h = 1 }, -- left 30%
		x = { x = 0.3, y = 0, w = 0.7, h = 1 }, -- right 70%
	},
}

--------------------------------------------------------------------------------
-- FZF Window Switcher
--------------------------------------------------------------------------------

config.fzf = {
	-- Enable fzf-powered window switcher
	enabled = true,
	-- Hotkey to show window switcher (Hyper + key)
	hotkey = "w",
	-- Path to fzf binary (auto-detected if not set)
	-- fzfPath = "/opt/homebrew/bin/fzf", -- auto-detected from Nix profiles if unset
	-- Search window titles in addition to app names
	searchWindowTitles = true,
	-- Immediately switch if there's only one match. Off: a match while typing
	-- switched at once, and the rest of the typed keys went into that app
	quickSwitchEnabled = false,
	-- Maximum length for window titles in UI
	maxTitleLength = 50,
	-- Chooser appearance. The window title is shown large and the app name
	-- small (set in the Spoon).
	ui = {
		-- Width in pixels, converted to a percentage of the screen it opens on
		-- (works for both the ultrawide and a portrait screen)
		widthPixels = 700,
		-- Upper limit as a percentage of the screen width (narrow screens)
		maxWidthPercent = 90,
		-- Dark background regardless of the system appearance
		bgDark = true,
		placeholderText = "ウィンドウを検索",
	},
}

--------------------------------------------------------------------------------
-- Key Cheatsheet
--------------------------------------------------------------------------------

config.cheatsheet = {
	-- Hyper + key lists every registered key (modules.keymap) in a chooser.
	-- Appearance follows config.fzf.ui.
	enabled = true,
	-- Not "/" "." ",": macOS takes Hyper + those before any app ("." starts
	-- sysdiagnose, "," stackshot, "/" never arrives either).
	key = "u",
}

--------------------------------------------------------------------------------
-- Window Groups (Hyprland-style stacking)
--------------------------------------------------------------------------------

config.groups = {
	-- Enable window grouping
	enabled = true,
	-- Keybindings (all with Hyper)
	keys = {
		-- Enter the group mode. Then: toggle again = create / dissolve group,
		-- H/J/K/L = put the window into the group in that direction,
		-- out = take the window out of its group. Esc or 1s idle cancels.
		toggle = "g",
		out = "o",
		next = "n", -- Next window in group
		prev = "p", -- Previous window in group
	},
	-- Automatically add newly opened windows to the frontmost group
	-- (Hyprland default; off here because dialogs and popups also open windows)
	autoJoinNewWindows = false,
	-- State file (default: ~/.local/state/hammerspoon/groups.json)
	-- stateFile = os.getenv("HOME") .. "/.local/state/hammerspoon/groups.json",
}

--------------------------------------------------------------------------------
-- dアニメ再生ポップアップの自動退避
--------------------------------------------------------------------------------

config.pipAvoidance = {
	-- Enable the feature. The target is not moved until it is registered or
	-- auto-detected.
	enabled = false,

	-- Register or unregister the focused playback window (Hyper + O).
	-- Hyper + P is already used by window groups.
	registerKey = "o",

	-- Temporarily enable/disable automatic repositioning (Hyper + I).
	toggleKey = "i",

	-- Try to detect newly-created browser popups by app and title.
	-- Manual registration with Hyper + O remains the reliable fallback.
	autoDetect = true,
	browserApps = {
		"Safari",
		"Safari Technology Preview",
		"Google Chrome",
		"Brave Browser",
		"Microsoft Edge",
		"Firefox",
		"Arc",
		"Vivaldi",
	},
	titlePatterns = {
		"dアニメストア",
		"dアニメ",
		"animestore",
	},

	-- Layout and movement behavior.
	inset = 16,
	-- Keep all four corners as candidates. When candidates are equally good,
	-- prefer the configured row: "top" or "bottom".
	preferredVerticalPosition = "bottom",
	debounce = 0.5,
	animationDuration = 0.2,
	-- Do not move for a small amount of overlap.
	minOverlapRatio = 0.08,
	-- Avoid noisy moves when a new corner is only marginally better.
	minImprovementRatio = 0.05,
	-- Raise only after the playback window is actually moved to a better corner.
	-- Set false if the browser still activates the popup during that move.
	raiseTarget = true,

	-- Draw a visible outline around the registered playback window.
	border = {
		enabled = true,
		color = { red = 0.15, green = 0.85, blue = 1.0, alpha = 0.95 },
		width = 3,
		inset = 2,
		radius = 6,
		level = "floating",
		syncInterval = 1 / 30,
	},
}

--------------------------------------------------------------------------------
-- General Settings
--------------------------------------------------------------------------------

config.settings = {
	-- Show alert on config reload
	showReloadAlert = true,
	-- Alert duration in seconds
	alertDuration = 1,
	-- Enable auto-reload on config file changes
	autoReload = false,
	-- Manual reload hotkey (Hyper + key), set to nil to disable
	reloadKey = "r",
}

return config
