local TimetableFile = require("lua.core.TimetableFile")
local TrainGroups = require("lua.core.TrainGroups")
local Timetable = require("lua.core.Timetable")
local Time = require("lua.core.Time")
local TrainWays = require("lua.core.TrainWays")
local json = require("lua.core.json")
local Message = require("lua.core.Message")
local Trainset = require("lua.core.Trainset")

---What the editor of the timetables of the project does with the data of the file of the timetables (see `Project.timetables`), without the window
---(see `UITimetableEditor`): the lines of its tables, and the changes of the timetables and their stations. The checks and the times are the ones
---of the server (see `TimetableFile`), so that the editor shows what the server does.
local TimetableEditor = {}

---The columns of the list of the timetables.
---@type GuiTableColumn[]
TimetableEditor.TIMETABLE_COLUMNS = {
	{title = "Numer", width = 7},
	{title = "Kat.", width = 3},
	{title = "Start", width = 4},
	{title = "Trasa"},
	{title = "Obieg", width = 5},
}

---The columns of the table of the stations of a timetable: the field of the station each one edits, or none for the times found,
---and their widths in tiles.
---@type {title: string, width: integer, field: string?, number: boolean?, tip: string?}[]
TimetableEditor.STATION_COLUMNS = {
	{title = "Stacja", width = 11, field = "name"},
	{title = "Tor", width = 3, field = "track", tip = "Tor stacji, na który pociąg wjeżdża."},
	{title = "Jazda", width = 3, field = "travelTime", number = true, tip = "Czas jazdy z poprzedniej stacji, w minutach."},
	{title = "Post.", width = 3, field = "stopTime", number = true, tip = "Czas postoju, w minutach. Jeżeli pusty, pociąg nie zatrzymuje się na tej stacji."},
	{title = "Man.", width = 4, field = "shunting", tip = "Manewry własną lokomotywą na postoju, po kolei, rozdzielone średnikami:\n„o3 Rem_It10” - odstaw 3 wagony najbliższe lokomotywy na tor Rem_It10,\n„o3 Rem_It10 +” - i sprzęgnij je z wagonami, które tam stoją,\n„z Rem_It12” - zabierz wszystkie wagony z toru Rem_It12,\n„z2 Rem_It12” - zabierz 2 wagony z toru Rem_It12,\n„p2” - zostaw 2 ostatnie wagony pociągu na jego torze,\n„p” - zostaw wszystkie wagony, lokomotywa jedzie dalej sama.\nLokomotywa zostaje na czele pociągu, a zabrane wagony są między nią a resztą pociągu."},
	{title = "V", width = 3, field = "speed", number = true, tip = "Prędkość na odcinku od poprzedniej stacji, w km/h."},
	{title = "Tory", width = 2, field = "tracks", number = true, tip = "Liczba torów szlaku od tej stacji."},
	{title = "km", width = 3, field = "km", number = true, tip = "Kilometr stacji."},
	{title = "Przyj.", width = 3},
	{title = "Odj.", width = 3},
}

---Returns the data of the file of the timetables of the given project, created empty if the project has none yet.
---@param project Project The project.
---@return table
function TimetableEditor.getFile(project)
	local file = project.timetables or {version = 1, timetables = {}, circulations = {}}
	project.timetables = file
	file.timetables = _Utils.asTable(file.timetables)
	file.circulations = _Utils.asTable(file.circulations)
	return file
end

---Returns the stations of the given project with their tracks: the stations of the tiles of its schematics, and the ones behind its ends
---of the scenery, without tracks, as a timetable may go on to them (see `Tile.sceneryEndStations`).
---@param project Project The project.
---@return table<string, table<string, true>>
function TimetableEditor.getStations(project)
	local stations = {}
	for i, entry in ipairs(project:getSchematics()) do
		local schematic = project:getSchematic(entry.shortcut)
		if schematic then
			schematic:forEachTile(function(tile)
				if tile.stationName then
					stations[tile.stationName] = stations[tile.stationName] or {}
					if tile.stationTrack then
						stations[tile.stationName][tostring(tile.stationTrack)] = true
					end
				end
				-- A list of names, also when the project has it as a text, see `Tile.readStationList()`.
				if tile.sceneryEndStations then
					for j, name in ipairs(tile.sceneryEndStations) do
						stations[name] = stations[name] or {}
					end
				end
			end)
		end
	end
	return stations
end

---Returns what is wrong with the given timetable of the file, see `TimetableFile.checkTimetable()`. Only the stations between the first and the last
---station of the project in the timetable are checked, as a timetable may start and end beyond the scenery, at stations which the project
---does not know; a station of the project with no tracks, e.g. behind an end of the scenery, is not checked for its track. No station is checked
---if the project has none, e.g. while its schematics are being drawn. With the index of the map, a station of the map which the train passes
---between two stops of the timetable, but which the timetable does not have, is told too (see `TimetableFile.findMissingStations()`), and so is
---what is wrong with the way of the train through the map (see `TimetableEditor.getWayProblems()`).
---@param number string The number of the timetable.
---@param data table The timetable data.
---@param stations table<string, table<string, true>>? The stations of the project, see `TimetableEditor.getStations()`.
---@param mapIndex MapIndex? The index of the map of the project, see `Project:index()`. The way of the train is found with `_MapIndex`,
---as the shared code finds it (see `TrainWays`), which is that index in the client.
---@return Message[]
function TimetableEditor.checkTimetable(number, data, stations, mapIndex)
	local known = nil
	if stations and next(stations) then
		local list = _Utils.asTable(data.stations)
		local first, last = nil, nil
		for i, station in ipairs(list) do
			if station.name and stations[station.name] then
				first, last = first or i, i
			end
		end
		local beyond = {}
		for i, station in ipairs(list) do
			if station.name and (not first or i < first or i > last) then
				beyond[station.name] = true
			end
		end
		local anyTrack = setmetatable({}, {__index = function() return true end})
		known = setmetatable({}, {__index = function(_, name)
			local tracks = stations[name]
			if (not tracks and beyond[name]) or (tracks and not next(tracks)) then
				return anyTrack
			end
			return tracks
		end})
	end
	local problems = TimetableFile.checkTimetable(number, data, known)
	if mapIndex then
		_Utils.tableAddInplace(problems, TimetableFile.findMissingStations(number, data, mapIndex))
		_Utils.tableAddInplace(problems, TimetableEditor.getWayProblems(number, data))
	end
	return problems
end

---Returns the given timetable of the file as a `Timetable`, with what the way of the train depends on: its category, its stations,
---their tracks and the speeds (see `TrainWays`), its times starting at midnight.
---@param number string The number of the timetable.
---@param data table The timetable data.
---@return Timetable
local function toTimetable(number, data)
	local timetable = Timetable(number)
	timetable:setHeader(data.category, data.name, data.line)
	-- The times tell where the train stops, which is where it may change its direction (see `MapWaypoint.stops`).
	for i, entry in ipairs(TimetableFile.getEntries(data, Time.hm(0, 0))) do
		timetable:setStop(i, entry)
	end
	return timetable
end

---Returns the stations of the given timetable where its train changes its direction (see `TrainWays.getReversalStops()`), as their indices, or none
---if the map or a station is not known.
---@param number string The number of the timetable.
---@param data table? The timetable data.
---@return table<integer, true>
function TimetableEditor.getReversals(number, data)
	if not _MapIndex or not data then
		return {}
	end
	for i, station in ipairs(_Utils.asTable(data.stations)) do
		if type(station) ~= "table" or not station.name or station.name == "" then
			return {}
		end
	end
	return TrainWays.getReversalStops(toTimetable(number, data))
end

