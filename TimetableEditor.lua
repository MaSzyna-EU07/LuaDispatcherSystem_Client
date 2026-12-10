local TimetableFile = require("lua.core.TimetableFile")
local json = require("lua.core.json")

---What the editor of the timetables of the project does with the data of the file of the timetables (see `Project.timetables`), without the window
---(see `UITimetableEditor`): the lines of its tables, and the changes of the timetables and their stations. The checks and the times are the ones
---of the server (see `TimetableFile`), so that the editor shows what the server does.
local TimetableEditor = {}

---The columns of the list of the timetables.
---@type UITrainListColumn[]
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
	{title = "Stacja", width = 14, field = "name"},
	{title = "Tor", width = 3, field = "track", tip = "Tor stacji, na który pociąg wjeżdża."},
	{title = "Jazda", width = 3, field = "travelTime", number = true, tip = "Czas jazdy z poprzedniej stacji, w minutach."},
	{title = "Post.", width = 3, field = "stopTime", number = true, tip = "Czas postoju, w minutach. Jeżeli pusty, pociąg nie zatrzymuje się na tej stacji."},
	{title = "V", width = 3, field = "speed", number = true, tip = "Prędkość na odcinku od tej stacji, w km/h."},
	{title = "Tory", width = 2, field = "tracks", number = true, tip = "Liczba torów szlaku od tej stacji."},
	{title = "km", width = 4, field = "km", number = true, tip = "Kilometr stacji."},
	{title = "Przyj.", width = 3},
	{title = "Odj.", width = 3},
}

---Returns the data of the file of the timetables of the given project, created empty if the project has none yet.
---@param project Project The project.
---@return table
function TimetableEditor.getFile(project)
	local file = project.timetables or {version = 1, timetables = {}, circulations = {}}
	project.timetables = file
	file.timetables = type(file.timetables) == "table" and file.timetables or {}
	file.circulations = type(file.circulations) == "table" and file.circulations or {}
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
				local beyond = tile.sceneryEndStations
				if type(beyond) == "string" then
					beyond = _Utils.strSplit(beyond, ",")
				end
				for j, name in ipairs(type(beyond) == "table" and beyond or {}) do
					name = _Utils.strTrim(tostring(name))
					if name ~= "" then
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
---if the project has none, e.g. while its schematics are being drawn.
---@param number string The number of the timetable.
---@param data table The timetable data.
---@param stations table<string, table<string, true>>? The stations of the project, see `TimetableEditor.getStations()`.
---@return Message[]
function TimetableEditor.checkTimetable(number, data, stations)
	local known = nil
	if stations and next(stations) then
		local list = type(data.stations) == "table" and data.stations or {}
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
	return TimetableFile.checkTimetable(number, data, known)
end

---Returns the circulation which has the given timetable, or `nil` if there is none.
---@param file table The data of the file.
---@param number string The number of the timetable.
---@return table?
function TimetableEditor.getCirculation(file, number)
	for i, circulation in ipairs(file.circulations) do
		for j, other in ipairs(type(circulation.timetables) == "table" and circulation.timetables or {}) do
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
---@return UITrainListLine[]
function TimetableEditor.getTimetableLines(file, stations)
	local lines = {}
	for i, number in ipairs(_Utils.tableGetSortedKeys(file.timetables)) do
		local data = file.timetables[number]
		local list = type(data.stations) == "table" and data.stations or {}
		local route = #list > 0 and string.format("%s - %s", tostring(list[1].name or "?"), tostring(list[#list].name or "?")) or ""
		local circulation = TimetableEditor.getCirculation(file, number)
		local cells = {number, tostring(data.category or ""), TimetableFile.formatStart(data.start), route, circulation and tostring(circulation.id) or ""}
		local problem = #TimetableEditor.checkTimetable(number, data, stations) > 0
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

---Returns the arrival and the departure at each station of the given timetable as texts, e.g. `"10:09"`, or empty texts where there are none,
---or where the start is not valid.
---@param data table The timetable data.
---@return {arrival: string, departure: string}[]
function TimetableEditor.getStationTimes(data)
	local start = TimetableFile.parseStart(data.start)
	local times = start and TimetableFile.getStationTimes(data, start) or {}
	local texts = {}
	for i, station in ipairs(type(data.stations) == "table" and data.stations or {}) do
		local time = times[i] or {}
		texts[i] = {arrival = time.arrival and time.arrival:str() or "", departure = time.departure and time.departure:str() or ""}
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
	end
	return tostring(value)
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
	else
		data[field] = text
	end
end

---Returns a number for a new timetable which no timetable of the file has: the given one, or it with the lowest number after it.
---@param file table The data of the file.
---@param base string The number wanted, e.g. `"NOWY"`.
---@return string
function TimetableEditor.getFreeNumber(file, base)
	if not file.timetables[base] then
		return base
	end
	local i = 2
	while file.timetables[base .. "_" .. i] do
		i = i + 1
	end
	return base .. "_" .. i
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
		local numbers = type(circulation.timetables) == "table" and circulation.timetables or {}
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
		local numbers = type(circulation.timetables) == "table" and circulation.timetables or {}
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
	data.stations = type(data.stations) == "table" and data.stations or {}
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

---Returns the stations of the project whose names start with the given text, in alphabetical order.
---@param stations table<string, table<string, true>> The stations of the project.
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

---Returns the hint for the input box of the given column of a station: the stations of the project starting with its text, or the tracks
---of its station, or `nil` if there is none.
---@param stations table<string, table<string, true>> The stations of the project.
---@param station table The station.
---@param field string The field edited.
---@param text string The text of the input box.
---@return string?
function TimetableEditor.getHint(stations, station, field, text)
	if field == "name" then
		local found = TimetableEditor.findStations(stations, text)
		if #found == 0 or (#found == 1 and found[1] == text) then
			return nil
		end
		local shown = {}
		for i = 1, math.min(#found, 6) do
			shown[i] = found[i]
		end
		return string.format("Stacje: %s%s (Tab uzupełnia)", table.concat(shown, ", "), #found > 6 and ", …" or "")
	elseif field == "track" then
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

---Returns the text the input box of a station name is completed with by Tab: the longest start common to the stations of the project starting
---with its text, or the text itself if there is none.
---@param stations table<string, table<string, true>> The stations of the project.
---@param text string The text of the input box.
---@return string
function TimetableEditor.complete(stations, text)
	local found = TimetableEditor.findStations(stations, text)
	if #found == 0 then
		return text
	end
	local common = found[1]
	for i = 2, #found do
		local j = 0
		while j < #common and j < #found[i] and common:sub(j + 1, j + 1):lower() == found[i]:sub(j + 1, j + 1):lower() do
			j = j + 1
		end
		common = common:sub(1, j)
	end
	-- Not cut within a character of UTF-8.
	while #common > 0 and common:byte(#common) >= 0x80 and #common < #found[1] and found[1]:byte(#common + 1) >= 0x80 and found[1]:byte(#common + 1) < 0xC0 do
		common = common:sub(1, -2)
	end
	return #common >= #text and common or text
end

return TimetableEditor
