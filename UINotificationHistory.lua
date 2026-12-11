local Class = require("lua.core.class")
local NotificationColor = require("lua.core.Enums.NotificationColor")
local NotificationHistory = require("NotificationHistory")
local UITrainList = require("UITrainList")
local Window = require("gui.Window")
local Table = require("gui.Table")
local Checkbox = require("gui.Checkbox")
local TextInput = require("gui.TextInput")
local Widgets = require("gui.Widgets")

---The window of the history of the notifications of the server (see `NotificationHistory`), on `GuiTable`: the newest ones on top,
---in the color of their kind, filtered by their kinds and a piece of their text. A double click on a notification, or Enter, shows
---the schematic where the train it names stands (see `NotificationHistory.findTrain()`).
---@class UINotificationHistory : Class
---@overload fun(ui: UI): UINotificationHistory
local UINotificationHistory = Class:derive("UINotificationHistory")

---How often the window is refreshed while it is shown, in seconds.
local REFRESH_TIME = 1
---The size of the window, in tiles.
local WIDTH, HEIGHT = 64, 30
---The colors of the text of the kinds, lighter than the ones of the notifications, which are their backgrounds, so that they can be read
---on the background of the window.
---@type table<NotificationColor, number[]>
UINotificationHistory.TEXT_COLORS = {
	[NotificationColor.RED] = {1, 0.4, 0.4},
	[NotificationColor.ORANGE] = {1, 0.7, 0.3},
	[NotificationColor.GREEN] = {0.5, 0.9, 0.4},
	[NotificationColor.GRAY] = {0.65, 0.65, 0.65},
}
---The kinds shown when the client starts: the gray ones, e.g. the routes asked for, are left out.
local DEFAULT_KINDS = {errors = true, warnings = true, info = true, gray = false}

---Constructs the window, hidden, in the layer of the windows of the tree of the interface of the given UI.
---@param ui UI UI which owns this window.
function UINotificationHistory:new(ui)
	self.ui = ui
	self.window = ui.root.windows:add(Window("Historia powiadomień", WIDTH, HEIGHT), "notifications")
	self.window.visible = false
	local content = self.window.content
	---@type NotificationHistoryFilter
	self.filter = {kinds = {}, query = ""}
	local x = 0
	for i, kind in ipairs(NotificationHistory.KINDS) do
		self.filter.kinds[kind.key] = DEFAULT_KINDS[kind.key]
		content:add(Checkbox({left = x, top = 0, width = 7, height = 1}, kind.name, DEFAULT_KINDS[kind.key], function(value)
			self.filter.kinds[kind.key] = value
			self:refresh(true)
		end), "kind_" .. kind.key)
		x = x + 7
	end
	content:add(Widgets.Label({left = x + 1, top = 0, width = 4, height = 1}, "Szukaj:"))
	self.query = content:add(TextInput({left = x + 5, top = 0, right = 0, height = 1}, "", function(text)
		self.filter.query = text
		self:refresh(true)
	end), "query")
	local columns = {{title = "Czas", width = 4}, {title = "Treść"}}
	self.table = content:add(Table({left = 0, top = 1, right = 0, bottom = 0}, columns, nil, function(item) self:goToTrain(item) end), "table")
	---The version of the history shown, see `NotificationHistory.version`.
	---@type integer?
	self.shownVersion = nil
	---The time since the table has been refreshed last, in seconds.
	self.time = 0
end

---Returns the history shown: the one of the session read.
---@return NotificationHistory?
function UINotificationHistory.getHistory()
	return _Com and _Com.notificationHistory
end

---Shows this window on top, with the notifications as they are now.
function UINotificationHistory:show()
	self.window:show()
	self:refresh(true)
end

---Hides this window.
function UINotificationHistory:hide()
	self.window:hide()
end

---Returns whether this window is shown.
---@return boolean
function UINotificationHistory:isShown()
	return self.window.visible
end

---Returns the rows of the table of the given entries: the time and the text, with the number of the times it has come, if more than once.
---@param entries NotificationHistoryEntry[] The entries, the newest ones first.
---@return GuiListItem[]
function UINotificationHistory.getItems(entries)
	local items = {}
	for i, entry in ipairs(entries) do
		local text = entry.count > 1 and string.format("%s ×%d", entry.text, entry.count) or entry.text
		local time = entry.time and entry.time:str() or "--:--"
		table.insert(items, {
			-- Its number in the history, so that the row selected stays selected as newer ones come.
			id = tostring(entry.id),
			text = time .. " " .. text,
			cells = {time, text},
			-- No tip: the list shows the whole text as the tip only of a row which has been cut.
			color = UINotificationHistory.TEXT_COLORS[entry.color],
			value = entry.text,
		})
	end
	return items
end

---Builds the table again if the history has changed since, or if asked to, e.g. as the filter has changed.
---@param force boolean? Whether to build it again anyway.
function UINotificationHistory:refresh(force)
	local history = UINotificationHistory.getHistory()
	local version = history and history.version or -1
	if not force and version == self.shownVersion then
		return
	end
	self.shownVersion = version
	self.table:setItems(UINotificationHistory.getItems(history and history:getEntries(self.filter) or {}))
end

---Returns the numbers of the trains known in the session read: the timetables the server has told.
---@return table<string, true>
function UINotificationHistory.getKnownTrains()
	local known = {}
	for i, name in pairs(_Com and _Com.ids and _Com.ids.timetables or {}) do
		known[name] = true
	end
	return known
end

---Shows the schematic where the train named by the notification of the given row stands, see `UITrainList.showTrain()`.
---@param item GuiListItem The row.
function UINotificationHistory:goToTrain(item)
	local train = NotificationHistory.findTrain(tostring(item.value), UINotificationHistory.getKnownTrains())
	if not train then
		_Notifications:post("To powiadomienie nie dotyczy żadnego znanego pociągu.", NotificationColor.ORANGE)
		return
	end
	if UITrainList.showTrain(train) then
		self:hide()
	end
end

---Refreshes the table every `REFRESH_TIME` seconds while the window is shown.
---@param dt number Time delta in seconds.
function UINotificationHistory:update(dt)
	if not self:isShown() then
		return
	end
	self.time = self.time + dt
	if self.time >= REFRESH_TIME then
		self.time = 0
		self:refresh()
	end
end

return UINotificationHistory
