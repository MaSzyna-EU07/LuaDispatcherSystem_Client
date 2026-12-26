local Class = require("lua.core.class")
local Element = require("gui.Element")
local Widgets = require("gui.Widgets")
local TextInput = require("gui.TextInput")

---@class UITrainPane : Class
---@overload fun(ui): UITrainPane
local UITrainPane = Class:derive("UITrainPane")

---The size of the pane, in units: the timetable on its left is as high, see `UITimetablePane`.
UITrainPane.WIDTH, UITrainPane.HEIGHT = 20, 11

---Constructs the UI train pane, above the bottom pane and on the left of the right pane, in the layer of the panes of the tree
---of the interface of the given UI. The commands for the driver are on the left, and the ones for the dispatchers of the server on the right.
---@param ui UI UI which owns this pane.
function UITrainPane:new(ui)
	self.ui = ui
	self.pane = ui.root.panes:add(Widgets.Panel({}), "train")
	local title = self.pane:add(Widgets.Panel({left = 0, top = 0, right = 0, height = 1}, "window_title"), "title")
	title:add(Widgets.Label({left = 0, top = 0, width = 10, bottom = 0}, "Komendy pociągów"))
	title:add(Widgets.Label({left = 10, top = 0, width = 9, bottom = 0}, "Manewry i tory"))
	-- At the right end of both this pane and the timetable, which it collapses.
	self.collapseButton = title:add(Widgets.Button({right = 0, top = 0, width = 1, bottom = 0}, "", function()
		self.ui:setLowerPanesCollapsed(not _Settings.lowerPanesCollapsed)
	end), "collapse")
	---Everything under the title.
	self.content = self.pane:add(Element({left = 0, top = 1, right = 0, bottom = 0}), "content")
	local pane = self.content
	local function button(id, x, y, text, action)
		return pane:add(Widgets.Button({left = x, top = y, width = 5, height = 1}, text, action), id)
	end
	local function buttonWide(id, x, y, text, action)
		return pane:add(Widgets.Button({left = x, top = y, width = 10, height = 1}, text, action), id)
	end
	local function input(id, x, y, w)
		return pane:add(TextInput({left = x, top = y, width = w, height = 1}), id)
	end
	button("horn", 0, 0, "Zatrąb", function() self:sendToCurrentTrain("Warning_signal", 1, 1) end)
	button("radiostop", 5, 0, "RADIOSTOP!", function() self:sendToCurrentTrain("Emergency_brake", 0, 0) end)

	self.timetableID = input("timetable_id", 0, 1, 5)
	button("timetable", 5, 1, "Nadaj rozkład", function()
		if not self.timetableID.text:match("^%S+$") then
			_Notifications:post("Podaj nazwę rozkładu (bez spacji)!", NotificationColor.RED)
			return
		end
		self:sendToCurrentTrain("Timetable:luascript/" .. self.timetableID.text, 0, 0)
	end)

	button("on", 0, 2, "Włącz pojazd", function() self:sendToCurrentTrain("Prepare_engine", 1, 0) end)
	button("off", 5, 2, "Wyłącz pojazd", function() self:sendToCurrentTrain("Prepare_engine", 0, 0) end)

	button("pc2", 0, 3, "Pc2", function() self:sendToCurrentTrain("SetLights", 22, -1) end)
	button("pc1", 5, 3, "Pc1", function() self:sendToCurrentTrain("SetLights", 21, -1) end)

	button("wait", 0, 4, "Usuń rozkazy", function() self:sendToCurrentTrain("Wait_for_orders", 0, 0) end)
	button("shp", 5, 4, "SHP", function() self:sendToCurrentTrain("CabSignal", -1, -1) end)

	self.shuntP1 = input("shunt_p1", 0, 5, 3)
	self.shuntP2 = input("shunt_p2", 3, 5, 3)
	pane:add(Widgets.Button({left = 6, top = 5, width = 4, height = 1}, "Shunt", function()
		self:sendToCurrentTrain("Shunt", tonumber(self.shuntP1.text), tonumber(self.shuntP2.text))
		self.shuntP1:setText("")
		self.shuntP2:setText("")
	end), "shunt")

	button("shunt_disconnect", 0, 6, "Rozłącz (N)", function()
		self:sendToCurrentTrain("Shunt", tonumber(self.shuntDisconnectN.text) or 0, 0)
		self.shuntDisconnectN:setText("")
	end)
	self.shuntDisconnectN = input("shunt_disconnect_n", 5, 6, 5)

	button("shunt_connect_1", 0, 7, "Podł. i spychaj", function() self:sendToCurrentTrain("Shunt", -1, 3) end)
	button("shunt_connect_2", 5, 7, "Podł. i ciągnij", function() self:sendToCurrentTrain("Shunt", -1, -3) end)

	button("shunt_connect_3", 0, 8, "Podł. i czekaj", function() self:sendToCurrentTrain("Shunt", -2, 3) end)
	button("shunt_connect_4", 5, 8, "Podł. i koniec", function() self:sendToCurrentTrain("Shunt", -3, 3) end)

	button("shunt_stop", 0, 9, "Stój", function() self:sendToCurrentTrain("ShuntVelocity", 0, 0) end)
	button("change_dir", 5, 9, "Zmień kierun.", function() self:sendToCurrentTrain("Change_direction", 0, 0) end)

	button("run_around", 10, 0, "Oblot", function() self:sendTrackCommand("ob") end)
	button("run_around_stop", 15, 0, "Przerwij oblot", function() self:sendTrackCommand("obx") end)

	button("shunting_freight", 10, 1, "Manewry tow.", function() self:sendShuntingCommand(false) end)
	button("shunting_passenger", 15, 1, "Manewry os.", function() self:sendShuntingCommand(true) end)

	-- How many cars the shunting takes, the ones nearest to the locomotive; all of them without a number.
	pane:add(Widgets.Label({left = 10, top = 2, width = 5, height = 1}, "Ile wagonów"))
	self.shuntingCount = input("shunting_count", 15, 2, 5)
	self.shuntingCount.filter = function(char) return char:find("[%dzZkK]") ~= nil end
	self.shuntingCount.placeholder = "wszystkie"
	self.shuntingCount.tip = "Ile wagonów biorą komendy „Manewry tow./os.”, licząc od lokomotywy.\n„z” - do zapełnienia toru docelowego, a z „k” na końcu (np. „zk”, „12k”) kawałkami,\ngdy wagony z lokomotywą nie mieszczą się na żadnym torze wyciągowym."

	button("shunting_stop", 10, 3, "Przerwij man.", function() self:sendTrackCommand("mnx") end)
	-- The shunting program of the track selected (`mnp`): resumed from its task after it has paused, the task skipped, or stopped.
	button("shunting_program_resume", 15, 3, "Wznów prog.", function() self:sendTrackCommand("mnp", "w") end)
	button("shunting_program_skip", 10, 4, "Pomiń zadanie", function() self:sendTrackCommand("mnp", "p") end)
	button("shunting_program_stop", 15, 4, "Zatrzymaj prog.", function() self:sendTrackCommand("mnp", "x") end)

	-- The tracks selected held by the dispatcher without a route (`tz`), or released (`tzx`), see `TrackHoldView`.
	button("track_hold", 10, 5, "Trzymaj tor", function() self:sendTrackCommand("tz") end).tip = "Trzymaj zaznaczone tory bez przebiegu. Serwer nie będzie prowadził przez nie ruchu."
	button("track_release", 15, 5, "Zwolnij tor", function() self:sendTrackCommand("tzx") end).tip = "Zwolnij trzymanie zaznaczonych torów, także przez manewry albo postój, które wtedy przerwą swoją pracę."

	-- The shunting of the train selected with its own locomotive at its stop (`mpx`), or what is left of it, skipped: the train may leave.
	buttonWide("train_shunting_skip", 10, 6, "Pomiń manewry pociągu", function() self:sendTrackCommand("mpx") end).tip = "Pomiń manewry pociągu własną lokomotywą na postoju (to, co z nich zostało). Pociąg będzie mógł odjechać."
	self:setCollapsed(false)
