local LineQueueView = require("LineQueueView")
local Protocol = require("lua.core.Protocol")
local UITableWindow = require("UITableWindow")
local Table = require("gui.Table")

---A line of a list of the trains: its whole text, its cells, one for each column of the table (see `GuiTableColumn`), the train it is
---about, if any, its color (the text color by default), and whether it is a header, e.g. of a blockade, shown on the accent background
---across the whole width, with its text instead of the cells.
---@alias UITrainListLine {text: string, cells: string[]?, timetableID: string?, color: number[]?, header: boolean?, tip: string?}

---A window with a table of the trains, built by the given function: e.g. the trains waiting to go onto each blockade (see `LineQueueView`),
---or what the dispatchers do with the trains (see `TrainStatusView`), on `GuiTable`: the titles of the columns stay above the rows as they
---scroll, and sort them when clicked, the headers being the groups. A double click on a train, or Enter, shows the schematic where it stands.

---@class UITrainList : UITableWindow
---@overload fun(ui: UI, id: string, title: string, columns: GuiTableColumn[], getLines: fun(): UITrainListLine[]): UITrainList
local UITrainList = UITableWindow:derive("UITrainList")

---Constructs the window, hidden, in the layer of the windows of the tree of the interface of the given UI.
---@param ui UI UI which owns this window.
---@param id string The ID of the window.
---@param title string The title of the window.
---@param columns GuiTableColumn[] The columns of the table.
---@param getLines fun(): UITrainListLine[] Returns the lines of the list.
function UITrainList:new(ui, id, title, columns, getLines)
	UITableWindow.new(self, ui, id, title)
	self.getLines = getLines
	self.table = self.window.content:add(Table({left = 0, top = 0, right = 0, bottom = 0}, columns, nil, function(item) self:goToTrain(item) end), "table")
end

---Returns the rows of the table of the given lines: each one with an ID which stays the same while the line is there, so that the row
---selected stays selected, also for a train on several lines.
---@param lines UITrainListLine[] The lines.
---@return GuiListItem[]
function UITrainList.getItems(lines)
	local items, counts = {}, {}
	for i, line in ipairs(lines) do
		local key = line.header and ("header:" .. line.text) or ("train:" .. (line.timetableID or line.text))
		counts[key] = (counts[key] or 0) + 1
		table.insert(items, {
			id = string.format("%s#%d", key, counts[key]),
			text = line.text,
			cells = not line.header and line.cells or nil,
			color = line.color,
			header = line.header,
			value = line.timetableID,
		})
	end
	return items
end

---Builds the table again if its lines have changed.
function UITrainList:refresh()
	self.table:updateItems(UITrainList.getItems(self.getLines()))
end

---Shows the schematic where the given train stands, and flashes its tile. Returns whether it has been found; the user is told if not.
---@param timetableID string? The timetable ID of the train.
---@return boolean
function UITrainList.showTrain(timetableID)
	local tile, schematic = nil, nil
	if timetableID then
		tile, schematic = LineQueueView.findTrain(timetableID)
	end
	if not tile or not schematic then
		_Notifications:post(string.format("Nie wiadomo, gdzie stoi pociąg %s.", tostring(timetableID)), NotificationColor.ORANGE)
		return false
	end
	_Project:setCurrentSchematic(schematic.shortcut)
	schematic:showTile(tile.x, tile.y)
	schematic:highlightTile(tile.x, tile.y, Protocol.HighlightType.FLASH)
	return true
end

---Shows the schematic where the train of the given row stands, and flashes its tile, see `UITrainList.showTrain()`.
---@param item GuiListItem The row.
function UITrainList:goToTrain(item)
	if UITrainList.showTrain(item.value) then
		self:hide()
	end
end

return UITrainList