---Returns the tile of the given station of a timetable on the given schematic which a train standing there starts from: its track
---from the timetable, or the first track of the station by its name, or `nil` if the station has no track there, e.g. a halt.
---@param schematic Schematic The schematic of the station.
---@param entry TimetableEntry The station of the timetable.
---@return Tile?
local function getStartTile(schematic, entry)
	local tile = schematic.index:getStationTile(entry.name, entry.track)
	if tile then
		return tile
	end
	local first = schematic.index:getStationTracks(entry.name)[1]
	return first and first.tile
end

---Returns what is wrong with the way of the given timetable through the map, as the server finds it (see `TrainWays.getMapPath()`): from the track
---of the first station of the timetable on the map, through its other stations on the map in their order, to its final station, or to the end
---of the scenery it leaves through. The server leads the train along that way, so the problems are: no way at all, a station the way cannot
---lead through, which the train leaves out, a direction change at a station where the train does not stop, which it makes only as it cannot
---go on otherwise, and the track of the final station which cannot be reached.
---The client does not know the consists, so the train is taken for one which is not electric (see `ObjectsBase:isTrainElectric()`).
---@param number string The number of the timetable.
---@param data table The timetable data.
---@return Message[]
function TimetableEditor.getWayProblems(number, data)
	local timetable = toTimetable(number, data)
	local stations = timetable.stations
	local first, schematic = nil, nil
	for i, entry in ipairs(stations) do
		if not entry.name or entry.name == "" then
			-- Told as a problem of the file.
			return {}
		end
		local stationSchematic = not first and _MapIndex:getSchematicForStation(entry.name)
		if stationSchematic then
			first, schematic = i, stationSchematic
		end
	end
	local target = first and TrainWays.getTarget(timetable)
	if not first or not schematic or not target then
		return {}
	end
	local entry, final = stations[first], stations[#stations]
	local tile = getStartTile(schematic, entry)
	-- The train stops at its first station, so it may change its direction there.
	local start = tile and {tile = tile, canReverse = true} or nil
	local path, reached, preferred, skipped = TrainWays.getMapPath(timetable, schematic, nil, start)
	if not path then
		return {Message("timetables.noWay", {train = number, from = entry.name, to = final.name})}
	end
	local problems = {}
	for i, waypoint in ipairs(skipped) do
		table.insert(problems, Message("timetables.stationSkipped", {train = number, station = table.concat(waypoint.names, ", ")}))
	end
	for i, node in ipairs(path) do
		local waypoint = node.waypoint
		if node.reverses and node.exitIn and waypoint and not waypoint.stops then
			table.insert(problems, Message("timetables.reversalWithoutStop", {train = number, station = waypoint.names[#waypoint.names]}))
		end
	end
	if preferred and reached and reached ~= preferred then
		table.insert(problems, Message("timetables.finalTrackOther", {train = number, station = final.name, track = final.track, other = reached.stationTrack}))
	elseif not reached and not target.exits and #TrainWays.getFinalTileCandidates(timetable, target.schematic) > 0 then
		table.insert(problems, Message("timetables.finalTrackNone", {train = number, station = final.name}))
	end
	return problems
end

---Returns the stations suggested for the name of the given station of a timetable: the stops which may come after the station before it
---(see `MapIndex:getNextStops()`), nearest first, starting with the given text, all of them for no text; or, if none of them starts with
---the text, or the station before it is not on the map, the stations of the project starting with it (see `TimetableEditor.findStations()`).
---@param stations table<string, table<string, true>> The stations of the project.
---@param mapIndex MapIndex? The index of the map of the project, see `Project:index()`.
---@param list table[] The stations of the timetable.
---@param index integer The station whose name is suggested.
---@param text string The text of its field.
---@return string[]
function TimetableEditor.suggestStations(stations, mapIndex, list, index, text)
	local previous = list[index - 1] and list[index - 1].name
	local before = list[index - 2] and list[index - 2].name
	local found = {}
	local lower = text:lower()
	if mapIndex then
		for i, stop in ipairs(mapIndex:getNextStops(previous, before)) do
			if stop.name:lower():sub(1, #lower) == lower then
				table.insert(found, stop.name)
			end
		end
	end
	if #found > 0 then
		return found
	end
	return TimetableEditor.findStations(stations, text)
end

---Returns the circulations which have the given timetable, in the order of the file: one of the whole train, or one of its locomotive and the ones
---of its groups of cars (see `TimetableFile.PARTS`), or more if the file is wrong.
---@param file table The data of the file.
---@param number string The number of the timetable.
---@return table[]
function TimetableEditor.getCirculations(file, number)
	local found = {}
	for i, circulation in ipairs(file.circulations) do
		for j, other in ipairs(_Utils.asTable(circulation.timetables)) do
			if other == number then
				table.insert(found, circulation)
				break
			end
		end
	end
	return found
end

---The columns of the table of the circulations of a timetable, see `TimetableEditor.getTrainLines()`.
---@type GuiTableColumn[]
TimetableEditor.TRAIN_COLUMNS = {
	{title = "Obieg", width = 11, sortable = false},
	{title = "Trasa", sortable = false},
}

---Returns what is known of the map for the trains of the given file as it is now, see `TrainGroups.find()`.
---@param file table The data of the file.
---@return TrainGroupsMap
function TimetableEditor.getTrainMap(file)
	local found = {}
	---Returns the reversals of the given timetable data, found once under the given key.
	local function find(key, data)
		found[key] = found[key] or TimetableEditor.getReversals(key, data)
		return found[key]
	end
	return {
		getStationForTrack = _MapIndex and function(trackID) return _MapIndex:getStationForTrack(trackID) end or nil,
		getReversals = function(number) return find(number, file.timetables[number]) end,
		turnsBetween = function(previous, leave, number, join)
			-- As one timetable, which goes on where the cars change the train.
			local stations = {}
			for i, station in ipairs(_Utils.asTable(_Utils.asTable(file.timetables[previous]).stations)) do
				stations[i] = i <= leave and station or nil
			end
			for i, station in ipairs(_Utils.asTable(_Utils.asTable(file.timetables[number]).stations)) do
				if i > join then
					table.insert(stations, station)
				end
			end
			return find(previous .. " " .. number, {start = "00:00", stations = stations})[leave] == true
		end,
	}
end

---Returns the way of the given circulation in the train of the given timetable: the stations it is in the train between, and in parentheses
---the ones it starts and ends at with its other timetables, e.g. `Katowice - Warszawa Wschodnia (- Tłuszcz)`.
---@param file table The data of the file.
---@param number string The number of the timetable.
---@param group TrainGroup The place of the circulation in the train.
---@param map TrainGroupsMap What is known of the map.
---@return string
local function describeWay(file, number, group, map)
	local stations = _Utils.asTable(_Utils.asTable(file.timetables[number]).stations)
	local first, last = TrainGroups.getEnds(file, group.circulation, map)
	return string.format("%s%s - %s%s",
		group.previous and string.format("(%s -) ", tostring(first or "?")) or "",
		tostring(_Utils.asTable(stations[group.from]).name or "?"), tostring(_Utils.asTable(stations[group.to]).name or "?"),
		group.next and string.format(" (- %s)", tostring(last or "?")) or "")
end

---Returns the lines of the table of the circulations the train of the given timetable is made of (see `TrainGroups.find()`): the locomotive or
---the whole train, then the groups of cars in their order from it, each with its way (see `describeWay()`). The disabled circulations come last,
---in gray, and the ones of a timetable which another one has already, in red.
---@param file table The data of the file.
---@param number string The number of the timetable.
---@return {id: string, cells: string[], tip: string, color: number[]?}[]
function TimetableEditor.getTrainLines(file, number)
	local map = TimetableEditor.getTrainMap(file)
	local leader, groups = TrainGroups.find(file, number, map)
	local stations = _Utils.asTable(_Utils.asTable(file.timetables[number]).stations)
	local function name(index)
		return tostring(_Utils.asTable(stations[index]).name or "?")
	end
	local lines, seen = {}, {}
	local function add(group, note, color)
		local circulation = group.circulation
		local id, part = tostring(circulation.id), TimetableFile.getPart(circulation)
		local joins, leaves = group.from > 1, group.to < #stations
		local tips = {id, "Rozkłady: " .. table.concat(_Utils.asTable(circulation.timetables), " → ")}
		if note then
			table.insert(tips, 2, note)
		end
		if group.previous then
			table.insert(tips, string.format("Przyjeżdża rozkładem %s%s", group.previous, joins and " i jest dołączany na stacji " .. name(group.from) or ""))
		elseif joins then
			table.insert(tips, "Czeka na stacji " .. name(group.from) .. " i tam jest dołączany")
		end
		if group.next then
			table.insert(tips, string.format("Jedzie dalej rozkładem %s%s", group.next, leaves and ", odłączany na stacji " .. name(group.to) or ""))
		end
		table.insert(lines, {id = id, tip = table.concat(tips, "\n"), color = color, cells = {
			part and (id .. " " .. TimetableEditor.PART_NAMES[part]) or id,
			describeWay(file, number, group, map),
		}})
		seen[circulation] = true
	end
	for i, group in ipairs(_Utils.tableAdd({leader}, groups)) do
		add(group)
	end
	for i, circulation in ipairs(TimetableEditor.getCirculations(file, number)) do
		local group = not seen[circulation] and TrainGroups.findOne(file, number, circulation, map)
		if group and TimetableFile.isDisabled(circulation) then
			add(group, "Obieg jest wyłączony.", TimetableEditor.DISABLED_COLOR)
		elseif group then
			add(group, "Rozkład jest już w innym obiegu całego pociągu albo lokomotywy.", {1, 0.4, 0.4})
		end
	end
	return lines
end

---Returns how the given circulation of cars changes places with the next group in the train of the given timetable, or `nil` and why it cannot,
---see `TrainGroups.planMove()`.
---@param file table The data of the file.
---@param number string The number of the timetable.
---@param id string? The ID of the circulation, if one is selected.
---@param step -1|1 -1 towards the locomotive, 1 away from it.
---@return TrainGroupsMove? move
---@return string? reason
function TimetableEditor.planGroupMove(file, number, id, step)
	local circulation = TimetableEditor.findCirculation(file, id)
	if not circulation then
		return nil, "Zaznacz grupę wagonów."
	elseif TimetableFile.getPart(circulation) ~= "cars" then
		return nil, "Zmienić można tylko kolejność grup wagonów."
	end
	local move, reason = TrainGroups.planMove(file, number, circulation, step, TimetableEditor.getTrainMap(file))
	if not move then
		return nil, reason and "Kolejności nie można zmienić: " .. Message.toText(reason, "pl") .. "." or "Z tej strony nie ma innej grupy."
	end
	return move, nil
end

---Returns the timetables which give the order of their groups (`"groupOrder"`, see `TimetableFile`) with the given circulation, each with that order
---once the circulation has the given new ID.
---@param file table The data of the file.
---@param id string The ID of the circulation.
---@param newID string The new ID.
---@return {timetable: table, order: string[]}[]
function TimetableEditor.renameInGroupOrders(file, id, newID)
	local changes = {}
	for i, number in ipairs(_Utils.tableGetSortedKeys(_Utils.asTable(file.timetables))) do
		local timetable = _Utils.asTable(file.timetables[number])
		local order, found = {}, false
		for j, other in ipairs(_Utils.asTable(timetable.groupOrder)) do
			order[j] = other == id and newID or other
			found = found or other == id
		end
		if found then
			table.insert(changes, {timetable = timetable, order = order})
		end
	end
	return changes
end

---Returns the lines asking whether to remove the given timetable: which circulations it is removed from too, if any.
---@param file table The data of the file.
---@param number string The number of the timetable.
---@return string[]
function TimetableEditor.getRemovalLines(file, number)
	local lines = {string.format("Usunąć rozkład %s?", number)}
	local ids = {}
	for i, circulation in ipairs(TimetableEditor.getCirculations(file, number)) do
		ids[i] = tostring(circulation.id)
	end
	if #ids > 0 then
		table.insert(lines, string.format("Zostanie usunięty także z %s: %s.", #ids == 1 and "obiegu" or "obiegów", table.concat(ids, ", ")))
	end
	return lines
end

---Returns the part of the trains a new circulation of the given timetable is of, so that the timetable may be in it too (see `TimetableFile.canShare()`):
---the whole train (`nil`) for a timetable of no circulation, the locomotive for one of cars only, and cars, of another group, for one
---with a locomotive. Returns `false` and why if there is no such part: the timetable is in a circulation of the whole train.
---@param file table The data of the file.
---@param number string The number of the timetable.
---@return "locomotive"|"cars"|false|nil, string?
function TimetableEditor.getNewCirculationPart(file, number)
	local used = {}
	for i, circulation in ipairs(TimetableEditor.getCirculations(file, number)) do
		local part = TimetableFile.getPart(circulation)
		if not part then
			return false, string.format("Rozkład %s jest już w obiegu %s całego pociągu. Zmień go na obieg lokomotywy (Lokom.) albo wagonów (Wagony),\nby dodać drugi obieg.", number, tostring(circulation.id))
		end
		used[part] = circulation
	end
	if used.locomotive then
		return "cars"
	elseif used.cars then
		return "locomotive"
	end
	return nil
end

---Returns the circulation which has the given timetable, or `nil` if there is none.
---@param file table The data of the file.
---@param number string The number of the timetable.
---@return table?
function TimetableEditor.getCirculation(file, number)
	for i, circulation in ipairs(file.circulations) do
		for j, other in ipairs(_Utils.asTable(circulation.timetables)) do
			if other == number then
				return circulation
			end
		end
	end
	return nil
end

---Returns the lines of the list of the timetables of the given file, by their numbers, see `TIMETABLE_COLUMNS`: in red the ones with a problem,
---and with the whole text made of the cells given, separated by `|`.
---@param file table The data of the file.
---@param stations table<string, table<string, true>>? The stations of the project.
---@param mapIndex MapIndex? The index of the map of the project, see `Project:index()`.
---@return UITrainListLine[]
function TimetableEditor.getTimetableLines(file, stations, mapIndex)
	local lines = {}
	for i, number in ipairs(_Utils.tableGetSortedKeys(file.timetables)) do
		local data = file.timetables[number]
		local list = _Utils.asTable(data.stations)
		local route = #list > 0 and string.format("%s - %s", tostring(list[1].name or "?"), tostring(list[#list].name or "?")) or ""
		local ids = {}
		for j, circulation in ipairs(TimetableEditor.getCirculations(file, number)) do
			table.insert(ids, tostring(circulation.id))
		end
		local cells = {number, tostring(data.category or ""), TimetableFile.formatStart(data.start), route, table.concat(ids, ", ")}
		local problem = #TimetableEditor.checkTimetable(number, data, stations, mapIndex) > 0
		-- The whole text, shown when a cell is cut: the cells given, apart.
		local given = {}
		for j, cell in ipairs(cells) do
			if cell ~= "" then
				table.insert(given, cell)
			end
		end
		table.insert(lines, {text = table.concat(given, " | "), cells = cells, timetableID = number, color = problem and {1, 0.4, 0.4} or nil})
	end
	return lines
end

---The digits in superscript, by their values.
local SUPERSCRIPT_DIGITS = {[0] = "⁰", "¹", "²", "³", "⁴", "⁵", "⁶", "⁷", "⁸", "⁹"}

---Returns the given time as it is shown in a timetable: `"10:09"`, and the part of a minute in tenths, that is in multiples of 6 seconds,
---rounded down, in superscript, e.g. `"10:09⁵"` for 10:09:30, or `"10:09"` for less than 6 seconds.
---@param time Time The time.
---@return string
function TimetableEditor.formatStationTime(time)
	-- Against the errors of the fractions of the minutes, e.g. 0.1 * 60 seconds.
	local tenths = math.floor(time.s / 6 + 1e-6)
	return time:str() .. (tenths > 0 and SUPERSCRIPT_DIGITS[math.min(tenths, 9)] or "")
end

---Returns the arrival and the departure at each station of the given timetable as texts, e.g. `"10:09"` or `"10:09⁵"` (see
---`TimetableEditor.formatStationTime()`), or empty texts where there are none, or where the start is not valid.
---@param data table The timetable data.
---@return {arrival: string, departure: string}[]
function TimetableEditor.getStationTimes(data)
	local start = TimetableFile.parseStart(data.start)
	local times = start and TimetableFile.getStationTimes(data, start) or {}
	local texts = {}
	for i, station in ipairs(_Utils.asTable(data.stations)) do
		local time = times[i] or {}
		texts[i] = {arrival = time.arrival and TimetableEditor.formatStationTime(time.arrival) or "",
			departure = time.departure and TimetableEditor.formatStationTime(time.departure) or ""}
	end
	return texts
end

---Returns the text of the given field of a station or a timetable, as it is shown in its input box: empty for a field which is not given,
---and the start written the same way each time (see `TimetableFile.formatStart()`).
---@param value any The value of the field.
---@param field string? The field.
---@return string
function TimetableEditor.getFieldText(value, field)
	if value == nil then
		return ""
	elseif field == "start" then
		return TimetableFile.formatStart(value)
	elseif field == "shunting" and type(value) == "table" then
		return TimetableEditor.formatShunting(value)
	end
	return tostring(value)
end

---Returns the text of the given shunting of a train with its own locomotive at a station, as its input box shows it (see `STATION_COLUMNS`):
---its actions separated by semicolons, e.g. `"o3 Rem_It10 +; z2 Rem_It12; p1"`, or its JSON if any action cannot be written so, so that it is
---not lost (see `TimetableEditor.parseShunting()`).
---@param actions table The actions.
---@return string
function TimetableEditor.formatShunting(actions)
	local texts = {}
	for i, action in ipairs(actions) do
		if TimetableFile.checkShuntingAction(action) then
			return json.encode(actions)
		elseif action.leave then
			table.insert(texts, action.leave == true and "p" or string.format("p%d", action.leave))
		elseif action.drop then
			table.insert(texts, string.format("o%d %s%s", action.drop, action.to, action.couple and " +" or ""))
		else
			table.insert(texts, string.format("z%s %s", action.count and tostring(action.count) or "", action.pickup))
		end
	end
	if #texts == 0 then
		return json.encode(actions)
	end
	return table.concat(texts, "; ")
end

---Returns the actions of the shunting of a train with its own locomotive at a station from the given text of its input box, see
---`TimetableEditor.formatShunting()`: `o<count> <track>` drops the cars, and `+` after it couples them to the ones standing there,
---`z[count] <track>` picks them up, `p[count]` leaves the last cars of the train, all of them without a count, on its track. A text in JSON is read as it is. Returns `nil` if the text is not valid.
---@param text string The text.
---@return table?
function TimetableEditor.parseShunting(text)
	if text:sub(1, 1) == "[" then
		local ok, actions = pcall(json.decode, text)
		return (ok and type(actions) == "table") and actions or nil
	end
	local actions = {}
	for part in (text .. ";"):gmatch("([^;]*);") do
		part = _Utils.strTrim(part)
		local leave = part:match("^[pP]%s*(%d*)$")
		if leave then
			if leave == "" then
				table.insert(actions, {leave = true})
			else
				table.insert(actions, {leave = tonumber(leave)})
			end
		elseif part ~= "" then
			local kind, count, track, couple = part:match("^([oOzZ])%s*(%d*)%s+(%S+)%s*(%+?)$")
			if not kind then
				return nil
			end
			kind = kind:lower()
			if kind == "o" then
				if count == "" then
					return nil
				end
				table.insert(actions, {drop = tonumber(count), to = track, couple = couple == "+" or nil})
			else
				if couple ~= "" then
					return nil
				end
				table.insert(actions, {pickup = track, count = tonumber(count)})
			end
		end
	end
	return #actions > 0 and actions or nil
end

---Sets the given field of the given station or timetable from the text of its input box: no field for an empty text, a number for a field
---of a number, if the text is one (otherwise the text stays, and the check tells it is not a number), and the text otherwise; a valid start
---written the same way each time (see `TimetableFile.formatStart()`).
---@param data table The station or the timetable.
---@param field string The field.
---@param text string The text.
---@param number boolean? Whether the field is a number.
function TimetableEditor.setField(data, field, text, number)
	text = _Utils.strTrim(text)
	if text == "" then
		data[field] = nil
	elseif number then
		data[field] = tonumber((text:gsub(",", "."))) or text
	elseif field == "start" then
		data[field] = TimetableFile.formatStart(text)
	elseif field == "shunting" then
		-- A text which is not valid stays, and the check tells it.
		data[field] = TimetableEditor.parseShunting(text) or text
	else
		data[field] = text
	end
end

---Returns a number for a new timetable which no timetable of the file has: the given one, or it with the first free number after it
---(see `utils.getFreeName()`).
---@param file table The data of the file.
---@param base string The number wanted, e.g. `"NOWY"`.
---@return string
function TimetableEditor.getFreeNumber(file, base)
	return _Utils.getFreeName(base, file.timetables)
end

---Adds a new timetable to the file, with two stations without names, and returns its number.
---@param file table The data of the file.
---@return string
function TimetableEditor.addTimetable(file)
	local number = TimetableEditor.getFreeNumber(file, "NOWY")
	file.timetables[number] = {start = "08:00", category = "ROJ", stations = {{travelTime = 0}, {travelTime = 10}}}
	return number
end

---Adds a copy of the given timetable to the file, in no circulation, and returns its number.
---@param file table The data of the file.
---@param number string The number of the timetable.
---@return string
function TimetableEditor.copyTimetable(file, number)
	local copy = TimetableEditor.getFreeNumber(file, number)
	file.timetables[copy] = json.decode(json.encode(file.timetables[number]))
	return copy
end

---Removes the given timetable from the file and from its circulation.
---@param file table The data of the file.
---@param number string The number of the timetable.
function TimetableEditor.removeTimetable(file, number)
	file.timetables[number] = nil
	for i, circulation in ipairs(file.circulations) do
		local numbers = _Utils.asTable(circulation.timetables)
		for j = #numbers, 1, -1 do
			if numbers[j] == number then
				table.remove(numbers, j)
			end
		end
	end
end

---Gives the given timetable another number, also in its circulation. Returns why it cannot be done, or `nil` if it has been done.
---@param file table The data of the file.
---@param number string The number of the timetable.
---@param newNumber string The new number.
---@return string?
function TimetableEditor.renameTimetable(file, number, newNumber)
	newNumber = _Utils.strTrim(newNumber)
	if newNumber == number then
		return nil
	elseif newNumber == "" or newNumber:find("%s") then
		return "Numer rozkładu nie może być pusty ani mieć spacji."
	elseif file.timetables[newNumber] then
		return string.format("Rozkład %s już istnieje.", newNumber)
	end
	file.timetables[newNumber] = file.timetables[number]
	file.timetables[number] = nil
	for i, circulation in ipairs(file.circulations) do
		local numbers = _Utils.asTable(circulation.timetables)
		for j, other in ipairs(numbers) do
			if other == number then
				numbers[j] = newNumber
			end
		end
	end
	return nil
end

---Adds a station without a name to the given timetable after the given one, or at its start for 0.
---@param data table The timetable data.
---@param index integer The station after which the new one comes.
function TimetableEditor.addStation(data, index)
	data.stations = _Utils.asTable(data.stations)
	table.insert(data.stations, index + 1, {travelTime = index > 0 and 5 or 0})
end

---Removes the given station from the given timetable.
---@param data table The timetable data.
---@param index integer The station.
function TimetableEditor.removeStation(data, index)
	table.remove(data.stations, index)
end

---Moves the given station of the given timetable up (-1) or down (1), if it can be moved so. Returns whether it has been moved.
---@param data table The timetable data.
---@param index integer The station.
---@param delta integer -1 or 1.
---@return boolean
function TimetableEditor.moveStation(data, index, delta)
	local other = index + delta
	if not data.stations[index] or not data.stations[other] then
		return false
	end
	data.stations[index], data.stations[other] = data.stations[other], data.stations[index]
	return true
end

---Returns the stations of the project whose names start with the given text, in alphabetical order, or the keys of any other table so,
---e.g. the tracks of the project.
---@param stations table<string, any> The stations of the project, or another table.
---@param text string The text.
---@return string[]
function TimetableEditor.findStations(stations, text)
	local found = {}
	local lower = text:lower()
	for name, _ in pairs(stations) do
		if text ~= "" and name:lower():sub(1, #lower) == lower then
			table.insert(found, name)
		end
	end
	table.sort(found)
	return found
end

---Returns the hint for the input box of the given column of a station: the tracks of its station, or `nil` if there is none. The stations
---of the project starting with the text of the name are suggested in a list under its field instead, see `TimetableEditor.findStations()`.
---@param stations table<string, table<string, true>> The stations of the project.
---@param station table The station.
---@param field string The field edited.
---@param text string The text of the input box.
---@return string?
function TimetableEditor.getHint(stations, station, field, text)
	if field == "track" then
		local tracks = station.name and stations[station.name]
		if not tracks or not next(tracks) then
			return nil
		end
		local list = _Utils.tableGetSortedKeys(tracks)
		table.sort(list, function(a, b)
			local na, nb = tonumber(a), tonumber(b)
			if na and nb then
				return na < nb
			end
			return a < b
		end)
		return string.format("Tory stacji %s: %s", station.name, table.concat(list, ", "))
	end
	return nil
end

--################################################--
---------------- C I R C U L A T I O N S ---------------
--################################################--

---The short names of the parts of the trains a circulation may be of (see `TimetableFile.PARTS`), shown in the list after its ID.
TimetableEditor.PART_NAMES = {locomotive = "(L)", cars = "(W)"}

---Sets the part of the trains the given circulation is of (see `TimetableFile.PARTS`), or the whole train for `nil`.
---@param circulation table The circulation.
---@param part "locomotive"|"cars"|nil The part.
function TimetableEditor.setPart(circulation, part)
	circulation.part = part
end

---The columns of the list of the circulations.
---@type GuiTableColumn[]
TimetableEditor.CIRCULATION_COLUMNS = {
	{title = "ID", width = 6},
	{title = "Początek", width = 8},
	{title = "Rozkłady"},
	{title = "Skład", width = 6},
}

---The columns of the chain of the timetables of a circulation: their widths in units, the last one taking the rest.
TimetableEditor.CHAIN_COLUMNS = {
	{title = "Rozkład", width = 7},
	{title = "Linia", width = 2},
	{title = "Nazwa", width = 6},
	{title = "Trasa", width = 14},
	{title = "Start", width = 3},
	{title = "Przyjazd", width = 3},
	{title = "Postój", width = 4, tip = "Postój przed rozkładem.\nP: dość długi, by serwer spróbował odstawić skład na tor postojowy\n(potrzebny wolny tor i co najmniej 10 minut na nim)."},
	{title = ""},
}

---The columns of the list of the trainsets of no circulation, which stays in the order of the file.
---@type GuiTableColumn[]
TimetableEditor.TRAINSET_COLUMNS = {
	{title = "Nr", width = 2, sortable = false},
	{title = "Skład", width = 12, sortable = false},
	{title = "Odwr.", width = 3, sortable = false},
	{title = "Tekst", sortable = false},
}

---Returns the tracks and the ends of the scenery letting the trains in of the given project, where a circulation may start:
---the track IDs of the tiles, and the ends as `"<schematic> <exit>"`, e.g. `"Nmo E_N"`, each as the keys of a table; and the carriers
---of its parking tracks.
---@param project Project The project.
---@return {tracks: table<string, true>, sceneryEnds: table<string, true>, carriers: table<string, true>}
function TimetableEditor.getProjectPlaces(project)
	local places = {tracks = {}, sceneryEnds = {}, carriers = {}}
	for i, entry in ipairs(project:getSchematics()) do
		local schematic = project:getSchematic(entry.shortcut)
		if schematic then
			schematic:forEachTile(function(tile)
				if tile.trackID then
					places.tracks[tile.trackID] = true
				end
				if tile.parkingTrack and type(tile.parkingCarrier) == "string" then
					places.carriers[tile.parkingCarrier] = true
				end
				if tile.warpID and tile.sceneryEndIn and tile.isSceneryEnd and tile:isSceneryEnd() then
					places.sceneryEnds[entry.shortcut .. " " .. tile.warpID] = true
				end
			end)
		end
	end
	return places
end

---Returns the carriers known in the project, as the keys of a table: of its parking tracks (see `TimetableEditor.getProjectPlaces()`)
---and of the circulations of the given file but the given one, e.g. the one whose carrier is being entered.
---@param file table The data of the file.
---@param places {carriers: table<string, true>?}? The places of the project.
---@param except table? The circulation left out.
---@return table<string, true>
function TimetableEditor.getCarriers(file, places, except)
	local carriers = {}
	for carrier, _ in pairs(places and places.carriers or {}) do
		carriers[carrier] = true
	end
	for i, circulation in ipairs(_Utils.asTable(file.circulations)) do
		if circulation ~= except and type(circulation.carrier) == "string" and circulation.carrier ~= "" then
			carriers[circulation.carrier] = true
		end
	end
	return carriers
end

---Returns the circulation of the given ID, and its place in the file, or `nil` if there is none.
---@param file table The data of the file.
---@param id string? The ID.
---@return table?, integer?
function TimetableEditor.findCirculation(file, id)
	for i, circulation in ipairs(file.circulations) do
		if tostring(circulation.id) == id then
			return circulation, i
		end
	end
	return nil
end

---Returns where the given circulation starts: `"track"` or `"sceneryEnd"`, and the track or the end, or an empty text if it is not given.
---@param circulation table The circulation.
---@return "track"|"sceneryEnd", string
function TimetableEditor.getStart(circulation)
	local start = _Utils.asTable(circulation.start)
	if start.sceneryEnd then
		return "sceneryEnd", tostring(start.sceneryEnd)
	end
	return "track", start.track and tostring(start.track) or ""
end

---Sets where the given circulation starts, keeping its trainset: on the given track, or at the given end of the scenery; nowhere for an empty text.
---@param circulation table The circulation.
---@param kind "track"|"sceneryEnd" Where.
---@param text string The track or the end.
function TimetableEditor.setStart(circulation, kind, text)
	local start = _Utils.asTable(circulation.start)
	text = _Utils.strTrim(text)
	start.track, start.sceneryEnd = nil, nil
	if text ~= "" then
		start[kind] = text
	end
	circulation.start = start
end

---Returns the given text of a trainset, as pasted, in one line, as the commands of the client have it, or `nil` if it is not a trainset:
---it must start with `trainset` and end with `endtrainset`.
---@param text string The text.
---@return string?
function TimetableEditor.normalizeTrainset(text)
	local words = {}
	for line in (text:gsub("\r", "") .. "\n"):gmatch("([^\n]*)\n") do
		line = _Utils.strTrim(line)
		if line ~= "" and not line:find("^#") and not line:find("^//") then
			table.insert(words, line)
		end
	end
	local joined = table.concat(words, " ")
	if not joined:find("^trainset%s") or not joined:find("%sendtrainset$") then
		return nil
	end
	return joined
end

---Returns what is wrong with the given file (see `TimetableFile.check()`), with the stations of the tracks of the map indexed in `_MapIndex`,
---e.g. where a group of cars starting on a track joins its train on the way.
---@param file table The data of the file.
---@return Message[]
function TimetableEditor.checkFile(file)
	local getStation = _MapIndex and function(trackID) return _MapIndex:getStationForTrack(trackID) end or nil
	return TimetableFile.check(file, {getStationForTrack = getStation, vehicles = _VehicleCatalog})
end

---Returns what is wrong with the given circulation: its problems in the file (see `checkFile()`), and, if the places of the project
---are known, whether its track or its end of the scenery is in the project.
---@param file table The data of the file.
---@param circulation table The circulation.
---@param places {tracks: table<string, true>, sceneryEnds: table<string, true>}? The places of the project, see `getProjectPlaces()`.
---@param found Message[]? The problems of the file, see `checkFile()`, if they have been found already, e.g. for all its circulations.
---@return Message[]
function TimetableEditor.getCirculationProblems(file, circulation, places, found)
	local id = tostring(circulation.id)
	local problems = {}
	if TimetableFile.isDisabled(circulation) then
		return problems
	end
	for i, problem in ipairs(found or TimetableEditor.checkFile(file)) do
		if problem.key == "circulations.problem" and problem.values.circulation == id then
			table.insert(problems, problem)
		end
	end
	local kind, place = TimetableEditor.getStart(circulation)
	if places and place ~= "" then
		if kind == "track" and next(places.tracks) and not places.tracks[place] then
			table.insert(problems, Message("circulations.problem", {circulation = id, problem = Message("circulations.unknownTrack", {track = place})}))
		elseif kind == "sceneryEnd" and not places.sceneryEnds[place] then
			table.insert(problems, Message("circulations.problem", {circulation = id, problem = Message("circulations.unknownSceneryEnd", {["end"] = place})}))
		end
	end
	return problems
end

---The color of a disabled circulation in the list of the circulations (see `TimetableFile.isDisabled()`).
TimetableEditor.DISABLED_COLOR = {0.55, 0.55, 0.55}

---Sets whether the given circulation is disabled: it stays in the file, but the server acts as if it was not there (see `TimetableFile.isDisabled()`).
---The field is left out of the file for an enabled one.
---@param circulation table The circulation.
---@param disabled boolean Whether it is disabled.
function TimetableEditor.setDisabled(circulation, disabled)
	circulation.disabled = disabled and true or nil
end

---Returns the lines of the list of the circulations, in the order of the file: their IDs, starts, chains and trainsets, in red the ones
---with a problem (see `getCirculationProblems()`), and in gray the disabled ones, which have none.
---@param file table The data of the file.
---@param places {tracks: table<string, true>, sceneryEnds: table<string, true>}? The places of the project.
---@return UITrainListLine[]
function TimetableEditor.getCirculationLines(file, places)
	local lines = {}
	local found = TimetableEditor.checkFile(file)
	for i, circulation in ipairs(file.circulations) do
		local id = tostring(circulation.id)
		local kind, place = TimetableEditor.getStart(circulation)
		local numbers = _Utils.asTable(circulation.timetables)
		local start = _Utils.asTable(circulation.start)
		local part = TimetableFile.getPart(circulation)
		local cells = {part and (id .. " " .. TimetableEditor.PART_NAMES[part]) or id, place, table.concat(numbers, " → "), TimetableEditor.describeCirculationTrainset(file, circulation)}
		local problem = #TimetableEditor.getCirculationProblems(file, circulation, places, found) > 0
		local given = {}
		for j, cell in ipairs(cells) do
			if cell ~= "" then
				table.insert(given, cell)
			end
		end
		local color = TimetableFile.isDisabled(circulation) and TimetableEditor.DISABLED_COLOR or problem and {1, 0.4, 0.4} or nil
		table.insert(lines, {text = table.concat(given, " | "), cells = cells, timetableID = id, color = color})
	end
	return lines
end

---Returns an ID for a new circulation which no circulation of the file has: the given one, or it with the first free number after it
---(see `utils.getFreeName()`).
---@param file table The data of the file.
---@param base string The ID wanted.
---@return string
function TimetableEditor.getFreeCirculationID(file, base)
	local taken = {}
	for i, circulation in ipairs(file.circulations) do
		taken[tostring(circulation.id)] = true
	end
	return _Utils.getFreeName(base, taken)
end

---Adds a new circulation to the file, of the given timetable if one is given, and of the given part of the trains, and returns its ID.
---@param file table The data of the file.
---@param number string? The number of its first timetable, which gives its ID too.
---@param part "locomotive"|"cars"|nil The part of the trains, see `TimetableFile.PARTS`, or `nil` for the whole train.
---@return string
function TimetableEditor.addCirculation(file, number, part)
	local base = number or "OBIEG"
	if part then
		base = base .. "_" .. (part == "locomotive" and "L" or "W")
	end
	local id = TimetableEditor.getFreeCirculationID(file, base)
	table.insert(file.circulations, {id = id, part = part, start = {}, timetables = number and {number} or {}})
	return id
end

---Removes the given circulation from the file. Its timetables stay.
---@param file table The data of the file.
---@param id string The ID of the circulation.
function TimetableEditor.removeCirculation(file, id)
	local _, index = TimetableEditor.findCirculation(file, id)
	if index then
		table.remove(file.circulations, index)
	end
end

---Returns why the given circulation cannot get the given ID, or `nil` if it can.
---@param file table The data of the file.
---@param id string The ID of the circulation.
---@param newID string The new ID, without spaces around it.
---@return string?
function TimetableEditor.getCirculationIDProblem(file, id, newID)
	if newID == id then
		return nil
	elseif newID == "" then
		return "ID obiegu nie może być puste."
	elseif TimetableEditor.findCirculation(file, newID) then
		return string.format("Obieg %s już istnieje.", newID)
	end
end

---Gives the given circulation another ID. Returns why it cannot be done, or `nil` if it has been done.
---@param file table The data of the file.
---@param id string The ID of the circulation.
---@param newID string The new ID.
---@return string?
function TimetableEditor.renameCirculation(file, id, newID)
	newID = _Utils.strTrim(newID)
	local problem = TimetableEditor.getCirculationIDProblem(file, id, newID)
	if not problem then
		for i, change in ipairs(TimetableEditor.renameInGroupOrders(file, id, newID)) do
			change.timetable.groupOrder = change.order
		end
		assert(TimetableEditor.findCirculation(file, id)).id = newID
	end
	return problem
end

---Returns the numbers of the timetables of the file which may be added to the given circulation, in their order: the ones which are in no other
---circulation it may not share them with (see `TimetableFile.findSharingConflict()`), and not in it already; without one given, the ones
---in no circulation.
---@param file table The data of the file.
---@param circulation table? The circulation.
---@return string[]
function TimetableEditor.getFreeTimetables(file, circulation)
	local free = {}
	for i, number in ipairs(_Utils.tableGetSortedKeys(file.timetables)) do
		local taken
		if circulation then
			taken = TimetableFile.findSharingConflict(file.circulations, circulation, number) ~= nil
			for j, own in ipairs(_Utils.asTable(circulation.timetables)) do
				taken = taken or own == number
			end
		else
			taken = TimetableEditor.getCirculation(file, number) ~= nil
		end
		if not taken then
			table.insert(free, number)
		end
	end
	return free
end

---Returns the time of a timetable of a circulation as it is shown: `"10:05"`, with the part of a minute in superscript (see
---`TimetableEditor.formatStationTime()`), and the day after the first timetable, e.g. `"06:10+1"`.
---@param time Time The time.
---@return string
function TimetableEditor.formatTime(time)
	local day = math.floor(time:getInt() / (24 * 3600))
	return TimetableEditor.formatStationTime(time) .. (day > 0 and ("+" .. day) or "")
end

---Returns from how many minutes of a layover the train of the given circulation is parked: its parking, or the default one
---(`TimetableFile.PARKING_DEFAULT`), for a circulation of cars at least `TimetableFile.CARS_PARKING_MIN`; 0 for never.
---@param circulation table The circulation.
---@return number
function TimetableEditor.getParking(circulation)
	local parking = type(circulation.parking) == "number" and circulation.parking or TimetableFile.PARKING_DEFAULT
	if parking > 0 and TimetableFile.getPart(circulation) == "cars" then
		return math.max(parking, TimetableFile.CARS_PARKING_MIN)
	end
	return parking
end

---@alias ChainRow {number: string, line: string, name: string, route: string, start: string, arrival: string, layover: string, problem: boolean}

---Returns the rows of the chain of the timetables of the given circulation: each one with its route, its start and its arrival (see
---`TimetableFile.findTimes()`), and the layover before it, marked with `P` if it is long enough for the train to be parked (see
---`TimetableEditor.getParking()`), and whether something is wrong with it: it is not in the file, it starts elsewhere than the one before
---it ends, or before it arrives. A short layover is no problem, e.g. of a metro.
---@param file table The data of the file.
---@param circulation table The circulation.
---@return ChainRow[]
function TimetableEditor.getChainRows(file, circulation)
	local numbers = _Utils.asTable(circulation.timetables)
	local times = TimetableFile.findTimes(file.timetables, numbers, nil)
	local parking = TimetableEditor.getParking(circulation)
	local rows = {}
	for i, number in ipairs(numbers) do
		local data = file.timetables[number]
		local stations = _Utils.asTable(data and data.stations)
		local route = #stations > 0 and string.format("%s - %s", tostring(stations[1].name or "?"), tostring(stations[#stations].name or "?")) or ""
		local row = {number = number, line = data and data.line and tostring(data.line) or "", name = data and data.name and tostring(data.name) or "",
			route = route, start = "", arrival = "", layover = "", problem = data == nil}
		local time = times and times[i]
		local before = times and times[i - 1]
		if time then
			row.start, row.arrival = TimetableEditor.formatTime(time.start), TimetableEditor.formatTime(time.arrival)
			if before then
				local layover = time.start:getInt() - before.arrival:getInt()
				row.layover = string.format("%d min", math.floor(layover / 60)) .. (parking > 0 and layover >= parking * 60 and " P" or "")
				row.problem = row.problem or layover < 0
			end
		end
		local previous = i > 1 and file.timetables[numbers[i - 1]]
		local previousStations = _Utils.asTable(previous and previous.stations)
		local last = previousStations[#previousStations]
		if last and stations[1] and last.name ~= stations[1].name then
			row.problem = true
		end
		rows[i] = row
	end
	return rows
end

---Moves the given timetable of the chain of the given circulation up (-1) or down (1), if it can be moved so. Returns whether it has been moved.
---@param circulation table The circulation.
---@param index integer The place of the timetable.
---@param delta integer -1 or 1.
---@return boolean
function TimetableEditor.moveInChain(circulation, index, delta)
	local numbers = circulation.timetables
	local other = index + delta
	if not numbers[index] or not numbers[other] then
		return false
	end
	numbers[index], numbers[other] = numbers[other], numbers[index]
	return true
end

---Adds the given timetable at the end of the chain of the given circulation. Returns why it cannot be done, or `nil` if it has been done.
---@param file table The data of the file.
---@param circulation table The circulation.
---@param number string The number of the timetable.
---@return string?
function TimetableEditor.addToChain(file, circulation, number)
	number = _Utils.strTrim(number)
	if not file.timetables[number] then
		return string.format("Nie ma rozkładu %s.", number)
	end
	-- Also in a circulation of the other part: of the locomotive and of the cars; not twice in this one.
	local other = TimetableFile.findSharingConflict(file.circulations, circulation, number)
	for i, own in ipairs(_Utils.asTable(circulation.timetables)) do
		other = other or (own == number and circulation or nil)
	end
	if other then
		return string.format("Rozkład %s jest już w obiegu %s.", number, tostring(other.id))
	end
	circulation.timetables = _Utils.asTable(circulation.timetables)
	table.insert(circulation.timetables, number)
	return nil
end

---Returns the given trainset read, for its header, or `nil` if it is not valid: the name of the track of the simulator it is put on, its distance
---from the end of the track in meters, its speed in km/h (0: its vehicles start switched off, any other: running; below 0: going backwards,
---as the simulator takes it), and whether it is turned the other way.
---@param trainset string? The trainset.
---@return Trainset?
function TimetableEditor.getTrainsetHeader(trainset)
	return Trainset.parse(trainset)
end

---Returns the given trainset with the given field of its header set to the given text, or `nil` if the text does not fit the field:
---a track without spaces, a number for the offset and the velocity.
---@param trainset string The trainset, in one line.
---@param field "track"|"offset"|"velocity" The field.
---@param text string The text entered.
---@return string?
function TimetableEditor.setTrainsetField(trainset, field, text)
	local header = TimetableEditor.getTrainsetHeader(trainset)
	text = _Utils.strTrim(text)
	if not header or text == "" or text:find("%s") then
		return nil
	end
	if field ~= "track" and not tonumber(text) then
		return nil
	end
	header[field] = text
	return header:render()
end

---Returns whether the given trainset is put on the tracks turned the other way: `reversed` after its header.
---@param trainset string? The trainset.
---@return boolean
function TimetableEditor.isTrainsetReversed(trainset)
	local header = TimetableEditor.getTrainsetHeader(trainset)
	return header ~= nil and header.reversed
end

---Returns the given trainset turned the other way, or not: with `reversed` after its header, or without it.
---@param trainset string The trainset, in one line.
---@param reversed boolean Whether it is turned.
---@return string
function TimetableEditor.setTrainsetReversed(trainset, reversed)
	local header = TimetableEditor.getTrainsetHeader(trainset)
	if not header then
		return trainset
	end
	header.reversed = reversed
	return header:render()
end

---Returns the short description of the given trainset in Polish (see `TimetableFile.describeTrainset()`), or an empty text if it has no vehicles.
---@param trainset string? The trainset.
---@return string
function TimetableEditor.describeTrainset(trainset)
	local description = TimetableFile.describeTrainset(trainset)
	return description and Message.toText(description, "pl") or ""
end

---Returns the given trainset with each vehicle in a line of its own, from `node` to `enddynamic`, e.g. for its tip.
---@param trainset string? The trainset.
---@return string?
function TimetableEditor.formatTrainset(trainset)
	local read = Trainset.parse(trainset)
	return read and read:render(true) or trainset
end

---Returns the lines of the list of the trainsets of no circulation: each one with its place, its description and its text, in red the ones
---with a problem, which their tips tell first: the name of a vehicle given again (see `TimetableFile.checkTrainsetVehicles()`), or a place taken
---(see `TimetableFile.checkTrainsetPlaces()`).
---@param file table The data of the file.
---@return UITrainListLine[]
function TimetableEditor.getTrainsetLines(file)
	local problems = {}
	local checked = {}
	TimetableFile.checkTrainsetVehicles(file, checked)
	TimetableFile.checkTrainsetPlaces(file, checked, _VehicleCatalog)
	for i, problem in ipairs(checked) do
		if problem.key == "trainsets.problem" then
			local index = problem.values.index
			problems[index] = problems[index] or {}
			table.insert(problems[index], Message.toText(problem.values.problem, "pl"))
		end
	end
	local lines = {}
	for i, trainset in ipairs(_Utils.asTable(file.trainsets)) do
		local cells = {tostring(i), TimetableEditor.describeTrainset(trainset), TimetableEditor.isTrainsetReversed(trainset) and "tak" or "", tostring(trainset)}
		local tip = TimetableEditor.formatTrainset(trainset)
		if problems[i] then
			tip = table.concat(problems[i], "\n") .. "\n\n" .. tostring(tip)
		end
		table.insert(lines, {text = tostring(trainset), tip = tip, cells = cells, timetableID = tostring(i), color = problems[i] and {1, 0.4, 0.4} or nil})
	end
	return lines
end

---Returns the circulations which start together with the given one, coupled to it as one trainset (see `TimetableFile.findStartPartners()`):
---the locomotive first, then the groups of cars, without the given one. Empty if there are none.
---@param file table The data of the file.
---@param circulation table The circulation.
---@return table[]
function TimetableEditor.getStartGroup(file, circulation)
	local found = TimetableFile.findStartPartners(file)
	local locomotive = nil
	for i, pair in ipairs(found) do
		if pair.locomotive == circulation or pair.cars == circulation then
			locomotive = pair.locomotive
			break
		end
	end
	local group = {}
	if not locomotive then
		return group
	end
	if locomotive ~= circulation then
		table.insert(group, locomotive)
	end
	for i, pair in ipairs(found) do
		if pair.locomotive == locomotive and pair.cars ~= circulation then
			table.insert(group, pair.cars)
		end
	end
	return group
end

---Returns the circulation starting together with the given one (see `TimetableEditor.getStartGroup()`) which gives the trainset of the whole
---train, or else the first one starting together with it, or `nil` if there is none.
---@param file table The data of the file.
---@param circulation table The circulation.
---@return table?
function TimetableEditor.getStartPartner(file, circulation)
	local group = TimetableEditor.getStartGroup(file, circulation)
	for i, other in ipairs(group) do
		if _Utils.asTable(other.start).trainset then
			return other
		end
	end
	return group[1]
end

---Sets the names of the vehicles of the group of cars of the given circulation (`"vehicles"`, see `TimetableFile.getGroupVehicles()`)
---from the given text, separated by commas or spaces, or removes them for a text without any.
---@param circulation table The circulation.
---@param text string The text.
function TimetableEditor.setGroupVehicles(circulation, text)
	local names = {}
	for name in text:gmatch("[^,%s]+") do
		table.insert(names, name)
	end
	circulation.vehicles = #names > 0 and names or nil
end

---Returns the names of the vehicles of the group of cars of the given circulation, as the field of its form shows them: separated by commas.
---@param circulation table The circulation.
---@return string
function TimetableEditor.getGroupVehiclesText(circulation)
	return TimetableFile.isNameList(circulation.vehicles) and table.concat(circulation.vehicles, ", ") or ""
end

---Returns the text of the trainset of the given circulation, as the list of the circulations and its form show it: its description
---(see `TimetableEditor.describeTrainset()`), or, for one without a trainset which starts together with another one which has it
---(see `TimetableEditor.getStartPartner()`), the circulation the trainset of the whole train is in, e.g. `"w obiegu L1"`; `""` for none.
---@param file table The data of the file.
---@param circulation table The circulation.
---@return string
function TimetableEditor.describeCirculationTrainset(file, circulation)
	local trainset = _Utils.asTable(circulation.start).trainset
	if trainset then
		return TimetableEditor.describeTrainset(trainset)
	end
	local partner = TimetableEditor.getStartPartner(file, circulation)
	if partner and _Utils.asTable(partner.start).trainset then
		return "w obiegu " .. tostring(partner.id)
	end
	return ""
end

---The time to turn around before a return timetable added to a circulation, in minutes, if none is given: the change of the cab.
TimetableEditor.RETURN_TURNAROUND = 10

---Adds the way back of the last timetable of the given circulation at the end of its chain (see `TimetableFile.mirror()`): under the other number
---of its pair (see `TimetableFile.getReturnNumber()`), or the first free one after it if it is taken, starting the given number of minutes after
---the arrival of the last timetable, rounded up to a whole minute, from the track where it ends to the track where it starts.
---Returns the number of the return, and the number of its pair if it has been taken, or `nil` and why it cannot be done.
---@param file table The data of the file.
---@param circulation table The circulation.
---@param minutes number? The layover before the return, in minutes, `RETURN_TURNAROUND` by default.
---@return string?, string?
function TimetableEditor.addReturn(file, circulation, minutes)
	local numbers = _Utils.asTable(circulation.timetables)
	local last = numbers[#numbers]
	local data = last and file.timetables[last]
	if not data then
		return nil, "Obieg nie ma rozkładu, do którego można dodać powrotny."
	end
	local times = TimetableFile.findTimes(file.timetables, numbers, nil)
	local stations = _Utils.asTable(data.stations)
	if not times or #stations < 2 then
		return nil, string.format("Rozkład %s nie ma poprawnego startu albo dwóch stacji.", last)
	end
	local pair = TimetableFile.getReturnNumber(last) or (last .. "_P")
	local number = TimetableEditor.getFreeNumber(file, pair)
	local back = TimetableFile.mirror(data, last, stations[#stations].track, false)
	back["return"] = nil
	local start = math.ceil((times[#times].arrival:getInt() + (minutes or TimetableEditor.RETURN_TURNAROUND) * 60) / 60) * 60
	back.start = TimetableFile.formatStart(string.format("%d:%02d", math.floor(start / 3600) % 24, math.floor(start / 60) % 60))
	file.timetables[number] = back
	table.insert(numbers, number)
	circulation.timetables = numbers
	return number, number ~= pair and pair or nil
end

---Returns the data of the file made of the given block of commands pasted (see `TimetableFile.fromCommands()`), and how many of its timetables
---and circulations the given file already has, by their numbers and IDs.
---@param file table The data of the file.
---@param text string The commands.
---@return table, integer
function TimetableEditor.readImport(file, text)
	local imported = TimetableFile.fromCommands(TimetableFile.readCommands(text))
	local conflicts = 0
	for number, _ in pairs(imported.timetables) do
		if file.timetables[number] then
			conflicts = conflicts + 1
		end
	end
	for i, circulation in ipairs(imported.circulations) do
		if TimetableEditor.findCirculation(file, tostring(circulation.id)) then
			conflicts = conflicts + 1
		end
	end
	return imported, conflicts
end

---Adds the given imported data (see `readImport()`) to the file: the timetables and the circulations which the file already has replaced,
---or skipped, and the trainsets which it does not have yet. Returns how many timetables, circulations and trainsets have been added,
---and how many have been skipped.
---@param file table The data of the file.
---@param imported table The imported data.
---@param replace boolean Whether to replace the timetables and the circulations the file already has, or to skip them.
---@return {timetables: integer, circulations: integer, trainsets: integer, skipped: integer}
function TimetableEditor.import(file, imported, replace)
	local counts = {timetables = 0, circulations = 0, trainsets = 0, skipped = 0}
	for i, number in ipairs(_Utils.tableGetSortedKeys(imported.timetables)) do
		if file.timetables[number] and not replace then
			counts.skipped = counts.skipped + 1
		else
			file.timetables[number] = imported.timetables[number]
			counts.timetables = counts.timetables + 1
		end
	end
	for i, circulation in ipairs(imported.circulations) do
		local existing, index = TimetableEditor.findCirculation(file, tostring(circulation.id))
		if existing and not replace then
			counts.skipped = counts.skipped + 1
		elseif existing and index then
			file.circulations[index] = circulation
			counts.circulations = counts.circulations + 1
		else
			table.insert(file.circulations, circulation)
			counts.circulations = counts.circulations + 1
		end
	end
	for i, trainset in ipairs(_Utils.asTable(imported.trainsets)) do
		file.trainsets = _Utils.asTable(file.trainsets)
		local known = false
		for j, other in ipairs(file.trainsets) do
			known = known or other == trainset
		end
		if not known then
			table.insert(file.trainsets, trainset)
			counts.trainsets = counts.trainsets + 1
		end
	end
	return counts
end

return TimetableEditor
