-- The trains waiting to go onto the blockades, as the tooltips and the window of the lines show them (`LineQueueView`):
-- where each train stands, found by the vehicles on the tracks, and why it waits.
local T = dofile("tests/helper.lua")
local Objects = require("Objects")
local Time = require("lua.core.Time")
local BlockadeDirection = require("lua.core.Enums.BlockadeDirection")
local LineWaitReason = require("lua.core.Enums.LineWaitReason")
local Schematic = require("Schematic")
local LineQueueView = require("LineQueueView")

-- Station Mrozy: track 2 (Mrz_It2) on the first tile, and the switch track Mrz_Iz1 next to it, without a station.
local station = Schematic("Mrozy", "Mrz")
station.w, station.h = 2, 1
station:fill()
local trackTile = station:assertGetTile(1, 1)
trackTile.id, trackTile.trackID, trackTile.stationName, trackTile.stationTrack = "track-", "Mrz_It2", "Mrozy", "2"
local switchTile = station:assertGetTile(2, 1)
switchTile.id, switchTile.trackID = "track-", "Mrz_Iz1"
_Project = {getSchematics = function() return {station} end}

---Loads the objects: the blockade B, the tracks of Mrozy, and the train TM1, whose locomotive LOK has its driver and whose car WAG stands
---on the given track.
local function load(carTrack)
	_Obj = Objects()
	local blockade = _Obj:addBlockade("B", {})
	_Obj:addTrack("Mrz_It2")
	_Obj:addTrack("Mrz_Iz1")
	_Obj:addVehicle("LOK"):setTimetable("TM1")
	_Obj:addVehicle("WAG")
	_Obj:setTrainConsist("TM1", {{id = "LOK", reversed = false}, {id = "WAG", reversed = false}})
	_Obj:assertGetTrack("Mrz_Iz1"):incVehicle("LOK")
	_Obj:assertGetTrack(carTrack):incVehicle("WAG")
	return blockade
end

T.test("a train is shown on the station track it stands on, also if only its car is there, and on another track only without one", function()
	load("Mrz_It2")
	assert(LineQueueView.getLocationText("TM1") == "Mrozy, tor 2", LineQueueView.getLocationText("TM1"))
	local tile, schematic = LineQueueView.findTrain("TM1")
	assert(tile == trackTile and schematic == station)
	load("Mrz_Iz1")
	assert(LineQueueView.getLocationText("TM1") == "Mrz_Iz1", LineQueueView.getLocationText("TM1"))
	assert(LineQueueView.getLocationText("R9") == "?")
end)

T.test("each reason is told in Polish, with the train or the station it names", function()
	local entry = {timetableID = "TM1", direction = BlockadeDirection.FORWARD, ready = false, reason = LineWaitReason.NO_ROOM_AHEAD, by = "Rembertów"}
	assert(LineQueueView.getReasonText(entry) == "brak miejsca do czekania w stacji Rembertów")
	entry.reason, entry.by = LineWaitReason.TURN, "IC2"
	assert(LineQueueView.getReasonText(entry) == "czeka na swoją kolej, pierwszy jedzie IC2")
	entry.reason, entry.by = LineWaitReason.OTHER_WAY, nil
	assert(LineQueueView.getReasonText(entry) == "po szlaku jedzie pociąg z przeciwka")
	entry.reason = nil
	assert(LineQueueView.getReasonText(entry) == "nie jest gotowy do wjazdu")
	entry.ready = true
	assert(LineQueueView.getReasonText(entry) == "czeka na wjazd")
	for name, reason in pairs(LineWaitReason) do
		entry.reason = reason
		assert(not LineQueueView.getReasonText(entry):find("wjazd$"), "no text for " .. name)
	end
end)

T.test("the window lists the blockades with trains waiting, each train under its blockade, with its category, way, time and place", function()
	local blockade = load("Mrz_It2")
	assert(#LineQueueView.getWindowLines() == 1 and LineQueueView.getWindowLines()[1].timetableID == nil, "nobody waits")
	_Obj:addTimetable("TM1"):setHeader("TME", nil, nil)
	blockade:setClosed(true)
	blockade:setQueue({{timetableID = "TM1", direction = BlockadeDirection.BACKWARD, ready = true, since = Time.hm(9, 40), reason = LineWaitReason.CLOSED}})
	local lines = LineQueueView.getWindowLines()
	assert(#lines == 2 and lines[1].text == "Blokada B, kierunek P, tor zamknięty", lines[1].text)
	assert(lines[2].timetableID == "TM1" and lines[2].text == "    TM1 (TME) N, od 09:40, Mrozy, tor 2: tor szlakowy zamknięty", lines[2].text)
	assert(lines[1].header and not lines[2].header and table.concat(assert(lines[2].cells), "|") == "TM1|TME|N|09:40|Mrozy, tor 2|tor szlakowy zamknięty",
		table.concat(lines[2].cells or {}, "|"))
	assert(#LineQueueView.COLUMNS == #lines[2].cells, "a cell for each column")
end)

T.finish()
