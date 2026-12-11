local Class = require("lua.core.class")
local TimetableEditor = require("TimetableEditor")
local Widgets = require("gui.Widgets")
local Table = require("gui.Table")
local TextInput = require("gui.TextInput")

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
	paste.tip = "Dodaj skład ze schowka: tekst od `trainset` do `endtrainset`. Serwer postawi go na torze na początku sesji."
	local remove = container:add(Widgets.Button({left = 8, top = 0, width = 4, height = 1}, "Usuń", function() self:remove() end), "remove")
	remove.tip = "Usuń zaznaczony skład."
	container:add(Widgets.Label({left = 13, top = 0, right = 0, height = 1}, "Składy spoza obiegów, stawiane na torach na początku sesji, np. lokomotywa manewrowa."))
	local columns = {}
	for i, column in ipairs(TimetableEditor.TRAINSET_COLUMNS) do
		columns[i] = {title = column.title, width = column.width, sortable = false}
	end
	self.table = container:add(Table({left = 0, top = 1, right = 0, bottom = 0}, columns), "list")
end

---Shows the trainsets as they are now.
function UITrainsetsTab:refresh()
	local items = {}
	for i, line in ipairs(TimetableEditor.getTrainsetLines(self.editor:getFile())) do
		items[i] = {id = line.timetableID, text = line.text, cells = line.cells}
	end
	self.table:setItems(items)
end

---Adds the trainset in the clipboard, or tells that the clipboard has none.
function UITrainsetsTab:paste()
	local trainset = TimetableEditor.normalizeTrainset(TextInput.clipboard.get() or "")
	if not trainset then
		_Notifications:post("W schowku nie ma składu (tekstu od `trainset` do `endtrainset`).", NotificationColor.RED)
		return
	end
	local file = self.editor:getFile()
	file.trainsets = type(file.trainsets) == "table" and file.trainsets or {}
	table.insert(file.trainsets, trainset)
	self.editor:onChanged()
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
