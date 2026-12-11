local Class = require("lua.core.class")
local LineQueueView = require("LineQueueView")
local Protocol = require("lua.core.Protocol")
local Window = require("gui.Window")
local Table = require("gui.Table")

---A line of a list of the trains: its whole text, its cells, one for each column of the table (see `UITrainListColumn`), the train it is
---about, if any, its color (the text color by default), and whether it is a header, e.g. of a blockade, shown on the accent background
---across the whole width, with its text instead of the cells.
---@alias UITrainListLine {text: string, cells: string[]?, timetableID: string?, color: number[]?, header: boolean?}

---A column of the table of a list of the trains: its title, and its width in tiles, or none for the column which takes the rest of the width.
---@alias UITrainListColumn {title: string, width: integer?}

---A window with a table of the trains, built by the given function: e.g. the trains waiting to go onto each blockade (see `LineQueueView`),
---or what the dispatchers do with the trains (see `TrainStatusView`), on `GuiTable`: the titles of the columns stay above the rows as they
---scroll, and sort them when clicked, the headers being the groups. A double click on a train, or Enter, shows the schematic where it stands.
---
---`getColumnSpans()`, `fitText()` and `drawLine()` draw the lines of the list of the editor of the timetables on Gspot, until it is moved
---onto `gui` too.
---@class UITrainList : Class
---@overload fun(ui: UI, id: string, title: string, columns: UITrainListColumn[], getLines: fun(): UITrainListLine[]): UITrainList
local UITrainList = Class:derive("UITrainList")

---How often the window is refreshed while it is shown, in seconds, as the trains move between the messages of the server.
local REFRESH_TIME = 1
---The size of the window, in tiles.
local WIDTH, HEIGHT = 64, 30
---The margin of the text of a cell from its left edge, in pixels: as the labels of the titles of the columns have it.
local TEXT_MARGIN = 5
---The width of the lines of the list, in tiles: the window without the scroll bar.
local LINE_WIDTH = WIDTH - 1

---Returns the left edge and the width of each of the given columns, in tiles from the left edge of the line, see `UITrainListColumn`.
---@param columns UITrainListColumn[] The columns.
---@param lineWidth integer? The width of the line, in tiles: the one of this window by default.
---@return {x: integer, width: integer}[]
function UITrainList.getColumnSpans(columns, lineWidth)
	lineWidth = lineWidth or LINE_WIDTH
	local fixed = 0
	for i, column in ipairs(columns) do
		fixed = fixed + (column.width or 0)
	end
	local spans, x = {}, 0
	for i, column in ipairs(columns) do
		local width = column.width or math.max(lineWidth - fixed, 1)
		spans[i] = {x = x, width = width}
		x = x + width
	end
	return spans
end

---Returns the given text cut so that it fits in the given width in the given font, with `…` at its end if it has been cut,
---and whether it has been cut.
---@param text string The text.
---@param font love.Font The font.
---@param width number The width, in pixels.
---@return string, boolean
function UITrainList.fitText(text, font, width)
	if font:getWidth(text) <= width then
		return text, false
	end
	while #text > 0 and font:getWidth(text .. "…") > width do
		-- The last character, with the continuation bytes of UTF-8 (`10xxxxxx`) before it.
		local i = #text
		while i > 1 and text:byte(i) >= 0x80 and text:byte(i) < 0xC0 do
			i = i - 1
		end
		text = text:sub(1, i - 1)
	end
	return text .. "…", true
end

---An entry of a list of the trains: the whole text of its line, its cells and the spans of the columns in pixels, its color,
---and the background of a header, see `UITrainListLine`.
---@class UITrainListEntry : Gspot.option
---@field fullText string
---@field cells string[]?
---@field spans {x: number, width: number}[]
---@field lineColor number[]?
---@field headerColor number[]?
---@field draw fun(this: UITrainListEntry, pos: table)

