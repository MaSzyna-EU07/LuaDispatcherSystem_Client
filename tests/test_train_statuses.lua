-- What the dispatchers do with the trains, as the window of the trains and the tooltips of the tracks show it (`TrainStatusView`):
-- the main status of each train, the trains waiting longest first, and the reasons in Polish.
local T = dofile("tests/helper.lua")
---@diagnostic disable: invisible
local Objects = require("Objects")
local Time = require("lua.core.Time")
local TrainWaitReason = require("lua.core.Enums.TrainWaitReason")
local LineWaitReason = require("lua.core.Enums.LineWaitReason")
local BlockadeDirection = require("lua.core.Enums.BlockadeDirection")
local TrainStatusView = require("TrainStatusView")
_Project = {getSchematics = function() return {} end}

---Returns a status with the given fields, since the given minute after 10:00.
local function status(reason, entered, minute, by, time)
	return {reason = reason, entered = entered, since = Time.hm(10, minute), by = by, time = time}
end

T.test("the main status is one a train should not be in on its schematic, then on another one, then a status on its schematic", function()
	_Obj = Objects()
	-- R1 is on Rem, with its routes set, and the next station WAt holds it already.
	_Obj:setTrainStatus("R1", "Rem", status(TrainWaitReason.ROUTES_SET, true, 0))
	_Obj:setTrainStatus("R1", "WAt", status(TrainWaitReason.TRAIN_IN_FRONT, false, 5))
	local main, schematic = TrainStatusView.getMainStatus("R1")
	assert(schematic == "WAt" and main and main.reason == TrainWaitReason.TRAIN_IN_FRONT)
	_Obj:setTrainStatus("R1", "Rem", status(TrainWaitReason.TRACK_TAKEN, true, 8, "Rembertów, tor 4"))
	main, schematic = TrainStatusView.getMainStatus("R1")
	assert(schematic == "Rem", "on its schematic first")
	_Obj:setTrainStatus("R1", "Rem", status(TrainWaitReason.DEPARTURE, true, 8, nil, Time.hm(10, 20)))
	_Obj:setTrainStatus("R1", "WAt", nil)
	main, schematic = TrainStatusView.getMainStatus("R1")
	assert(schematic == "Rem" and main and TrainStatusView.getReasonText("R1", main) == "odjazd o 10:20")
	assert(TrainStatusView.getMainStatus("R9") == nil)
end)

