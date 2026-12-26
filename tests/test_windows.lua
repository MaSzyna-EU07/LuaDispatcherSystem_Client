-- The windows and the panes of the client moved onto the new interface (`gui`): the list of the schematics, the right, bottom and train panes,
-- and where the panes and the picker of the tiles are at the size of the window and the scale.
local T = dofile("tests/helper.lua")

---A font of 10 pixels a byte.
local FONT = {getWidth = function(_, text) return #text * 10 end, getHeight = function() return 10 end}

T.test("the list of the schematics selects one, saves its name, shortcut and length, goes to it, moves and deletes it", function()
	local UI = require("UI")
	local UISchematicList = require("UISchematicList")
	local ui = UI()
	---@diagnostic disable-next-line: duplicate-set-field
	ui.root.getFont = function() return FONT end
	local schematics = {
		{shortcut = "Rem", name = "Rembertów", length = nil, getFullName = function(this) return this.name .. " (" .. this.shortcut .. ")" end},
		{shortcut = "Sul", name = "Sulejówek", length = 4.5, getFullName = function(this) return this.name .. " (" .. this.shortcut .. ")" end},
	}
	local calls = {}
	local previous = _Project
	_Project = {
		currentSchematicID = "Rem",
		getSchematics = function() return schematics end,
		getSchematic = function(_, shortcut)
			for i, schematic in ipairs(schematics) do
				if schematic.shortcut == shortcut then
					return schematic
				end
			end
		end,
		setSchematicLength = function(_, shortcut, length) table.insert(calls, "length " .. shortcut .. " " .. tostring(length)) end,
		renameSchematic = function(_, shortcut, name, id)
			table.insert(calls, "rename " .. shortcut .. " " .. name .. " " .. id)
			local schematic = _Project:getSchematic(shortcut)
			schematic.shortcut, schematic.name = id, name
		end,
		setCurrentSchematic = function(_, shortcut) table.insert(calls, "go " .. shortcut) end,
		moveSchematicDown = function(_, shortcut) table.insert(calls, "down " .. shortcut) end,
		addSchematic = function() table.insert(schematics, {shortcut = "St1", name = "", getFullName = function() return "St1" end}) end,
	}
	local list = UISchematicList(ui)
	list:show()
	ui.root:updateLayout()
	assert(list.window.visible and list.schematics.selected == "Rem" and list.name.text == "Rembertów" and list.length.text == "")
	-- Selected by a click: its fields.
	local row = assert(list.schematics.rows:find("Sul"))
	ui.root:mousepressed(row.x + 5, row.y + 5, 1)
	ui.root:mousereleased(row.x + 5, row.y + 5, 1)
	assert(list.schematics.selected == "Sul" and list.name.text == "Sulejówek" and list.length.text == "4.5")
	-- A wrong length is told, and nothing is saved.
	T.notifications = {}
	list.length:setText("abc")
	list.length:onSubmit()
	assert(T.notifications[1]:find("Długość") and #calls == 0)
	-- Saved with Enter in a field.
	list.length:setText("5,5")
	list.id:setText("Su")
	list.id:onSubmit()
	assert(calls[1] == "length Sul 5.5" and calls[2] == "rename Sul Sulejówek Su" and list.schematics.selected == "Su", table.concat(calls, "; "))
	assert(list.schematics.items[2].text == "Sulejówek (Su)")
	-- Taken shortcut.
	list.id:setText("Rem")
	list.id:onSubmit()
	assert(T.notifications[#T.notifications]:find("zajęty") and #calls == 2)
	local down = assert(list.window.content:find("down"))
	ui.root:mousepressed(down.x + 5, down.y + 5, 1)
	ui.root:mousereleased(down.x + 5, down.y + 5, 1)
	assert(calls[3] == "down Su")
	list:addSchematic()
	assert(#list.schematics.items == 3)
	list.schematics:activate()
	assert(calls[4] == "go Su" and not list.window.visible)
	-- Scrolled to the current one when shown, if there are more of them than fit.
	for i = 1, 30 do
		local shortcut = "X" .. i
		table.insert(schematics, {shortcut = shortcut, name = shortcut, getFullName = function() return shortcut end})
	end
	_Project.currentSchematicID = "X30"
	list:show()
	ui.root:updateLayout()
	local box, last = list.schematics, assert(list.schematics.rows:find("X30"))
	assert(box.scroll > 0 and last.y >= box.y and last.y + last.h <= box.y + box.h)
	_Project = previous
end)

T.test("the panes are at the edges of the window, grow with the scale, and the picker of the tiles stays under the top pane", function()
	local UI = require("UI")
	local UIRightPane, UIBottomPane, UITrainPane, UITopPane = require("UIRightPane"), require("UIBottomPane"), require("UITrainPane"), require("UITopPane")
	local previous, picker = _Project, _Picker
	_Project = {getCurrentSchematic = function() return nil end, getSavePath = function() return nil end, isUnsaved = function() return false end}
	_Picker = require("Picker")()
	local ui = UI()
	ui.topPane, ui.rightPane, ui.bottomPane, ui.trainPane = UITopPane(ui), UIRightPane(ui), UIBottomPane(ui), UITrainPane(ui)
	ui:resize(1600, 900)
	ui.root:updateLayout()
	local right, bottom, train, top = ui.rightPane.pane, ui.bottomPane.pane, ui.trainPane.pane, ui.topPane.pane
	assert(right.x == 1600 - 280 and right.w == 280 and right.h == 900)
	assert(bottom.y == 880 and bottom.w == 1320 and top.w == 1320)
	assert(train.x == 1320 - 400 and train.y == 880 - 220, train.x .. "," .. train.y)
	assert(_Picker.y == 25 and _Picker.boxY == 25 - _Picker.margin)
	-- The schematic is between the picker, the right pane and the train pane, with the timetable on the left of the latter.
	local SchematicView = require("SchematicView")
	local area = SchematicView.area
	assert(area.x == 0 and area.y == _Picker.boxY + _Picker.boxH + 2 and area.w == right.x and area.y + area.h == train.y)
	-- The buttons of the modes and of the highlights end 10 pixels before the right pane, in two rows.
	local last, lastHighlight = _Picker.buttons[#_Picker.buttons], _Picker.highlightButtons[#_Picker.highlightButtons]
	assert(last.x + 40 == 1320 - 10 and last.y == 25 and lastHighlight.x == last.x and lastHighlight.y == 55, last.x .. "," .. last.y)
	assert(_Picker.buttons[1].x == last.x - (#_Picker.buttons - 1) * 45)
	ui:resize(2400, 1350)
	ui.root:updateLayout()
	assert(ui.root.scale == 1.5 and right.w == 420 and right.x == 2400 - 420 and bottom.y == 1350 - 30 and bottom.w == 2400 - 420)
	assert(train.x == 2400 - 420 - 600 and _Picker.y == 35, "under the top pane of 30 pixels")
	assert(last.x + 40 == 2400 - 420 - 10 and last.y == 35 and lastHighlight.y == 65, "at the right pane")
	assert(SchematicView.area.w == right.x and SchematicView.area.y + SchematicView.area.h == train.y, "resized with the window")
	SchematicView.setArea(0, 0, 1600, 900)
	_Project, _Picker = previous, picker
end)

T.test("the bottom pane sends a command and shows the status and the time, and the train pane sends the timetable to the train", function()
	local UI = require("UI")
	local UIBottomPane, UITrainPane = require("UIBottomPane"), require("UITrainPane")
	local Time = require("lua.core.Time")
	local previousCom, previousProject = _Com, _Project
	local sent = {}
	_Com = {sendCommand = function(_, command) table.insert(sent, command) end}
	local ui = UI()
	local bottom = UIBottomPane(ui)
	bottom.command:setText("ob Rem_4")
	bottom.command:onSubmit()
	assert(sent[1] == "ob Rem_4" and bottom.command.text == "")
	bottom:setStatus("Połączono", {0, 1, 0}, "log")
	assert(bottom.comStatus.text == "Połączono" and bottom.comStatus.color[2] == 1 and bottom.comStatus.ownTip == "log")
	bottom:setTime(Time({s = 24 * 3600 + 3600}))
	assert(bottom.timeLabel.text == "01:00" and bottom.timeLabel.ownTip == "Dzień 2")
	local commands = {}
	local tile = {trackID = "Rem_4", sendTrainCommand = function(_, command, a, b) table.insert(commands, command) end}
	_Project = {getCurrentSchematic = function() return {selectedTiles = {getItems = function() return {tile, tile} end}} end}
	local train = UITrainPane(ui)
	T.notifications = {}
	local button = assert(train.pane:find("content/timetable")) --[[@as GuiButton]]
	button:onClick()
	assert(T.notifications[1] and #commands == 0, "no timetable given")
	train.timetableID:setText("ROJ1")
	button:onClick()
	assert(commands[1] == "Timetable:luascript/ROJ1" and #commands == 1, "once for the track")
	-- The shunting of the three tracks selected, with the number of the cars taken, if entered.
	local tiles = {{trackID = "A"}, {trackID = "B"}, {trackID = "C"}}
	_Project = {getCurrentSchematic = function() return {selectedTiles = {getItems = function() return tiles end}} end}
	local shunting = assert(train.pane:find("content/shunting_freight")) --[[@as GuiButton]]
	shunting:onClick()
	assert(sent[#sent] == "mn A B C t", sent[#sent])
	train.shuntingCount:setText("3")
	shunting:onClick()
	assert(sent[#sent] == "mn A B C t 3", sent[#sent])
	_Com, _Project = previousCom, previousProject
end)

T.test("the editor of the timetables fits in a window of 1600 by 900 pixels with the unit of 22 pixels, with its form and its stations", function()
	local Root = require("gui.Root")
	local UI = require("UI")
	local UITimetableEditor = require("UITimetableEditor")
	local previousUnit, previous = Root.BASE_UNIT, _Project
	Root.BASE_UNIT = 22
	_Project = {index = function() end, timetables = {version = 1, timetables = {R1 = {start = "10:00", stations = {{name = "A", travelTime = 0}, {name = "B", travelTime = 5}}}}, circulations = {}},
		getSchematics = function() return {} end, markTimetablesUnsaved = function() end}
	local ui = UI()
	---@diagnostic disable-next-line: duplicate-set-field
	ui.root.getFont = function() return FONT end
	ui:resize(1600, 900)
	local editor = UITimetableEditor(ui)
	editor:show()
	ui.root:updateLayout()
	local window = editor.window
	assert(window.w == 72 * 22 and window.x >= window.outset and window.x + window.w + window.outset <= 1600, window.x .. "+" .. window.w)
	-- The last field of the header and the buttons of the stations within the form.
	local name, remove = assert(editor.form:find("h_name")), assert(editor.form:find("stations/1/b4"))
	assert(name.x + name.w <= editor.form.x + editor.form.w and remove.x + remove.w <= editor.form.x + editor.form.w)
	Root.BASE_UNIT, _Project = previousUnit, previous
end)

T.finish()