end

---Leaves only the title of this pane, or shows it whole, together with the timetable, see `UI:setLowerPanesCollapsed()`.
---@param collapsed boolean
function UITrainPane:setCollapsed(collapsed)
	self.pane:setLayout({right = 14, bottom = 1, width = UITrainPane.WIDTH, height = collapsed and 1 or UITrainPane.HEIGHT})
	self.collapseButton.icon = collapsed and "arrow_up" or "arrow_down"
	self.collapseButton.fallbackText = collapsed and "▲" or "▼"
	self.collapseButton.tip = collapsed and "Rozwiń rozkład jazdy i komendy pociągów." or "Zwiń rozkład jazdy i komendy pociągów."
	if collapsed then
		-- A field here gives the focus up.
		self.content:hide()
	else
		self.content:show()
	end
end

---Sends the command of the shunting (`mn`) for the three tracks selected in this order: the track of the shunting locomotive, the track
---of the cars and the track they are taken to, with the number of the cars taken, if entered (see `shuntingCount`). Tells the player to select
---them if they are not three.
---@private
---@param passenger boolean Whether the cars are passenger cars, which the locomotive couples to with the air pipe and the heating too.
function UITrainPane:sendShuntingCommand(passenger)
	local tiles = self:getSelectedTrackTiles()
	if #tiles ~= 3 then
		_Notifications:post("Zaznacz po kolei trzy tory: lokomotywy, wagonów i docelowy!", NotificationColor.RED)
		return
	end
	local command = string.format("mn %s %s %s %s", tiles[1].trackID, tiles[2].trackID, tiles[3].trackID, passenger and "o" or "t")
	_Com:sendCommand(command .. UITrainPane.getShuntingCountParams(self.shuntingCount.text))