---Draws a line of a list, see `UITrainListLine`, also of another window (see `UITimetableEditor`): its background as a button, the accent color for a header, and its cells from the left
---of their columns, or the whole text of a header across the line, in its color, each cut to fit, with the whole text of the line
---shown when hovering over it if anything has been cut.
---@param this UITrainListEntry The entry of the line.
---@param pos table The position of the entry.
function UITrainList.drawLine(this, pos)
	local selected = this.parent and this.value == this.parent.value
	if this == this.Gspot.mousein then
		love.graphics.setColor(selected and this.style.focus or this.style.hilite)
	else
		love.graphics.setColor(selected and this.style.hilite or this.headerColor or this.style.default)
	end
	this:drawshape(pos)
	local font = this.style.font
	local y = math.floor(pos.y + (pos.h - font:getHeight()) / 2 + 0.5)
	love.graphics.setColor(this.lineColor or this.style.labelfg or this.style.fg)
	local anyCut = false
	local cells, spans = this.cells or {this.fullText}, this.cells and this.spans or {{x = 0, width = pos.w}}
	for i, cell in ipairs(cells) do
		local span = spans[i]
		if span then
			local text, cut = UITrainList.fitText(cell, font, span.width - TEXT_MARGIN * 2)
			anyCut = anyCut or cut
			love.graphics.print(text, math.floor(pos.x + span.x + TEXT_MARGIN + 0.5), y)
		end
	end
	this.tip = anyCut and this.fullText or nil
end

---Constructs the window, hidden, in the layer of the windows of the tree of the interface of the given UI.
---@param ui UI UI which owns this window.
---@param id string The ID of the window.
---@param title string The title of the window.
---@param columns UITrainListColumn[] The columns of the table.
---@param getLines fun(): UITrainListLine[] Returns the lines of the list.
function UITrainList:new(ui, id, title, columns, getLines)
	self.ui = ui
	self.id = id
	self.getLines = getLines
	self.window = ui.root.windows:add(Window(title, WIDTH, HEIGHT), id)
	self.window.visible = false
	local tableColumns = {}
	for i, column in ipairs(columns) do
		tableColumns[i] = {title = column.title, width = column.width}
	end
	self.table = self.window.content:add(Table({left = 0, top = 0, right = 0, bottom = 0}, tableColumns, nil, function(item) self:goToTrain(item) end), "table")
	---The lines shown, joined, to tell whether the table has to be built again.
	self.shown = nil
	---The time since the table has been refreshed last, in seconds.
	self.time = 0
end

---Shows this window on top, with the lines as they are now.
function UITrainList:show()
	self.window:show()
	self.shown = nil
	self:refresh()
end

---Hides this window.
function UITrainList:hide()
	self.window:hide()
end

---Returns whether this window is shown.
---@return boolean
function UITrainList:isShown()
	return self.window.visible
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
	local lines = self.getLines()
	local texts = {}
	for i, line in ipairs(lines) do
		-- The color and the header are shown too, so a line whose color has changed is built again.
		texts[i] = string.format("%s|%s|%s|%s", line.text, line.cells and table.concat(line.cells, "\t") or "", line.color and table.concat(line.color, ",") or "", tostring(line.header))
	end
	local joined = table.concat(texts, "\n")
	if joined == self.shown then
		return
	end
	self.shown = joined
	self.table:setItems(UITrainList.getItems(lines))
end

---Shows the schematic where the train of the given row stands, and flashes its tile.
---@param item GuiListItem The row.
function UITrainList:goToTrain(item)
	local timetableID = item.value
	local tile, schematic = nil, nil
	if timetableID then
		tile, schematic = LineQueueView.findTrain(timetableID)
	end
	if not tile or not schematic then
		_Notifications:post(string.format("Nie wiadomo, gdzie stoi pociąg %s.", tostring(timetableID)), NotificationColor.ORANGE)
		return
	end
	_Project:setCurrentSchematic(schematic.shortcut)
	schematic:highlightTile(tile.x, tile.y, Protocol.HighlightType.FLASH)
	self:hide()
end

---Refreshes the table every `REFRESH_TIME` seconds while the window is shown.
---@param dt number Time delta in seconds.
function UITrainList:update(dt)
	if not self:isShown() then
		return
	end
	self.time = self.time + dt
	if self.time >= REFRESH_TIME then
		self.time = 0
		self:refresh()
	end
end

return UITrainList
