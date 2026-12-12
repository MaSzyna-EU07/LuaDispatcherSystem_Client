-- The way of the train of a timetable through the map in the editor of the timetables (`TimetableEditor.getWayProblems()`), found as the server
-- finds it (`TrainWays`): what keeps the train from its final station, or from a station of its timetable.
local T = dofile("tests/helper.lua")
local Project = require("Project")
local TimetableEditor = require("TimetableEditor")

---Returns a schematic of one row of tiles from the west: an exit, the given tiles, and an exit, and the given tiles below that row.
---@param shortcut string The shortcut.
---@param west table The western exit.
---@param middle table[] The tiles between.
---@param east table The eastern exit.
---@param below table<integer, table>? The tiles of the second row, by their columns.
local function row(shortcut, west, middle, east, below)
	local tiles = {["1,1"] = west}
	for i, tile in ipairs(middle) do
		tiles[(i + 1) .. ",1"] = tile
	end
	tiles[(#middle + 2) .. ",1"] = east
	for x, tile in pairs(below or {}) do
		tiles[x .. ",2"] = tile
	end
	return {name = shortcut, shortcut = shortcut, w = #middle + 2, h = below and 2 or 1, tiles = tiles}
end

---Returns a project: the station A with its exit semaphore and the target of the routes out of it, the line AB and the station B with its entrance semaphore, in a row, with the track 2 of B
---on no way, and the station X, on a schematic of its own which no way leads to. The track 1 of B is a target of the train routes
---unless `noTarget` is set, so that no track of B can be reached then. If `reversible` is set, a train can go back from the track 1 of B
---to the line: from a semaphore towards it, to the target of the routes in front of the entrance semaphore, and from the line to the track 1 of A.
---@param noTarget boolean?
---@param reversible boolean?
---@return Project
local function project(noTarget, reversible)
	local b = {
		{id = "semaphore3", trackID = "B0", semaphoreID = "S_B", semaphoreAllowTrain = true},
		{id = "track-", trackID = "B1", stationName = "B", stationTrack = "1", trainTarget = not noTarget},
	}
	if reversible then
		table.insert(b, 1, {id = "track-", trackID = "B0", trainTarget = true})
		table.insert(b, 3, {id = "semaphore7", trackID = "B1", semaphoreID = "S_B2", semaphoreAllowTrain = true})
	end
	local a = {
		{id = "track-", trackID = "A1", stationName = "A", stationTrack = "1", trainTarget = reversible},
		{id = "semaphore3", trackID = "A1", semaphoreID = "S_A", semaphoreAllowTrain = true},
		{id = "track-", trackID = "A2", trainTarget = true},
	}
	if reversible then
		table.insert(a, 3, {id = "semaphore7", trackID = "A2", semaphoreID = "S_A2", semaphoreAllowTrain = true})
	end
	local p = Project()
	p:deserialize({version = 6, stationIndex = {"A", "AB", "B", "X"}, stations = {
		A = row("A", {id = "track-", trackID = "A0"}, a, {id = "arrow3", trackID = "A2", warpID = "E", warp = "AB", warpTargetID = "W"}),
		AB = row("AB", {id = "arrow7", trackID = "L1", warpID = "W", warp = "A", warpTargetID = "E"}, {{id = "track-", trackID = "L1"}},
			{id = "arrow3", trackID = "L1", warpID = "E", warp = "B", warpTargetID = "W"}),
		B = row("B", {id = "arrow7", trackID = "B0", warpID = "W", warp = "AB", warpTargetID = "E"}, b,
			{id = "track-", trackID = "B2"}, {[3] = {id = "track-", trackID = "B9", stationName = "B", stationTrack = "2"}}),
		X = row("X", {id = "track-", trackID = "X0"}, {{id = "track-", trackID = "X1", stationName = "X", stationTrack = "1"}}, {id = "track-", trackID = "X2"}),
	}})
	_Project = p
	p:index()
	return p
end

---Returns the texts of the problems of the way of a timetable of the given stations, each `{name, track, stopTime}`, in Polish, joined.
---@param stations {[1]: string, [2]: string?, [3]: integer?}[]
---@return string
local function check(stations)
	local data = {start = "10:00", stations = {}}
	for i, station in ipairs(stations) do
		data.stations[i] = {name = station[1], track = station[2], stopTime = station[3], travelTime = i > 1 and 5 or 0}
	end
	local texts = {}
	for i, problem in ipairs(TimetableEditor.getWayProblems("R1", data)) do
		texts[i] = problem:render("pl")
	end
	return table.concat(texts, " | ")
end

T.test("a timetable whose way leads from its first station to the track of its final one has no problem", function()
	project()
	assert(check({{"A", "1"}, {"B", "1"}}) == "", check({{"A", "1"}, {"B", "1"}}))
	assert(check({{"A", "1"}, {"Q"}, {"B", "1"}}) == "", "a station which is not on the map is not checked")
	assert(check({{"A", "1"}}) == "", "one station")
end)

T.test("no way to the final station is told", function()
	project()
	assert(check({{"A", "1"}, {"X", "1"}}) == "Rozkład R1: nie ma drogi z A do X", check({{"A", "1"}, {"X", "1"}}))
end)

T.test("a track of the final station which cannot be reached is told, with the track the train goes to, or that no track can be reached", function()
	project()
	assert(check({{"A", "1"}, {"B", "2"}}) == "Rozkład R1: tor 2 stacji B jest nieosiągalny, pociąg pojedzie na tor 1", check({{"A", "1"}, {"B", "2"}}))
	project(true)
	assert(check({{"A", "1"}, {"B", "1"}}) == "Rozkład R1: żaden tor stacji B nie jest osiągalny", check({{"A", "1"}, {"B", "1"}}))
end)

T.test("a station the way cannot lead through is told, as the train leaves it out", function()
	project()
	assert(check({{"A", "1"}, {"X", "1"}, {"B", "1"}}) == "Rozkład R1: nie ma drogi przez stację X, pociąg ją ominie", check({{"A", "1"}, {"X", "1"}, {"B", "1"}}))
	-- No route leads from B back to the line, so the train cannot go back to A from there.
	assert(check({{"A", "1"}, {"B", "1", 3}, {"A", "1"}}) == "Rozkład R1: nie ma drogi przez stację B, pociąg ją ominie", check({{"A", "1"}, {"B", "1", 3}, {"A", "1"}}))
end)

T.test("the train goes back from a station of its timetable, which is told if it does not stop there", function()
	project(false, true)
	assert(check({{"A", "1"}, {"B", "1", 3}, {"A", "1"}}) == "", check({{"A", "1"}, {"B", "1", 3}, {"A", "1"}}))
	assert(check({{"A", "1"}, {"B", "1"}, {"A", "1"}}) == "Rozkład R1: pociąg zmieni kierunek jazdy na stacji B, choć nie ma na niej postoju", check({{"A", "1"}, {"B", "1"}, {"A", "1"}}))
end)

T.test("the problems of the way are told among the problems of a timetable, with the index of the map", function()
	project()
	local data = {start = "10:00", stations = {{name = "A", track = "1", travelTime = 0}, {name = "X", track = "1", travelTime = 5}}}
	local problems = TimetableEditor.checkTimetable("R1", data, nil, _MapIndex)
	assert(#problems == 1 and problems[1]:render("pl") == "Rozkład R1: nie ma drogi z A do X", tostring(problems[1]))
	assert(#TimetableEditor.checkTimetable("R1", data, nil, nil) == 0, "not without the index")
end)

T.finish()