end

---Returns the parameters of the command of the shunting (`mn`) after the kind of the cars, from the text of the number of the cars
---(see `shuntingCount`): the number, or `z` for as many as fit on the target track, nothing for all of them, or `w` before `k` for pieces,
---if the text has `k`; e.g. `" 12 k"` for `"12k"`, `" w k"` for `"k"`.
---@param text string The text.
---@return string
function UITrainPane.getShuntingCountParams(text)
	text = text:lower()
	local pieces = text:find("k") ~= nil
	local count = text:find("z") and "z" or tonumber(text:match("%d+") or "")
	if not count or count == 0 then
		count = pieces and "w" or nil
	end
	if not count then
		return ""
	end
	return " " .. tostring(count) .. (pieces and " k" or "")
end

---Returns the first selected tile of each track of the selected tiles of the current schematic, in the order of the selection:
---several selected tiles can belong to the same track, and a command is sent for each track only once.
---@private
---@return Tile[]
function UITrainPane:getSelectedTrackTiles()
	local schematic = _Project:getCurrentSchematic()
	if not schematic then
		return {}
	end
	local tiles = {}
	local found = {}
	for i, tile in ipairs(schematic.selectedTiles:getItems()) do
		if tile.trackID and not found[tile.trackID] then
			found[tile.trackID] = true
			table.insert(tiles, tile)
		end
	end
	return tiles
end

---Sends a command to the trains on the tracks of the selected tiles, once per track.
---@private
---@param str string The command string.
---@param num1 number? The first number.
---@param num2 number? The second number.
function UITrainPane:sendToCurrentTrain(str, num1, num2)
	for i, tile in ipairs(self:getSelectedTrackTiles()) do
		tile:sendTrainCommand(str, num1, num2)
	end
end

---Sends a server command with the track of each selected tile as its parameter, once per track.
---Used for the commands which the server carries out for the train on a track, like the run-around of its locomotive.
---@private
---@param command string The command name.
---@param argument string? The parameter after the track, if any.
function UITrainPane:sendTrackCommand(command, argument)
	for i, tile in ipairs(self:getSelectedTrackTiles()) do
		_Com:sendCommand(command .. " " .. tile.trackID .. (argument and " " .. argument or ""))
	end
end

return UITrainPane