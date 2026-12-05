-- Station timetable: row colors by stop state, actual times with delays, each element setting its own color.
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
_Obj = {getTimetablesForStation = function() return timetables end}
-- Track 2, where the trains stop, is at platform 1.
local station = Schematic("Mrozy", "Mrz")
station.w, station.h = 1, 1
station:fill()
local platformTile = station:assertGetTile(1, 1)
platformTile.id, platformTile.stationName, platformTile.stationTrack, platformTile.stationPlatform = "track-", "Mrozy", "2", "1"
station:drawTimetable()

local W, Y, G, O, GR, RED, CY = "1,1,1", "1,1,0", "0,1,0", "1,0.5,0", "0.6,0.6,0.6", "1,0.3,0.3", "0,1,1"
-- train -> {row color, arrival text, arrival color, departure text, departure color}
local expected = {
	A1 = {GR, "10:20", G, "10:21 (+13)", RED},
	B2 = {Y, "10:20 (-2)", CY, "10:21", Y},
	C3 = {W, "10:20", W, "10:21", W},
	D4 = {O, "10:20", O, "10:21", O},
	E5 = {Y, "10:19.5", G, "10:21", Y},
	F6 = {Y, "23:58 (+5)", RED, "10:21", Y},
}
local rows = {}
for _, p in ipairs(T.printed) do
	if p.y > 540 then
		rows[p.y] = rows[p.y] or {}
		rows[p.y][p.x] = p
	end
end
local function c(p) return table.concat(p.color, ",") end
for y, row in pairs(rows) do
	local id = row[200].text
	T.test("row " .. id, function()
		local e = assert(expected[id], "unexpected row")
		local got = {c(row[200]), row[700].text, c(row[700]), row[800].text, c(row[800])}
		for k = 1, 5 do assert(got[k] == e[k], string.format("field %d: expected %s, got %s", k, e[k], got[k])) end
		for _, x in ipairs({300, 500, 900, 930}) do assert(c(row[x]) == got[1], "column " .. x .. " not in the row color") end
		assert(row[900].text == "2" and row[930].text == "1", "track and platform: " .. tostring(row[900].text) .. " " .. tostring(row[930].text))
	end)
end
T.test("all rows drawn, no state column", function()
	local count = 0
	for _ in pairs(rows) do count = count + 1 end
	assert(count == 6, "rows: " .. count)
	for _, p in ipairs(T.printed) do assert(p.x ~= 980, "state column drawn") end
end)

T.finish()