T.test("the window shows the trains waiting longest first, then the ones in a status they should be in, by their numbers", function()
	_Obj = Objects()
	_Obj:addTimetable("R2"):setHeader("R", nil, nil)
	_Obj:setTrainStatus("A1", "Sul", status(TrainWaitReason.ROUTES_SET, true, 0))
	_Obj:setTrainStatus("R2", "Rem", status(TrainWaitReason.LETS_PASS, true, 10, "IC1"))
	_Obj:setTrainStatus("T3", "WWT", status(TrainWaitReason.CAB_CHANGE, true, 4, nil, Time.hm(10, 7)))
	local lines = TrainStatusView.getWindowLines()
	assert(#lines == 3 and lines[1].timetableID == "T3" and lines[2].timetableID == "R2" and lines[3].timetableID == "A1")
	assert(lines[1].text == "T3, ?: WWT: zmiana kabiny do 10:07, od 10:04", lines[1].text)
	assert(lines[2].text == "R2 (R), ?: Rem: przepuszcza IC1, od 10:10", lines[2].text)
	assert(table.concat(assert(lines[2].cells), "|") == "R2|R|?|Rem|przepuszcza IC1|10:10|", table.concat(lines[2].cells or {}, "|"))
	assert(#TrainStatusView.COLUMNS == #lines[2].cells, "a cell for each column")
	_Obj = Objects()
	assert(#TrainStatusView.getWindowLines() == 1 and TrainStatusView.getWindowLines()[1].timetableID == nil, "no train")
end)

T.test("a train waiting for a line tells the reason of its queue, and the tooltip lists its status on each schematic", function()
	_Obj = Objects()
	local blockade = _Obj:addBlockade("Sul-Rem", {})
	blockade:setQueue({{timetableID = "TM1", direction = BlockadeDirection.BACKWARD, ready = false, reason = LineWaitReason.NO_ROOM_AHEAD, by = "Warszawa Rembertów"}})
	local line = status(TrainWaitReason.LINE, true, 0, "Sul-Rem")
	assert(TrainStatusView.getReasonText("TM1", line) == "czeka na szlak Sul-Rem: brak miejsca do czekania w stacji Warszawa Rembertów")
	assert(TrainStatusView.getReasonText("X9", line) == "czeka na szlak Sul-Rem", "not in its queue")
	_Obj:setTrainStatus("TM1", "WWT", line)
	_Obj:setTrainStatus("TM1", "Rem", status(TrainWaitReason.ARRIVING, false, 1, "Warszawa Rembertów"))
	local lines = TrainStatusView.getTooltipLines("TM1")
	assert(#lines == 3 and lines[1] == "Pociąg TM1:" and lines[2] == "  Rem: dojeżdża do stacji Warszawa Rembertów, od 10:01", lines[2])
	assert(#TrainStatusView.getTooltipLines("X9") == 0)
	for name, reason in pairs(TrainWaitReason) do
		assert(not TrainStatusView.getReasonText("X9", {reason = reason, entered = true}):find("^%?"), "no text for " .. name)
	end
end)

T.test("the statuses are colored: blue for the routes set, yellow for waiting for another train, red for a problem", function()
	_Obj = Objects()
	local C = TrainStatusView.COLORS
	assert(TrainStatusView.getColor("R1", status(TrainWaitReason.ROUTES_SET, true, 0)) == C.ROUTES_SET)
	assert(TrainStatusView.getColor("R1", status(TrainWaitReason.LETS_PASS, true, 0, "IC1")) == C.WAITS_FOR_TRAIN)
	assert(TrainStatusView.getColor("R1", status(TrainWaitReason.CANNOT_GO_ON, true, 0, "its way out cannot be found")) == C.PROBLEM)
	assert(TrainStatusView.getColor("R1", status(TrainWaitReason.DEPARTURE, true, 0)) == nil, "as the other text")
	-- A train waiting for a closed line may be stuck there.
	local blockade = _Obj:addBlockade("B", {})
	blockade:setQueue({{timetableID = "R1", direction = BlockadeDirection.FORWARD, ready = true, reason = LineWaitReason.CLOSED}})
	assert(TrainStatusView.getColor("R1", status(TrainWaitReason.LINE, true, 0, "B")) == C.PROBLEM)
	assert(TrainStatusView.getColor("R2", status(TrainWaitReason.LINE, true, 0, "B")) == C.WAITS_FOR_TRAIN)
	_Obj:setTrainStatus("R1", "Rem", status(TrainWaitReason.ROUTES_SET, true, 0))
	assert(TrainStatusView.getWindowLines()[1].color == C.ROUTES_SET)
end)

T.test("a line too long for the window is cut at a whole character, with an ellipsis", function()
	local UITrainList = require("UITrainList")
	-- Each byte takes 1 pixel: "ó" takes 2, and "…" takes 3.
	local font = {getWidth = function(_, text) return #text end}
	assert(select(2, UITrainList.fitText("Rembertów", font, 10)) == false, "it fits")
	local text, cut = UITrainList.fitText("Rembertów", font, 9)
	assert(cut and text == "Rember…", text)
	-- "ó" goes whole, not only its last byte.
	text = UITrainList.fitText("Rembertów, tor 4", font, 11)
	assert(text == "Rembert…", text)
end)

T.test("the window draws the cells of each line in their columns, in its color, and a header across it on the accent background", function()
	local UI = require("UI")
	local UITrainList = require("UITrainList")
	-- A font of 1 pixel a byte, also for the labels of the titles, which wrap their text.
	local font = {getWidth = function(_, text) return #text end, getHeight = function() return 10 end, getWrap = function(_, text) return #text, {text} end}
	require("Gspot").style.font = font
	local ui = UI()
	-- Columns of 2 and 3 tiles (20 pixels each), and the rest.
	local columns = {{title = "A", width = 2}, {title = "B"}, {title = "C", width = 3}}
	local spans = UITrainList.getColumnSpans(columns)
	assert(spans[1].x == 0 and spans[2].x == 2 and spans[3].x == spans[2].x + spans[2].width and spans[3].width == 3)
	assert(spans[1].width + spans[2].width + spans[3].width == 63, "the width of a line")
	local window = UITrainList(ui, "test", "Test", columns, function()
		return {
			{text = "Blokada B", header = true},
			{text = "R1: przebiegi ustawione", cells = {"R1", "przebiegi ustawione", "10:00"}, timetableID = "R1", color = TrainStatusView.COLORS.ROUTES_SET},
		}
	end)
	window:refresh()
	local header = ui.elements["test/list/1:"] --[[@as UITrainListEntry]]
	local train = ui.elements["test/list/2:R1"] --[[@as UITrainListEntry]]
	assert(header and train, "the entries")
	header.style.font, train.style.font = font, font
	T.printed = {}
	header:draw({x = 100, y = 0, w = 1260, h = 20})
	train:draw({x = 100, y = 20, w = 1260, h = 20})
	assert(#T.printed == 4 and T.printed[1].text == "Blokada B" and T.printed[1].x == 105, "the header across the line")
	assert(T.printed[2].text == "R1" and T.printed[2].x == 105, "the first column")
	assert(T.printed[3].text == "przebiegi ustawione" and T.printed[3].x == 100 + 40 + 5, tostring(T.printed[3].x))
	assert(T.printed[4].text == "10:00" and T.printed[4].x == 100 + (2 + spans[2].width) * 20 + 5, tostring(T.printed[4].x))
	local blue = TrainStatusView.COLORS.ROUTES_SET
	assert(T.printed[2].color[1] == blue[1] and T.printed[2].color[3] == blue[3], "blue")
	assert(header.headerColor == ui.accentColor and train.headerColor == nil and train.tip == nil, "nothing cut")
	-- A cell too long for its column is cut, and the whole text of the line is shown when hovering over it.
	train.cells = {"R1", "przebiegi ustawione", string.rep("10:00 ", 12)}
	train:draw({x = 100, y = 20, w = 1260, h = 20})
	assert(T.printed[7].text:find("…$") and train.tip == "R1: przebiegi ustawione", T.printed[7].text)
end)

T.test("a reason naming a station track tells the track of the station", function()
	_Obj = Objects()
	assert(TrainStatusView.getReasonText("R1", status(TrainWaitReason.TRACK_TAKEN, true, 0, "Warszawa Rembertów, tor 4")) == "czeka na tor 4 stacji Warszawa Rembertów, zajęty")
	assert(TrainStatusView.getReasonText("R1", status(TrainWaitReason.NO_ROUTE, true, 0, "Warszawa Rembertów, tor 4")) == "brak wolnej drogi na tor 4 stacji Warszawa Rembertów")
	assert(TrainStatusView.getReasonText("R1", status(TrainWaitReason.NO_ROUTE, true, 0, "Rem-Sul")) == "brak wolnej drogi do Rem-Sul", "an exit")
	assert(TrainStatusView.getReasonText("R1", status(TrainWaitReason.TRACK_TAKEN, true, 0, "Sulejówek")) == "czeka na Sulejówek, zajęty", "a station without a track")
end)

T.test("a train is marked at once for a problem, and for waiting for another train only after it has waited long, never otherwise", function()
	_Obj = Objects()
	local C = TrainStatusView.COLORS
	local wait = TrainStatusView.MARK_AFTER
	_Obj:setTrainStatus("R1", "Rem", status(TrainWaitReason.CANNOT_GO_ON, true, 0, "its way out cannot be found"))
	assert(TrainStatusView.getMarkColor("R1", Time.hm(10, 0)) == C.PROBLEM, "at once")
	_Obj:setTrainStatus("R2", "Rem", status(TrainWaitReason.LETS_PASS, true, 0, "IC1"))
	assert(TrainStatusView.getMarkColor("R2", Time.hm(10, 0) + wait - 1) == nil, "not long enough")
	assert(TrainStatusView.getMarkColor("R2", Time.hm(10, 0) + wait) == C.WAITS_FOR_TRAIN, "long enough")
	assert(TrainStatusView.getMarkColor("R2", nil) == nil, "the time not known")
	_Obj:setTrainStatus("R3", "Rem", status(TrainWaitReason.ROUTES_SET, true, 0))
	_Obj:setTrainStatus("R4", "Rem", status(TrainWaitReason.DEPARTURE, true, 0, nil, Time.hm(10, 1)))
	assert(TrainStatusView.getMarkColor("R3", Time.hm(12, 0)) == nil and TrainStatusView.getMarkColor("R4", Time.hm(12, 0)) == nil, "never")
end)

T.test("the tracks of a train marked are its tracks with its driver and its consist, red going before yellow, and their tiles get a frame", function()
	_Obj = Objects()
	local C = TrainStatusView.COLORS
	-- R1 (a problem): its locomotive LOK on T1, its car WAG on T2. R2 (waiting long): its locomotive on T2.
	for _, id in ipairs({"T1", "T2", "T3"}) do _Obj:addTrack(id) end
	_Obj:addVehicle("LOK"):setTimetable("R1")
	_Obj:addVehicle("WAG")
	_Obj:addVehicle("LOK2"):setTimetable("R2")
	_Obj:setTrainConsist("R1", {{id = "LOK", reversed = false}, {id = "WAG", reversed = false}})
	_Obj:assertGetTrack("T1"):incVehicle("LOK")
	_Obj:assertGetTrack("T2"):incVehicle("WAG")
	_Obj:assertGetTrack("T2"):incVehicle("LOK2")
	_Obj:setTrainStatus("R1", "ST", status(TrainWaitReason.CAB_PROBLEM, true, 0))
	_Obj:setTrainStatus("R2", "ST", status(TrainWaitReason.TRACK_TAKEN, true, 0, "Stacja, tor 2"))
	local tracks = TrainStatusView.findMarkedTracks(Time.hm(10, 30))
	assert(tracks.t1 == C.PROBLEM and tracks.t2 == C.PROBLEM and tracks.t3 == nil, "red on the track of both")
	-- The schematic ST with a tile of each track: the tiles of T1 and T2 get the frames once the marks have been found.
	local Schematic = require("Schematic")
	local station = Schematic("Stacja", "ST")
	station.w, station.h = 3, 1
	station:fill()
	for x, id in ipairs({"T1", "T2", "T3"}) do
		station:assertGetTile(x, 1).trackID = id
	end
	_Com = {time = Time.hm(10, 30)}
	TrainStatusView.updateMarks(1)
	station:drawFrameTrains()
	local frame = station:getTileFrameColor(station:assertGetTile(1, 1))
	assert(frame and frame.border == C.PROBLEM and station:getTileFrameColor(station:assertGetTile(3, 1)) == nil)
end)

T.test("a train of a circulation of the timetables of the project shows the timetable coming next, or that it is the last one", function()
	_Obj = Objects()
	local previous = _Project
	_Project = {getSchematics = function() return {} end, timetables = {timetables = {R2 = {start = "10:10"}, R3 = {start = "06:00+1"}},
		circulations = {{id = "C1", timetables = {"R1", "R2", "R3"}}}}}
	local circulation, next, start = TrainStatusView.getCirculation("R1")
	assert(circulation == "C1" and next == "R2" and start == "10:10")
	assert(TrainStatusView.getNextText("R2") == "R3 06:00+1" and TrainStatusView.getNextText("R3") == "koniec" and TrainStatusView.getNextText("X9") == "")
	_Obj:setTrainStatus("R1", "Rem", status(TrainWaitReason.ARRIVING, true, 0, "A"))
	local lines = TrainStatusView.getTooltipLines("R1")
	assert(lines[#lines] == "  obieg C1, dalej R2 o 10:10", tostring(lines[#lines]))
	assert(TrainStatusView.getWindowLines()[1].cells[7] == "R2 10:10")
	_Project = previous
end)

T.test("the file of the timetables is copied to the server when it has changed, and read again", function()
	local Project = require("Project")
	local project = Project()
	local dir = os.tmpname()
	os.remove(dir)
	local localPath, serverPath = dir .. "_local.json", dir .. "_server.json"
	project.getTimetablesPath = function() return localPath end
	project.getServerTimetablesPath = function() return serverPath end
	local previous = _Settings
	_Settings = {simPath = "/"}
	_Utils.saveFile(localPath, '{"version": 1, "timetables": {}, "circulations": [{"id": "C1", "timetables": []}]}')
	project:exportTimetables()
	assert(_Utils.loadFile(serverPath) == _Utils.loadFile(localPath) and project.timetables and project.timetables.circulations[1].id == "C1")
	os.remove(serverPath)
	project:exportTimetables()
	assert(_Utils.loadFile(serverPath) == nil, "not copied again while it is the same")
	_Utils.saveFile(localPath, '{"version": 1, "timetables": {}, "circulations": []}')
	project:exportTimetables()
	assert(_Utils.loadFile(serverPath) and #project.timetables.circulations == 0, "changed: copied")
	os.remove(localPath)
	os.remove(serverPath)
	_Settings = previous
end)

T.finish()
