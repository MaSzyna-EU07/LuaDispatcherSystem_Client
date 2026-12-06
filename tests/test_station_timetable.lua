-- Station timetable: row colors by stop state, actual times with delays, each element setting its own color, a row for each stop.
local T = dofile("tests/helper.lua")
-- This file checks a private function directly (`Schematic:drawTimetable()`).
---@diagnostic disable: invisible
local Time = require("lua.core.Time")
local Timetable = require("lua.core.Timetable")
local Schematic = require("Schematic")

local function make(id, current, acts)
	local t = Timetable(id)
	t:setHeader("ROJ", nil, nil)
	t:setStop(1, {name = "Siedlce", departure = Time.hm(10, 0)})
	t:setStop(2, {name = "Mrozy", arrival = Time.hm(10, 20), departure = Time.hm(10, 21), track = "2"})
	t:setStop(3, {name = "Mińsk", arrival = Time.hm(10, 40)})
	for i, a in pairs(acts) do t:setStopProgress(i, a[1], a[2]) end
	t:setCurrentStation(current)
	return t
end
local halfMinute = make("E5", 2, {[1] = {nil, Time.hm(10, 0)}, [2] = {Time.hm(10, 20), nil}})
halfMinute.stations[2].arrival = Time.hms(10, 19, 30)
local afterMidnight = make("F6", 2, {[1] = {nil, Time.hm(10, 0)}, [2] = {Time.dhms(1, 0, 3, 0), nil}})
afterMidnight.stations[2].arrival = Time.dhms(0, 23, 58, 0)
local timetables = {
	make("A1", 3, {[1] = {nil, Time.hm(10, 0)}, [2] = {Time.hm(10, 20), Time.hm(10, 34)}}),
	make("B2", 2, {[1] = {nil, Time.hm(10, 0)}, [2] = {Time.hm(10, 18), nil}}),
	make("C3", 2, {[1] = {nil, Time.hm(10, 0)}}),
	make("D4", 3, {[1] = {nil, Time.hm(10, 0)}, [3] = {Time.hm(10, 45), nil}}),
	halfMinute,
	afterMidnight,
}
-- G7 goes through Mrozy twice: it has left it the first time, 2 minutes late, and stands at Mińsk before coming back.
local twice = Timetable("G7")
twice:setHeader("ROJ", nil, nil)
twice:setStop(1, {name = "Siedlce", departure = Time.hm(10, 0)})
twice:setStop(2, {name = "Mrozy", arrival = Time.hm(10, 50), departure = Time.hm(10, 51), track = "2"})
twice:setStop(3, {name = "Mińsk", arrival = Time.hm(11, 10), departure = Time.hm(11, 20)})
twice:setStop(4, {name = "Mrozy", arrival = Time.hm(11, 40), departure = Time.hm(11, 41), track = "2"})
twice:setStop(5, {name = "Siedlce", arrival = Time.hm(12, 0)})
twice:setStopProgress(1, nil, Time.hm(10, 0))
twice:setStopProgress(2, Time.hm(10, 50), Time.hm(10, 53))
twice:setStopProgress(3, Time.hm(11, 10), nil)
twice:setCurrentStation(3)
---@type StationStop[]
local stops = {}
for _, timetable in ipairs(timetables) do
	table.insert(stops, {timetable = timetable, index = 2})
end
table.insert(stops, {timetable = twice, index = 2})
table.insert(stops, {timetable = twice, index = 4})
_Obj = {getStationStops = function() return stops end}
-- Track 2, where the trains stop, is at platform 1.
local station = Schematic("Mrozy", "Mrz")
station.w, station.h = 1, 1
station:fill()
local platformTile = station:assertGetTile(1, 1)
platformTile.id, platformTile.stationName, platformTile.stationTrack, platformTile.stationPlatform = "track-", "Mrozy", "2", "1"
station:drawTimetable()

local W, Y, G, O, GR, RED, CY = "1,1,1", "1,1,0", "0,1,0", "1,0.5,0", "0.6,0.6,0.6", "1,0.3,0.3", "0,1,1"
-- Each row, from the top: {train, row color, arrival text, arrival color, departure text, departure color}
local expected = {
	{"A1", GR, "10:20", G, "10:21 (+13)", RED},
	{"B2", Y, "10:20 (-2)", CY, "10:21", Y},
	{"C3", W, "10:20", W, "10:21", W},
	{"D4", O, "10:20", O, "10:21", O},
	{"E5", Y, "10:19.5", G, "10:21", Y},
	{"F6", Y, "23:58 (+5)", RED, "10:21", Y},
	{"G7", GR, "10:50", G, "10:51 (+2)", RED},
	{"G7", W, "11:40", W, "11:41", W},
}
local rows = {}
for _, p in ipairs(T.printed) do
	if p.y > 540 then
		rows[p.y] = rows[p.y] or {}
		rows[p.y][p.x] = p
	end
end
local function c(p) return table.concat(p.color, ",") end
local ys = {}
for y in pairs(rows) do table.insert(ys, y) end
table.sort(ys)
for i, y in ipairs(ys) do
	local row = rows[y]
	T.test("row " .. i .. " (" .. row[200].text .. ")", function()
		local e = assert(expected[i], "unexpected row")
		local got = {row[200].text, c(row[200]), row[700].text, c(row[700]), row[800].text, c(row[800])}
		for k = 1, 6 do assert(got[k] == e[k], string.format("field %d: expected %s, got %s", k, e[k], got[k])) end
		for _, x in ipairs({300, 500, 900, 930}) do assert(c(row[x]) == got[2], "column " .. x .. " not in the row color") end
		assert(row[900].text == "2" and row[930].text == "1", "track and platform: " .. tostring(row[900].text) .. " " .. tostring(row[930].text))
	end)
end
T.test("all rows drawn, no state column", function()
	local count = 0
	for _ in pairs(rows) do count = count + 1 end
	assert(count == #expected, "rows: " .. count)
	for _, p in ipairs(T.printed) do assert(p.x ~= 980, "state column drawn") end
end)

T.finish()
