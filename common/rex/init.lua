rex.bind("ctrl+b>ctrl+b", "pane.send_key", { key = "ctrl+b" })
rex.bind("ctrl+b>r", "client.config.reload")
rex.bind("ctrl+b>c", "client.tab.new")
rex.bind("ctrl+b>shift+5", "pane.split", { direction = "right" })
rex.bind("ctrl+b>shift+'", "pane.split", { direction = "down" })

rex.mode("repeat", { exclusive = true })
rex.bind("ctrl+b>ctrl+r", "client.mode.enter", { name = "repeat" })
rex.bind("repeat/enter", "client.mode.exit")
rex.bind("repeat/escape", "client.mode.exit")

rex.bind("ctrl+b>j", "pane.resize", { amount = 5, direction = "down" })
rex.bind("repeat/j", "pane.resize", { amount = 5, direction = "down" })
rex.bind("ctrl+b>k", "pane.resize", { amount = 5, direction = "up" })
rex.bind("repeat/k", "pane.resize", { amount = 5, direction = "up" })
rex.bind("ctrl+b>l", "pane.resize", { amount = 5, direction = "right" })
rex.bind("repeat/l", "pane.resize", { amount = 5, direction = "right" })
rex.bind("ctrl+b>h", "pane.resize", { amount = 5, direction = "left" })
rex.bind("repeat/h", "pane.resize", { amount = 5, direction = "left" })
rex.bind("ctrl+b>m", "pane.zoom")
rex.bind("repeat/m", "pane.zoom")

rex.bind("ctrl+l", "com.superlogical.terminal.clear")
rex.bind("shift+cmd+,", "client.config.reload")
rex.bind("shift+enter", "pane.send_key", { key = "shift+enter" })

-- Client settings live in the app, not the config file. Each key below is a
-- client.setting.* action name without that prefix, applied with rex do
-- apply_settings, which needs Remote Control on in the app.
-- Table mirrors the app's current settings, captured 2026-12-12. Settings the
-- app has no client.setting.* action for (inactive fade mode, activity
-- grouping, sidebar side, ssh agent socket, server options) cannot be
-- captured this way and are left out.
-- Window transparency (25%) also has no action; it is set outside this table
-- with defaults writes while Rex is quit:
--   Workspace.experiments.isAdvancedAppearanceEnabled = true
--   Workspace.usesAdvancedCustomization = true
--   Workspace.windowTransparencyPercent = 25
local settings = {
	["terminal.cursor.style"] = "block",
	["terminal.cursor.shaders"] = false,
	["terminal.typography.font"] = "Helix Mono",
	["terminal.typography.size"] = 16,
	["terminal.scrolling.smooth"] = true,
	["terminal.selection.foreground"] = "theme",
	["terminal.links.custom_schemes"] = "always",
	["interface.appearance.style"] = "glass",
	["interface.appearance.tint"] = true,
	["interface.app_icon.show_app_icon"] = "dock_only",
	["interface.panes.density"] = "compact",
	["interface.panes.headers"] = "hidden",
	["interface.toolbar.layout"] = "above",
	["interface.toolbar.auto_hide_toolbar"] = "always_show",
	["interface.tabs.color"] = "never",
	["interface.active_panes.active_border"] = true,
	["interface.active_panes.active_border_opacity"] = 0.652780330882353,
	["notifications.activity.system_notifications"] = true,
	["themes.dark.palette"] = "catppuccin-mocha",
	["themes.light.palette"] = "catppuccin-latte",
	["developer.mode.enabled"] = true,
	["developer.experimental.new_quick_switcher"] = false,
}

rex.action({
	name = "apply_settings",
	title = "Apply Settings From Config",
	run = function()
		for name, value in pairs(settings) do
			rex.client.queue("client.setting." .. name, { value = value })
		end
	end,
})

rex.bind("cmd+p", "client.palette.toggle")
rex.bind("shift+cmd+p", "pane.go_to")
