local Class = require("lua.core.class")
local LineQueueView = require("LineQueueView")
local Protocol = require("lua.core.Protocol")

---The window of the lines: the trains waiting to go onto each blockade, in the order they go, with where each one stands and why it waits
---(see `LineQueueView`). A double click on a train shows the schematic where it stands.
---@class UILineQueues : Class
---@overload fun(ui): UILineQueues
local UILineQueues = Class:derive("UILineQueues")

---How often the window is refreshed while it is shown, in seconds, as the trains move between the messages of the queues.
local REFRESH_TIME = 1

---Constructs the window of the lines.
---@param ui UI UI which owns this window.
function UILineQueues:new(ui)
	self.ui = ui
	self.window = self.ui:createCenteredWindow("lq", "Szlaki: pociągi czekające na wjazd", 40, 20)
	self.list = self.ui:addComboBox("lq", "list", 0, 1, 40, 19)
	---The lines shown, joined, to tell whether the list has to be built again.
	self.shown = nil
	---The time since the list has been refreshed last, in seconds.
	self.time = 0
end

---Shows this window.
function UILineQueues:show()
	self.window:show()
	self.window:setlevel()
	self.list.scrollh:hide()
	self.shown = nil
	self:refresh()
end

---Hides this window.
function UILineQueues:hide()
	self.window:hide()
end

---Returns whether this window is shown.
---@return boolean
function UILineQueues:isShown()
	return self.window.display == true
end

---Returns the lines of the list: a header for each blockade with trains waiting, and a line for each of the trains, with its timetable ID,
---or a single line if no train waits.
---@return {text: string, timetableID: string?}[]
function UILineQueues.getLines()
	local lines = {}
	for i, blockade in ipairs(LineQueueView.getBlockadesWithQueues()) do
		table.insert(lines, {text = LineQueueView.getBlockadeText(blockade)})
		for j, entry in ipairs(blockade.queue) do
			table.insert(lines, {text = "    " .. LineQueueView.getEntryText(entry), timetableID = entry.timetableID})
		end
	end
	if #lines == 0 then
		table.insert(lines, {text = "Żaden pociąg nie czeka na wjazd na szlak."})
	end
	return lines
end

---Builds the list again if its lines have changed.
function UILineQueues:refresh()
	local lines = UILineQueues.getLines()
	local texts = {}
	for i, line in ipairs(lines) do
		texts[i] = line.text
	end
	local joined = table.concat(texts, "\n")
	if joined == self.shown then
		return
	end
	self.shown = joined
	self.ui:removeElementChildren("lq/list")
	for i, line in ipairs(lines) do
		-- The value of an entry is its row and the train, so that two lines of the same train stay apart.
		local value = string.format("%d:%s", i, line.timetableID or "")
		self.ui:addEntry("lq/list", value, line.text, 0, i - 1, 39, 1, self, nil, line.timetableID and self.goToTrain or nil)
	end
end

---Shows the schematic where the train of the given entry stands, and flashes its tile.
---@param entry Gspot.option The entry.
function UILineQueues:goToTrain(entry)
	local timetableID = tostring(entry.value):match("^%d+:(.+)$")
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

---Refreshes the list every `REFRESH_TIME` seconds while the window is shown.
---@param dt number Time delta in seconds.
function UILineQueues:update(dt)
	if not self:isShown() then
		return
	end
	self.time = self.time + dt
	if self.time >= REFRESH_TIME then
		self.time = 0
		self:refresh()
	end
end

return UILineQueues
