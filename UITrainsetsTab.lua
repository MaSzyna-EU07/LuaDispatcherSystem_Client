local Class = require("lua.core.class")
local TimetableEditor = require("TimetableEditor")
local Widgets = require("gui.Widgets")
local Table = require("gui.Table")
local TextInput = require("gui.TextInput")
local Element = require("gui.Element")
local UITrainsetHeader = require("UITrainsetHeader")

---The tab "Składy" of the editor of the timetables (see `UITimetableEditor`): the trainsets of no circulation, e.g. of a shunting locomotive,
---which the server puts on the tracks when the session starts, pasted from the clipboard, each with its whole text as the tip of its row.
---@class UITrainsetsTab : Class
---@overload fun(editor: UITimetableEditor, container: GuiElement): UITrainsetsTab
local UITrainsetsTab = Class:derive("UITrainsetsTab")

---Creates the tab in the given container.
---@param editor UITimetableEditor The editor.
---@param container GuiElement The container of the tab.
function UITrainsetsTab:new(editor, container)
	self.editor = editor
	self.container = container
	local paste = container:add(Widgets.Button({left = 0, top = 0, width = 8, height = 1}, "Wklej ze schowka", function() self:paste() end), "paste")
	paste.tip = "Dodaj skład ze schowka: tekst od `trainset` do `endtrainset`.\nMożesz także bezpośrednio skopiować pociąg w starterze.\nSerwer postawi go na torze na początku sesji."
	local remove = container:add(Widgets.Button({left = 8, top = 0, width = 4, height = 1}, "Usuń", function() self:remove() end), "remove")
	remove.tip = "Usuń zaznaczony skład."
	self.editButton = container:add(Widgets.Button({left = 12, top = 0, width = 6, height = 1}, "Edytuj skład", function() self:edit() end), "edit")
	self.editButton.tip = "Otwiera edytor tego składu."
	container:add(Widgets.Label({left = 19, top = 0, right = 0, height = 1}, "Składy spoza obiegów, stawiane na torach na początku sesji, np. lokomotywa manewrowa."))
	-- The header of the trainset selected.
	self.headerRow = container:add(Element({left = 0, top = 1, right = 0, height = 1}), "header")
	self.headerRow.transparent, self.headerRow.childMargin = true, 0
	self.table = container:add(Table({left = 0, top = 2, right = 0, bottom = 0}, TimetableEditor.TRAINSET_COLUMNS, function() self:buildHeader() end,
		function() self:edit() end), "list")
end

---Returns the index of the trainset selected, if any.
---@return integer?
function UITrainsetsTab:getSelected()
	local trainsets = self.editor:getFile().trainsets
	local index = tonumber(self.table.list.selected)
	if index and type(trainsets) == "table" and type(trainsets[index]) == "string" then
		return index
	end
	return nil
end

---Builds the fields of the header of the trainset selected again, see `UITrainsetHeader`.
function UITrainsetsTab:buildHeader()
	self.headerRow:clear()
	local index = self:getSelected()
	self.editButton.enabled = index ~= nil
	if not index then
		self.headerRow:add(Widgets.Label({left = 0, top = 0, right = 0, height = 1}, "Zaznacz skład, aby zmienić jego tor, odległość, prędkość i kierunek."), "hint")
		return
	end
	local trainsets = self.editor:getFile().trainsets
	UITrainsetHeader.add(self.headerRow, 0, 0, function() return trainsets[index] end, function(changed)
		trainsets[index] = changed
		self.editor:onChanged()
	end)
end

---Shows the trainsets as they are now.
function UITrainsetsTab:refresh()
	local items = {}
	for i, line in ipairs(TimetableEditor.getTrainsetLines(self.editor:getFile())) do
		items[i] = {id = line.timetableID, text = line.text, cells = line.cells, tip = line.tip, color = line.color}
	end
	self.table:setItems(items)
	-- The fields of the header, unless one of them is being edited.
	local focus = self.editor.ui.root.focus
	local editing = focus and focus.parent == self.headerRow
	if not editing then
		self:buildHeader()
	end
end

---Adds the trainset in the clipboard, or tells that the clipboard has none.
function UITrainsetsTab:paste()
	local trainset = TimetableEditor.normalizeTrainset(TextInput.clipboard.get() or "")
	if not trainset then
		_Notifications:post("W schowku nie ma składu (tekstu od `trainset` do `endtrainset`).", NotificationColor.RED)
		return
	end
	local file = self.editor:getFile()
	file.trainsets = _Utils.asTable(file.trainsets)
	table.insert(file.trainsets, trainset)
	self.editor:onChanged()
end

---Shows the editor of the trainset selected, see `UITrainsetEditor`.
function UITrainsetsTab:edit()
	local index = self:getSelected()
	if index then
		self.editor:editTrainset({index = index})
	end
end

---Removes the trainset selected.
function UITrainsetsTab:remove()
	local file = self.editor:getFile()
	local index = tonumber(self.table.list.selected)
	if not index or type(file.trainsets) ~= "table" or not file.trainsets[index] then
		return
	end
	table.remove(file.trainsets, index)
	if #file.trainsets == 0 then
		file.trainsets = nil
	end
	self.table.list.selected = nil
	self.editor:onChanged()
end

return UITrainsetsTab
